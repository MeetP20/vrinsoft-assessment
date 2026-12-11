output "cluster_name" {
  value = aws_eks_cluster.this.name
}
output "cluster_security_group_id" {
  value = aws_security_group.cluster.id
}
output "oidc_provider_arn" {
  value = aws_iam_openid_connect_provider.cluster.arn
}
output "oidc_issuer_url" {
  value = aws_eks_cluster.this.identity[0].oidc[0].issuer
}
