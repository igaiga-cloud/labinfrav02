###############################################################################
# EKS シナリオ（任意）: fargate / ec2 / hybrid
#   - ルートの eks_mode が "none" のときはこのモジュール自体が作られない（課金ゼロ）
#   - クラスタは1つ。モードを変えると Fargate プロファイル / ノードグループ /
#     プライベートサブネット+NAT だけが増減する
#   - センサーは Terraform では入れない（手順書のとおり Helm 等で手動導入）
#   - Kubernetes の Service type: LoadBalancer は使わない前提（ELB が Terraform 管理外になり
#     destroy が止まる原因になるため）。アプリへのアクセスは kubectl port-forward で行う
###############################################################################

locals {
  use_fargate = contains(["fargate", "hybrid"], var.mode)
  use_ec2     = contains(["ec2", "hybrid"], var.mode)

  # Fargate プロファイルに載せる namespace
  #   fargate: アプリ + CoreDNS + Falcon 用 namespace（ノードが無いので全部 Fargate で動かす）
  #   hybrid : アプリだけ（CoreDNS と Falcon は EC2 ノードで動く。Falcon の namespace を
  #            Fargate プロファイルに入れると DaemonSet の Pod が Pending になるため入れない）
  fargate_selectors = concat(
    [{ namespace = "vuln-fargate", labels = {} }],
    var.mode == "fargate" ? [{ namespace = "kube-system", labels = { "k8s-app" = "kube-dns" } }] : [],
    var.mode == "fargate" ? [for ns in var.fargate_sensor_namespaces : { namespace = ns, labels = {} }] : [],
  )
}

data "aws_region" "current" {}

# --- ネットワーク -------------------------------------------------------------
# 既存サブネット（ECS/EC2/RDS 用）には手を入れず、EKS 用のサブネットを別に作る

# パブリックサブネット（EC2 ノード用。ノードにパブリック IP が付く）
resource "aws_subnet" "public" {
  for_each = {
    a = { cidr = "10.0.11.0/24", az = "ap-northeast-1a" }
    c = { cidr = "10.0.12.0/24", az = "ap-northeast-1c" }
  }

  vpc_id                  = var.vpc_id
  cidr_block              = each.value.cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = true # パブリックサブネットのマネージドノードグループに必須

  tags = {
    Name = "CS-Vuln-EKS-Public-${upper(each.key)}"
  }
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = var.igw_route_table_id
}

# プライベートサブネット + NAT（Fargate 用。Fargate の Pod はプライベートサブネットにしか置けない）
resource "aws_subnet" "private" {
  for_each = local.use_fargate ? {
    a = { cidr = "10.0.21.0/24", az = "ap-northeast-1a" }
    c = { cidr = "10.0.22.0/24", az = "ap-northeast-1c" }
  } : {}

  vpc_id            = var.vpc_id
  cidr_block        = each.value.cidr
  availability_zone = each.value.az

  tags = {
    Name = "CS-Vuln-EKS-Private-${upper(each.key)}"
  }
}

resource "aws_eip" "nat" {
  count  = local.use_fargate ? 1 : 0
  domain = "vpc"

  tags = {
    Name = "CS-Vuln-EKS-NAT-EIP"
  }
}

# コスト優先で NAT は1つだけ（1a に配置）
resource "aws_nat_gateway" "nat" {
  count         = local.use_fargate ? 1 : 0
  allocation_id = aws_eip.nat[0].id
  subnet_id     = aws_subnet.public["a"].id

  tags = {
    Name = "CS-Vuln-EKS-NAT"
  }

  depends_on = [aws_route_table_association.public]
}

resource "aws_route_table" "private" {
  count  = local.use_fargate ? 1 : 0
  vpc_id = var.vpc_id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat[0].id
  }

  tags = {
    Name = "CS-Vuln-EKS-Private-RT"
  }
}

resource "aws_route_table_association" "private" {
  for_each = aws_subnet.private

  subnet_id      = each.value.id
  route_table_id = aws_route_table.private[0].id
}

