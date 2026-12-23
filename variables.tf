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

# --- EKS シナリオ（任意） ----------------------------------------------------
variable "eks_mode" {
  description = "EKS シナリオ: none（作らない）/ fargate（Fargate 単体）/ ec2（EC2 ノード単体）/ hybrid（両方）"
  type        = string
  default     = "none"

  validation {
    condition     = contains(["none", "fargate", "ec2", "hybrid"], var.eks_mode)
    error_message = "eks_mode は none / fargate / ec2 / hybrid のいずれかを指定してください。"
  }
}

variable "eks_kubernetes_version" {
  description = "EKS の Kubernetes バージョン（null なら作成時点の EKS 既定）"
  type        = string
  default     = null
}

variable "eks_node_instance_type" {
  description = "EC2 ノードのインスタンスタイプ（ec2 / hybrid）"
  type        = string
  default     = "t3.medium"
}

variable "eks_node_count" {
  description = "EC2 ノードの台数（ec2 / hybrid）"
  type        = number
  default     = 1
}

variable "eks_fargate_sensor_namespaces" {
  description = "fargate モードで Fargate プロファイルに含める Falcon 用 namespace（最大3つ）"
  type        = list(string)
  default     = ["falcon-system", "falcon-kac", "falcon-image-analyzer"]

  validation {
    condition     = length(var.eks_fargate_sensor_namespaces) <= 3
    error_message = "Fargate プロファイルのセレクタは5つまでのため、ここは3つ以内にしてください（アプリと CoreDNS で2つ使用）。"
  }
}
