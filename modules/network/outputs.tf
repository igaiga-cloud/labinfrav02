output "vpc_id" {
  value = aws_vpc.vpc.id
}

output "subnet_ids" {
  value = [aws_subnet.subnet_a.id, aws_subnet.subnet_b.id]
}

output "security_group_id" {
  value = aws_security_group.ecs_sg.id
}

# EKS 用パブリックサブネットを同じ IGW ルートに関連付けるために出力
output "route_table_id" {
  value = aws_route_table.routetable.id
}
