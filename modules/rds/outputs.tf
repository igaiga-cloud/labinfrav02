output "endpoint" {
  value = aws_db_instance.public.address
}

output "username" {
  value = aws_db_instance.public.username
}

output "password" {
  value     = random_password.db.result
  sensitive = true
}
