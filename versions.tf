terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      # 認証なし関数URLに必要な2つのリソースポリシーを自動付与させるため
      version = ">= 6.28.0" # v6.28.0 で自動付与に対応
    }
    archive = {
      source = "hashicorp/archive"
    }
    random = {
      source = "hashicorp/random"
    }
    tls = {
      source = "hashicorp/tls"
    }
    local = {
      source = "hashicorp/local"
    }
    null = {
      source = "hashicorp/null"
    }
  }
}
