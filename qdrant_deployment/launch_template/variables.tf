variable "region" {
  type    = string
  default = "us-west-2"
}

variable "environment" {
  type = string
}

variable "cluster_name" {
  description = "EKS cluster name — from eks_cluster stage artifact"
  type        = string
}

variable "launch_template_name" {
  description = "Name for the EC2 launch template — injected by CI"
  type        = string
}

variable "node_group_name" {
  description = "Node group name — used in bootstrap userdata"
  type        = string
}

variable "api_server_endpoint" {
  description = "EKS API server endpoint — from eks_cluster stage artifact"
  type        = string
}

variable "certificate_authority" {
  description = "Base64 cluster CA — from eks_cluster stage artifact"
  type        = string
  sensitive   = true
}

# ── Node sizing ───────────────────────────────────────────────────────────────
variable "instance_type" {
  description = "EC2 instance type for Qdrant nodes"
  type        = string
  default     = "c5.12xlarge"   # memory-optimised; tune per vector workload
}

variable "node_volume_size_gb" {
  description = "Root EBS volume size for nodes (OS + containerd)"
  type        = number
  default     = 50
}

variable "node_role_arn" {
  description = "IAM role ARN attached to EKS nodes — injected from iam_roles_setup"
  type        = string
}

# variable "node_instance_profile_name" {
#   description = "EC2 instance profile name for EKS nodes — injected from iam_roles_setup"
#   type        = string
# }

variable "node_security_group_id" {
  description = "Security group ID for EKS nodes"
  type        = string
  default     = "sg-08860ee51d8fbc936"
}

variable "ami_id" {
  description = "EKS-optimised Amazon Linux 2 AMI for k8s 1.29 in us-west-2"
  type        = string
  default     = "ami-075983a78aa26ba71"
}
