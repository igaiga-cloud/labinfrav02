variable "mode" {
  description = "fargate / ec2 / hybrid（none のときはルートでモジュール自体を作らない）"
  type        = string
}

variable "cluster_name" {
  type    = string
  default = "cs-vuln-eks"
}

variable "kubernetes_version" {
  description = "null なら EKS の既定（作成時点の最新）"
  type        = string
  default     = null
}

variable "vpc_id" {
  type = string
}

variable "igw_route_table_id" {
  description = "Internet Gateway 向けルートを持つ既存ルートテーブル（EKS 用パブリックサブネットに関連付け）"
  type        = string
}

variable "endpoint_public_access_cidrs" {
  description = "EKS API エンドポイントの公開元 CIDR"
  type        = list(string)
}

variable "node_instance_type" {
  type = string
}

variable "node_count" {
  type = number
}

variable "fargate_sensor_namespaces" {
  description = "fargate モードで Fargate プロファイルに含める Falcon 用 namespace"
  type        = list(string)
}
