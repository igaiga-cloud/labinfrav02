provider "aws" {
  region     = var.region
  access_key = var.aws_access_key
  secret_key = var.aws_secret_key
}

module "network" {
  source = "./modules/network"
}

module "ecs" {
  source = "./modules/ecs"

  region            = var.region
  account_id        = var.account_id
  vpc_id            = module.network.vpc_id
  subnet_ids        = module.network.subnet_ids
  security_group_id = module.network.security_group_id
}

# 外部公開EC2（足がかり用）x 2台（nosensor / sensor）
module "ec2" {
  source = "./modules/ec2"

  region           = var.region
  vpc_id           = module.network.vpc_id
  subnet_id        = module.network.subnet_ids[0]
  exposure_cidr    = var.exposure_cidr
  instance_type    = var.ec2_instance_type
  ec2_ami_id       = var.ec2_ami_id
  ami_name_pattern = var.ec2_ami_name_pattern
  container_image  = "prex55/vuln_fshare:latest"

  # ECS タスクロールと同じ高権限ポリシーを EC2 ロールにも付与
  ecs_deploy_policy_arn = module.ecs.ecs_deploy_policy_arn
}

# 公開S3バケット（機微データ入り）
module "s3" {
  source = "./modules/s3"
}


# 認証なしの Lambda 関数URL
module "lambda" {
  source = "./modules/lambda"
  count  = var.enable_lambda ? 1 : 0

  data_bucket_name = module.s3.bucket_name
  data_bucket_arn  = module.s3.bucket_arn
  data_key         = module.s3.customers_key
}

# パブリックアクセス可能な RDS
module "rds" {
  source = "./modules/rds"
  count  = var.enable_rds ? 1 : 0

  vpc_id        = module.network.vpc_id
  subnet_ids    = module.network.subnet_ids
  exposure_cidr = var.exposure_cidr
}

# EKS シナリオ（任意。eks_mode = "none" のときは何も作らない）
module "eks" {
  source = "./modules/eks"
  count  = var.eks_mode == "none" ? 0 : 1

  mode                         = var.eks_mode
  kubernetes_version           = var.eks_kubernetes_version
  vpc_id                       = module.network.vpc_id
  igw_route_table_id           = module.network.route_table_id
  endpoint_public_access_cidrs = [var.exposure_cidr]
  node_instance_type           = var.eks_node_instance_type
  node_count                   = var.eks_node_count
  fargate_sensor_namespaces    = var.eks_fargate_sensor_namespaces
}
