variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-west-2"
}

variable "cluster_name" {
  description = "EKS cluster name — injected by CI as qdrant-<branch>-EKS"
  type        = string
}

variable "environment" {
  description = "Branch name / environment (e.g. dev, staging, main)"
  type        = string
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version"
  type        = string
  default     = "1.31"
}

# ── Networking (VPC already exists) ──────────────────────────────────────────
variable "vpc_id" {
  description = "Existing VPC ID"
  type        = string
  default     = "vpc-012eb5522b9153a4e"   # ← replace with your VPC
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for EKS control plane ENIs"
  type        = list(string)
  default     = [
    "subnet-0d22262aa4913f271",            # ← replace
    "subnet-0a2a9d3abb98e97f3",            # ← replace
  ]
}

# ── IAM ───────────────────────────────────────────────────────────────────────
variable "cluster_role_arn" {
  description = "IAM role ARN for the EKS cluster control plane"
  type        = string
  default     = "arn:aws:iam::235546316205:role/qdrant-eks-cluster-role"  # ← replace
}

variable "vpc_cni_role_arn" {
  description = "IAM role ARN for the vpc-cni Pod Identity association"
  type        = string
  default     = "arn:aws:iam::235546316205:role/qdrant-vpc-cni-role"     # ← replace
}

# ── Add-on versions (pin these; check with `aws eks describe-addon-versions`) ─
variable "kube_proxy_version" {
  description = "kube-proxy managed add-on version"
  type        = string
  default     = "v1.31.3-eksbuild.2"
}

variable "vpc_cni_version" {
  description = "vpc-cni managed add-on version"
  type        = string
  default     = "v1.20.4-eksbuild.2"
}


variable "karpenter_controller_role_arn" {
  description = "Karpenter controller Pod Identity role ARN — injected from iam_roles_setup"
  type        = string
}

