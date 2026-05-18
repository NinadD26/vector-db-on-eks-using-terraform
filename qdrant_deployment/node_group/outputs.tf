output "node_group_arn" {
  description = "Node group ARN"
  value       = aws_eks_node_group.qdrant_ng.arn
}

output "node_group_status" {
  description = "Node group status at apply time"
  value       = aws_eks_node_group.qdrant_ng.status
}

output "node_group_name" {
  description = "Node group name — passed to qdrant_setup stage"
  value       = aws_eks_node_group.qdrant_ng.node_group_name
}
