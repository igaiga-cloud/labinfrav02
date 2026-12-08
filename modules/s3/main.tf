# =============================================================================
# 公開S3バケット（機微データ入り）
#  意図的な設定不備:
#   - バケット単位の Block Public Access をすべて無効化
#   - バケットポリシーで Principal "*" に GetObject / ListBucket を許可
#   - ダミーの個人情報（氏名/メール/電話/テスト用カード番号）と認証情報風ファイルを配置
#  ※ 中身はすべて架空データ。実在の認証情報は絶対に置かないこと
#  ※ アカウント単位の Block Public Access が有効だとポリシー適用で AccessDenied になります
# =============================================================================

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "public_data" {
  bucket        = "cs-vuln-customer-data-${data.aws_caller_identity.current.account_id}"
  force_destroy = true

  tags = {
    Name = "CS-Vuln-Public-Customer-Data"
  }
}

resource "aws_s3_bucket_public_access_block" "public_data" {
  bucket = aws_s3_bucket.public_data.id

  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_policy" "public_read" {
  bucket = aws_s3_bucket.public_data.id

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Sid       = "PublicRead"
        Effect    = "Allow"
        Principal = "*"
        Action    = ["s3:GetObject", "s3:ListBucket"]
        Resource = [
          aws_s3_bucket.public_data.arn,
          "${aws_s3_bucket.public_data.arn}/*"
        ]
      }
    ]
  })

  depends_on = [aws_s3_bucket_public_access_block.public_data]
}

resource "aws_s3_object" "customers" {
  bucket       = aws_s3_bucket.public_data.id
  key          = "export/customers.csv"
  source       = "${path.module}/files/customers.csv"
  etag         = filemd5("${path.module}/files/customers.csv")
  content_type = "text/csv; charset=utf-8"
}

resource "aws_s3_object" "db_backup_env" {
  bucket       = aws_s3_bucket.public_data.id
  key          = "backup/db_backup.env"
  source       = "${path.module}/files/db_backup.env"
  etag         = filemd5("${path.module}/files/db_backup.env")
  content_type = "text/plain"
}
