variable "region" {
  description = "AWS region"
  default     = "ap-northeast-1" #対象のリージョンを指定
}

variable "account_id" {
  description = "AWS account ID."
  type        = string
  default     = "" #自身のアカウントIDを指定（terraform.tfvars で指定）

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id に12桁の AWS アカウントIDを terraform.tfvars で指定してください。"
  }
}

# 通常は AWS_PROFILE（aws configure で登録したプロファイル）を使うため null のままでOK
# 直接指定したい場合だけ terraform.tfvars に書く（variables.tf には書かない）
variable "aws_access_key" {
  description = "AWS access key"
  type        = string
  default     = null
  sensitive   = true
}

variable "aws_secret_key" {
  description = "AWS secret key"
  type        = string
  default     = null
  sensitive   = true
}

variable "exposure_cidr" {
  description = "外部公開EC2の SSH/HTTP 送信元 CIDR（0.0.0.0/0 でないと一部のクラウドリスク/IOMは出ません）"
  type        = string
  default     = "0.0.0.0/0"
}

variable "ec2_instance_type" {
  description = "外部公開EC2のインスタンスタイプ"
  type        = string
  default     = "t3.micro"
}

variable "ec2_ami_id" {
  description = "外部公開EC2の AMI ID（空なら ec2_ami_name_pattern で古い Ubuntu を検索）"
  type        = string
  default     = ""
}

variable "ec2_ami_name_pattern" {
  description = "古い Ubuntu AMI の名前パターン（見つからない場合は年月を変更するか ec2_ami_id を指定）"
  type        = string
  default     = "ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-2024*"
}


# --- 追加リスクの ON/OFF ------------------------------------------------------
variable "enable_lambda" {
  description = "認証なし Lambda 関数URL を作成する"
  type        = bool
  default     = true
}

variable "enable_rds" {
  description = "パブリック RDS を作成する（作成/削除に各5〜10分程度）"
  type        = bool
  default     = true
}
