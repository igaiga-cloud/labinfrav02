variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  description = "EC2 を配置するパブリックサブネット"
  type        = string
}

variable "region" {
  type = string
}

variable "exposure_cidr" {
  description = "SSH/HTTP を公開する送信元 CIDR（0.0.0.0/0 でないと一部のクラウドリスク/IOMは出ません）"
  type        = string
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "ec2_ami_id" {
  description = "AMI ID を直接指定する場合（空なら ami_name_pattern で検索）"
  type        = string
  default     = ""
}

variable "ami_name_pattern" {
  description = "古い Ubuntu AMI の名前パターン"
  type        = string
}

variable "container_image" {
  description = "EC2 上で動かす脆弱Webアプリのイメージ"
  type        = string
}

variable "ecs_deploy_policy_arn" {
  description = "EC2 ロールにも付与する ECS と同じ高権限ポリシー（ecs-deploy-policy）の ARN"
  type        = string
}
