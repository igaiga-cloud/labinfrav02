output "cluster_name" {
  value = aws_eks_cluster.this.name
}

output "mode" {
  value = var.mode
}

output "update_kubeconfig_command" {
  value = "aws eks update-kubeconfig --region ${data.aws_region.current.region} --name ${aws_eks_cluster.this.name}"
}

output "app_namespaces" {
  description = "脆弱アプリ（k8s/ のマニフェスト）を置く namespace"
  value = compact([
    contains(["ec2", "hybrid"], var.mode) ? "vuln-ec2" : "",
    contains(["fargate", "hybrid"], var.mode) ? "vuln-fargate" : "",
  ])
}