# --- IAM ---------------------------------------------------------------------
resource "aws_iam_role" "cluster" {
  name = "cs-vuln-eks-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_iam_role" "node" {
  count = local.use_ec2 ? 1 : 0
  name  = "cs-vuln-eks-node-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "node" {
  for_each = local.use_ec2 ? toset([
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
  ]) : toset([])

  role       = aws_iam_role.node[0].name
  policy_arn = each.value
}

resource "aws_iam_role" "fargate_pod" {
  count = local.use_fargate ? 1 : 0
  name  = "cs-vuln-eks-fargate-pod-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "eks-fargate-pods.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "fargate_pod" {
  count      = local.use_fargate ? 1 : 0
  role       = aws_iam_role.fargate_pod[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSFargatePodExecutionRolePolicy"
}

# --- クラスタ -----------------------------------------------------------------
resource "aws_eks_cluster" "this" {
  name     = var.cluster_name
  version  = var.kubernetes_version
  role_arn = aws_iam_role.cluster.arn

  vpc_config {
    subnet_ids              = concat([for s in aws_subnet.public : s.id], [for s in aws_subnet.private : s.id])
    endpoint_public_access  = true # 意図的な設定不備: API エンドポイントを公開
    endpoint_private_access = true
    public_access_cidrs     = var.endpoint_public_access_cidrs
  }

  # terraform を実行した IAM プリンシパルにクラスタ管理者権限を付ける（kubectl 用）
  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = true
  }

  # 標準サポート終了後に延長サポート（$0.60/時）へ自動移行させない
  upgrade_policy {
    support_type = "STANDARD"
  }

  tags = {
    Name = "CS-Vuln-EKS"
  }

  depends_on = [aws_iam_role_policy_attachment.cluster]
}

# --- EC2 マネージドノードグループ（ec2 / hybrid） -------------------------------
resource "aws_eks_node_group" "ec2" {
  count = local.use_ec2 ? 1 : 0

  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "cs-vuln-ec2-nodes"
  node_role_arn   = aws_iam_role.node[0].arn
  subnet_ids      = [for s in aws_subnet.public : s.id]
  ami_type        = "AL2023_x86_64_STANDARD"
  instance_types  = [var.node_instance_type]

  scaling_config {
    desired_size = var.node_count
    min_size     = var.node_count
    max_size     = var.node_count
  }

  tags = {
    Name = "CS-Vuln-EKS-Node"
  }

  depends_on = [aws_iam_role_policy_attachment.node]
}

# --- Fargate プロファイル（fargate / hybrid） ----------------------------------
# プロファイルは1つにまとめる（同じクラスタのプロファイルは同時に作成/削除できないため）
resource "aws_eks_fargate_profile" "this" {
  count = local.use_fargate ? 1 : 0

  cluster_name           = aws_eks_cluster.this.name
  fargate_profile_name   = "cs-vuln-fargate"
  pod_execution_role_arn = aws_iam_role.fargate_pod[0].arn
  subnet_ids             = [for s in aws_subnet.private : s.id]

  dynamic "selector" {
    for_each = local.fargate_selectors
    content {
      namespace = selector.value.namespace
      labels    = selector.value.labels
    }
  }

  depends_on = [
    aws_iam_role_policy_attachment.fargate_pod,
    aws_route_table_association.private, # Pod がイメージを pull できるよう NAT 経路を先に作る
  ]
}

# CoreDNS をマネージドアドオンにする
#   fargate 単体ではノードが無いので computeType = Fargate で Fargate 上に置く
#   ec2 / hybrid では既定どおり EC2 ノードで動かす
resource "aws_eks_addon" "coredns" {
  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = "coredns"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  configuration_values        = var.mode == "fargate" ? jsonencode({ computeType = "Fargate" }) : jsonencode({})

  depends_on = [
    aws_eks_fargate_profile.this,
    aws_eks_node_group.ec2,
  ]
}
