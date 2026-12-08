terraform {
  required_version = "1.6.6"
  backend "s3" {
    # bucket はアカウントごとに名前が異なるため、ここには書かずに
    # terraform init -backend-config="bucket=<バケット名>" で指定する
    key    = "labinfrav02/terraform.tfstate" # tfstate名を指定する
    region = "ap-northeast-1"
  }
}
