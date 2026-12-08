output "cluster_name" {
  value = aws_ecs_cluster.cluster.name
}

# ELBのDNS名を出力
output "elb_dns_name" {
  value = aws_lb.elb.dns_name
}

# EC2 ロールにも同じ高権限ポリシーを付けるために出力
output "ecs_deploy_policy_arn" {
  value = aws_iam_policy.ecs_deploy_policy.arn
}
