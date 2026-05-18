variable "region" {
  type    = string
  default = "us-west-2"
}

variable "environment" {
  type = string
}

variable "cluster_name" {
  description = "EKS cluster name — from eks_cluster stage"
  type        = string
}

variable "node_group_name" {
  description = "Node group name — from CI artifact"
  type        = string
}

variable "launch_template_name" {
  description = "Launch template name — from launch_template stage"
  type        = string
}

variable "launch_template_version" {
  description = "Launch template version — from launch_template stage"
  type        = string
}

# ── Node sizing ───────────────────────────────────────────────────────────────
variable "instance_types" {
  description = "List of instance types — first is preferred, rest are fallback"
  type        = list(string)
  default     = ["c5.12xlarge"]
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_min_size" {
  type    = number
  default = 1
}

variable "node_max_size" {
  type    = number
  default = 4
}

# ── Networking ────────────────────────────────────────────────────────────────
variable "private_subnet_ids" {
  description = "Private subnets for nodes — must match cluster subnets"
  type        = list(string)
  default     = [
    "subnet-0d22262aa4913f271",            # ← replace
    "subnet-0a2a9d3abb98e97f3",
  ]
}

# ── IAM — injected from iam_roles_setup stage via TF_VAR ─────────────────────
variable "node_role_arn" {
  description = "IAM role ARN for EKS nodes — injected from iam_roles_setup"
  type        = string
}

variable "ebs_csi_role_arn" {
  description = "IAM role ARN for EBS CSI driver Pod Identity — injected from iam_roles_setup"
  type        = string
}

variable "cloudwatch_role_arn" {
  description = "IAM role ARN for CloudWatch Observability Pod Identity — injected from iam_roles_setup"
  type        = string
}

# ── Add-on versions ───────────────────────────────────────────────────────────
variable "coredns_version" {
  type    = string
  default = "v1.11.1-eksbuild.9"
}

variable "ebs_csi_version" {
  type    = string
  default = "v1.30.0-eksbuild.1"
}

variable "cloudwatch_version" {
  type    = string
  default = "v1.7.0-eksbuild.1"
}

variable "node_security_group_id" {
  description = "Node security group ID — Karpenter tags this for EC2NodeClass discovery"
  type        = string
  default     = "sg-08860ee51d8fbc936"   # your existing node SG
}

