output "bucket_name" {
  value = aws_s3_bucket.public_data.bucket
}

output "public_object_url" {
  value = "https://${aws_s3_bucket.public_data.bucket_regional_domain_name}/${aws_s3_object.customers.key}"
}

output "bucket_arn" {
  value = aws_s3_bucket.public_data.arn
}

output "customers_key" {
  value = aws_s3_object.customers.key
}
