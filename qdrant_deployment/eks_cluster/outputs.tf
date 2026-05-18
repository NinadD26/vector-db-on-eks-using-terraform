output "cluster_name" {
  description = "EKS cluster name — passed to downstream stages via dotenv artifact"
  value       = aws_eks_cluster.qdrant_cluster.name
}

output "cluster_endpoint" {
  description = "EKS API server endpoint"
  value       = aws_eks_cluster.qdrant_cluster.endpoint
}

output "cluster_certificate_authority" {
  description = "Base64-encoded cluster CA (used in launch template bootstrap)"
  value       = aws_eks_cluster.qdrant_cluster.certificate_authority[0].data
  sensitive   = true
}

output "cluster_oidc_issuer" {
  description = "OIDC issuer URL (used for IRSA)"
  value       = aws_eks_cluster.qdrant_cluster.identity[0].oidc[0].issuer
}

output "oidc_provider_arn" {
  description = "OIDC provider ARN (used for IRSA trust policies)"
  value       = aws_iam_openid_connect_provider.eks_oidc.arn
}

output "cluster_security_group_id" {
  description = "Cluster-managed security group ID"
  value       = aws_eks_cluster.qdrant_cluster.vpc_config[0].cluster_security_group_id
}
