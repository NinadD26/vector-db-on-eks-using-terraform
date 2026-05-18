variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-west-2"
}

variable "environment" {
  description = "Branch name / environment — injected by CI"
  type        = string
}

variable "account_id" {
  description = "AWS account ID — used to build ARNs"
  type        = string
  default     = "235546316205"
}

variable "cluster_name" {
  description = "EKS cluster name — used to scope node role trust policy"
  type        = string
  # Constructed in CI as: qdrant-<branch>-EKS
}

# ── OIDC issuer ───────────────────────────────────────────────────────────────
# This is only needed for IRSA-style roles (vpc-cni uses Pod Identity so
# no OIDC needed there, but we keep it for future IRSA add-ons).
variable "oidc_issuer_url" {
  description = "EKS OIDC issuer URL — only needed post-cluster creation (leave blank on first run)"
  type        = string
  default     = ""
}




