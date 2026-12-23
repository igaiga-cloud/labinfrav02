output "ecs_cluster_name" {
  value = module.ecs.cluster_name
}

output "elb_dns_name" {
  value = module.ecs.elb_dns_name
}

output "web_ec2_instances" {
  value = module.ec2.instances
}

output "web_ec2_ami_id" {
  value = module.ec2.ami_id
}

output "public_bucket_name" {
  value = module.s3.bucket_name
}

output "public_object_url" {
  value = module.s3.public_object_url
}


output "lambda_function_url" {
  value = var.enable_lambda ? module.lambda[0].function_url : null
}

output "rds_endpoint" {
  value = var.enable_rds ? module.rds[0].endpoint : null
}

output "rds_password" {
  value     = var.enable_rds ? module.rds[0].password : null
  sensitive = true
}


output "eks_cluster_name" {
  value = var.eks_mode == "none" ? null : module.eks[0].cluster_name
}

output "eks_update_kubeconfig_command" {
  value = var.eks_mode == "none" ? null : module.eks[0].update_kubeconfig_command
}

output "eks_app_namespaces" {
  value = var.eks_mode == "none" ? null : module.eks[0].app_namespaces
}
