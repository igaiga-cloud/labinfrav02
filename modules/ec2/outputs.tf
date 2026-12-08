output "instances" {
  description = "各EC2の情報"
  value = {
    for k, v in aws_instance.web : k => {
      instance_id = v.id
      public_ip   = v.public_ip
      ssh_command = "ssh -i ${local_sensitive_file.ssh_private_key.filename} ubuntu@${v.public_ip}"
      ssm_command = "aws ssm start-session --target ${v.id}"
    }
  }
}

output "sensor_instance_id" {
  value = aws_instance.web["sensor"].id
}

output "nosensor_instance_id" {
  value = aws_instance.web["nosensor"].id
}

output "ami_id" {
  value = local.ami_id
}

output "ci_user_access_key_id" {
  value = aws_iam_access_key.ci_user.id
}
