# =============================================================================
# 外部公開EC2（足がかり用）x 2台
#   - nosensor : センサー未導入のまま（「センサーなし」系リスクの表示用）
#   - sensor   : デモ中に FCS の機能でセンサーを導入（ランタイム検知の表示用）
#  両方とも SSM マネージドノード（AmazonSSMManagedInstanceCore）
#  意図的な設定不備:
#   - パブリックIP + SG で 22/80 を exposure_cidr（既定 0.0.0.0/0）に公開
#   - IMDSv1 有効（http_tokens = optional）
#   - インスタンスプロファイルに AmazonS3FullAccess（"FullAccess" 名の管理ポリシー）
#   - user-data とディスク上に IAM ユーザーのアクセスキーを平文で埋め込み
#   - 古い Ubuntu AMI + 自動更新停止（OS脆弱性を残す）
#   - ルートEBS 非暗号化
#   - Falcon センサー未導入（sensor 側はデモ中に導入）
# =============================================================================

data "aws_caller_identity" "current" {}

# 古い Ubuntu AMI（パターンに一致する中で最新のもの）。ec2_ami_id 指定時はそちらを優先
data "aws_ami" "old_ubuntu" {
  count              = var.ec2_ami_id == "" ? 1 : 0
  most_recent        = true
  owners             = ["099720109477"] # Canonical
  include_deprecated = true

  filter {
    name   = "name"
    values = [var.ami_name_pattern]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

locals {
  ami_id = var.ec2_ami_id != "" ? var.ec2_ami_id : data.aws_ami.old_ubuntu[0].id

  instances = {
    nosensor = {
      name         = "CS-Vuln-Web-EC2-NoSensor"
      falcon_label = "none"
    }
    sensor = {
      name         = "CS-Vuln-Web-EC2-Sensor"
      falcon_label = "install-via-fcs"
    }
  }
}

# -----------------------------------------------------------------------------
# SSH キーペア（ローカルに pem を出力）
# -----------------------------------------------------------------------------
resource "tls_private_key" "ssh" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "ssh" {
  key_name   = "cs-vuln-ec2-key"
  public_key = tls_private_key.ssh.public_key_openssh
}

resource "local_sensitive_file" "ssh_private_key" {
  content         = tls_private_key.ssh.private_key_pem
  filename        = "${path.root}/cs-vuln-ec2.pem"
  file_permission = "0600"
}

# -----------------------------------------------------------------------------
# セキュリティグループ（SSH/HTTP を公開）
# -----------------------------------------------------------------------------
resource "aws_security_group" "web_ec2_sg" {
  name        = "cs-vuln-web-ec2-sg"
  description = "Intentionally exposed SG for CS vuln demo"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH from anywhere (intentional misconfiguration)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.exposure_cidr]
  }

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.exposure_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "CS-Vuln-Web-EC2-SG"
  }
}

# -----------------------------------------------------------------------------
# インスタンスプロファイル（S3FullAccess = 過剰権限）
# -----------------------------------------------------------------------------
resource "aws_iam_role" "web_ec2_role" {
  name = "cs-vuln-web-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Action    = "sts:AssumeRole",
        Effect    = "Allow",
        Principal = { Service = "ec2.amazonaws.com" }
      }
    ]
  })
}

# 名前に "FullAccess" を含む管理ポリシー → IMDSv1 と組み合わせて高権限扱い
resource "aws_iam_role_policy_attachment" "web_ec2_s3_full" {
  role       = aws_iam_role.web_ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3FullAccess"
}

# 偵察用の参照権限（user-data の読み取りも可能）
resource "aws_iam_role_policy" "web_ec2_recon" {
  name = "cs-vuln-web-ec2-recon"
  role = aws_iam_role.web_ec2_role.id

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect = "Allow",
        Action = [
          "ec2:Describe*",
          "ec2:DescribeInstanceAttribute",
          "iam:List*",
          "iam:Get*",
          "secretsmanager:ListSecrets"
        ],
        Resource = "*"
      }
    ]
  })
}

# SSM マネージドノード化（Session Manager / Run Command）
resource "aws_iam_role_policy_attachment" "web_ec2_ssm_core" {
  role       = aws_iam_role.web_ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# ECS タスクロールと同じ高権限ポリシー（ssm:* / ec2:* / ecs:* / ecr:* / iam:PassRole など）
#  → EC2 侵害時にも ECS と同等の権限昇格リスクを持たせる
resource "aws_iam_role_policy_attachment" "web_ec2_ecs_deploy" {
  role       = aws_iam_role.web_ec2_role.name
  policy_arn = var.ecs_deploy_policy_arn
}

resource "aws_iam_instance_profile" "web_ec2_profile" {
  name = "cs-vuln-web-ec2-profile"
  role = aws_iam_role.web_ec2_role.name
}

# -----------------------------------------------------------------------------
# ハードコード用 IAM ユーザー（長期アクセスキー）
#  PassRole + RunInstances で既存の ec2-admin-profile 付きインスタンスを起動可能
#  → 権限昇格パスにつながる
# -----------------------------------------------------------------------------
resource "aws_iam_user" "ci_user" {
  name = "cs-vuln-ci-deploy-user"
  tags = {
    Purpose = "legacy-ci"
  }
}

resource "aws_iam_access_key" "ci_user" {
  user = aws_iam_user.ci_user.name
}

resource "aws_iam_user_policy" "ci_user" {
  name = "cs-vuln-ci-deploy-policy"
  user = aws_iam_user.ci_user.name

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect = "Allow",
        Action = [
          "ec2:RunInstances",
          "ec2:Describe*",
          "ec2:CreateTags",
          "ec2:AssociateIamInstanceProfile"
        ],
        Resource = "*"
      },
      {
        Effect   = "Allow",
        Action   = "iam:PassRole",
        Resource = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/ec2-admin"
      },
      {
        Effect   = "Allow",
        Action   = ["iam:ListInstanceProfiles", "iam:ListRoles", "iam:GetRole"],
        Resource = "*"
      }
    ]
  })
}

# -----------------------------------------------------------------------------
# EC2 インスタンス
# -----------------------------------------------------------------------------
resource "aws_instance" "web" {
  for_each = local.instances

  ami                         = local.ami_id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [aws_security_group.web_ec2_sg.id]
  associate_public_ip_address = true
  key_name                    = aws_key_pair.ssh.key_name
  iam_instance_profile        = aws_iam_instance_profile.web_ec2_profile.name

  # IMDSv1 有効（意図的）
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "optional"
    http_put_response_hop_limit = 2
  }

  # ルートEBS 非暗号化（意図的）
  root_block_device {
    volume_size = 10
    volume_type = "gp3"
    encrypted   = false
  }

  # user-data に平文のアクセスキー（意図的）
  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    aws_access_key_id     = aws_iam_access_key.ci_user.id
    aws_secret_access_key = aws_iam_access_key.ci_user.secret
    aws_region            = var.region
    container_image       = var.container_image
  })
  user_data_replace_on_change = true

  tags = {
    Name         = each.value.name
    Role         = "public-web"
    FalconSensor = each.value.falcon_label
  }

  depends_on = [aws_iam_role_policy_attachment.web_ec2_ssm_core]
}
