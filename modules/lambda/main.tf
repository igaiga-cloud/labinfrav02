# =============================================================================
# 認証なしの Lambda 関数URL（IOM: Lambda function URL configured with NO authentication）
#  意図的な設定不備:
#   - 関数URL authorization_type = "NONE"（誰でも呼び出し可能）
#   - 機微データ入りS3を読む権限（公開コンピュートが機微データにアクセス）
#   - 環境変数に平文のダミー認証情報
# =============================================================================

data "archive_file" "app" {
  type        = "zip"
  source_file = "${path.module}/src/app.py"
  output_path = "${path.module}/build/app.zip"
}

resource "aws_iam_role" "lambda" {
  name = "cs-vuln-public-api-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect    = "Allow",
        Principal = { Service = "lambda.amazonaws.com" },
        Action    = "sts:AssumeRole"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "lambda_s3" {
  name = "cs-vuln-public-api-s3-read"
  role = aws_iam_role.lambda.id

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect   = "Allow",
        Action   = ["s3:GetObject", "s3:ListBucket"],
        Resource = [var.data_bucket_arn, "${var.data_bucket_arn}/*"]
      }
    ]
  })
}

# destroy 時に残らないよう、ロググループを Terraform 管理にする
resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/cs-vuln-public-customer-api"
  retention_in_days = 7
}

resource "aws_lambda_function" "api" {
  function_name    = "cs-vuln-public-customer-api"
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.12"
  handler          = "app.handler"
  filename         = data.archive_file.app.output_path
  source_code_hash = data.archive_file.app.output_base64sha256
  timeout          = 10
  memory_size      = 128

  environment {
    variables = {
      DATA_BUCKET = var.data_bucket_name
      DATA_KEY    = var.data_key
      # 意図的な平文のダミー認証情報
      ADMIN_API_TOKEN = "dummy-admin-token-0123456789abcdef"
      DB_PASSWORD     = "P@ssw0rd123!"
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy_attachment.lambda_basic,
  ]
}

# 認証なしの関数URL
#  AWS provider の新しいバージョンでは、NONE の場合に必要な2つのリソースポリシー
#  （InvokeFunctionUrl / InvokeFunction + InvokedViaFunctionUrl）を自動で付与します
resource "aws_lambda_function_url" "api" {
  function_name      = aws_lambda_function.api.function_name
  authorization_type = "NONE"

  cors {
    allow_origins = ["*"]
    allow_methods = ["GET"]
  }
}
