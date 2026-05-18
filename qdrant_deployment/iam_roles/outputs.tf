output "cluster_role_arn" {
  description = "EKS cluster control plane role ARN → eks_cluster stage"
  value       = aws_iam_role.eks_cluster_role.arn
}

output "node_role_arn" {
  description = "EC2 node role ARN → launch_template + node_group stages"
  value       = aws_iam_role.eks_node_role.arn
}

output "node_instance_profile_arn" {
  description = "EC2 instance profile ARN → launch_template (attached to EC2)"
  value       = aws_iam_instance_profile.eks_node_profile.arn
}

output "node_instance_profile_name" {
  description = "EC2 instance profile name → launch_template data source lookup"
  value       = aws_iam_instance_profile.eks_node_profile.name
}

output "vpc_cni_role_arn" {
  description = "vpc-cni Pod Identity role ARN → eks_cluster stage"
  value       = aws_iam_role.vpc_cni_role.arn
}

output "ebs_csi_role_arn" {
  description = "EBS CSI Pod Identity role ARN → node_group stage"
  value       = aws_iam_role.ebs_csi_role.arn
}

output "cloudwatch_role_arn" {
  description = "CloudWatch Observability Pod Identity role ARN → node_group stage"
  value       = aws_iam_role.cloudwatch_role.arn
}


#LB#

output "alb_controller_role_arn" {
  value = aws_iam_role.alb_controller_role.arn
}

output "karpenter_controller_role_arn" {
  description = "Karpenter controller Pod Identity role ARN → qdrant_deploy stage"
  value       = aws_iam_role.karpenter_controller_role.arn
}

output "karpenter_node_role_arn" {
  description = "Karpenter node IAM role ARN → aws-auth ConfigMap"
  value       = aws_iam_role.karpenter_node_role.arn
}

output "karpenter_node_instance_profile_name" {
  description = "Instance profile name → EC2NodeClass.spec.role reference"
  value       = aws_iam_instance_profile.karpenter_node_profile.name
}
