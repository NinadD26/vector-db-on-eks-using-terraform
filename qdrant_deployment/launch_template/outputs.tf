output "launch_template_id" {
  description = "Launch template ID — consumed by node_group stage"
  value       = aws_launch_template.qdrant_eks_lt.id
}

output "launch_template_name" {
  description = "Launch template name"
  value       = aws_launch_template.qdrant_eks_lt.name
}

output "launch_template_latest_version" {
  description = "Latest launch template version number — pinned in node group"
  value       = aws_launch_template.qdrant_eks_lt.latest_version
}
