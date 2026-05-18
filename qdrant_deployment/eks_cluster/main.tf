terraform {
  backend "s3" {}
}
provider "aws" {
  region = var.region
}

data "aws_eks_addon_version" "latest_vpc_cni" {
  addon_name         = "vpc-cni"
  kubernetes_version = aws_eks_cluster.qdrant_cluster.version
  most_recent        = true
}


# ── EKS Cluster ───────────────────────────────────────────────────────────────
resource "aws_eks_cluster" "qdrant_cluster" {
  name     = var.cluster_name
  version  = var.kubernetes_version
  role_arn = var.cluster_role_arn

  vpc_config {
    subnet_ids              = var.private_subnet_ids
    endpoint_private_access = true
    endpoint_public_access  = false   # private cluster — access via VPN/VDI
  }

  access_config {
    authentication_mode                         = "API_AND_CONFIG_MAP"
    bootstrap_cluster_creator_admin_permissions = true
  }

  enabled_cluster_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
    
  }

  lifecycle {
    prevent_destroy = true          # safety net — must be explicitly overridden
    ignore_changes  = [access_config]
  }
}

# ── OIDC Provider (required for IRSA) ─────────────────────────────────────────
data "tls_certificate" "eks_oidc" {
  url = aws_eks_cluster.qdrant_cluster.identity[0].oidc[0].issuer
}

resource "aws_iam_openid_connect_provider" "eks_oidc" {
  url             = aws_eks_cluster.qdrant_cluster.identity[0].oidc[0].issuer
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.eks_oidc.certificates[0].sha1_fingerprint]
  # Note: tags omitted — requires iam:TagOpenIDConnectProvider which may not
  # be available on all runner roles. Add once GitlabRunnerRole has the permission.
}

# ── kube-proxy add-on ─────────────────────────────────────────────────────────
resource "aws_eks_addon" "kube_proxy" {
  cluster_name             = aws_eks_cluster.qdrant_cluster.name
  addon_name               = "kube-proxy"
  addon_version            = var.kube_proxy_version
  resolve_conflicts_on_update = "OVERWRITE"

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}



# 1. Pod Identity Agent Addon (Must be in the Cluster file)
resource "aws_eks_addon" "pod_identity_agent" {
  cluster_name                = aws_eks_cluster.qdrant_cluster.name
  addon_name                  = "eks-pod-identity-agent"
  addon_version               = "v1.3.0-eksbuild.1" # or your specified version
  resolve_conflicts_on_update = "OVERWRITE"

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# 2. VPC CNI Association (Ensure this block wasn't accidentally deleted!)
resource "aws_eks_pod_identity_association" "vpc_cni" {
  cluster_name    = aws_eks_cluster.qdrant_cluster.name
  namespace       = "kube-system"
  service_account = "aws-node"
  role_arn        = var.vpc_cni_role_arn
}

# 3. VPC CNI Addon (with the taint toleration)
resource "aws_eks_addon" "vpc_cni" {
  cluster_name                = aws_eks_cluster.qdrant_cluster.name
  addon_name                  = "vpc-cni"
  addon_version               = data.aws_eks_addon_version.latest_vpc_cni.version
  resolve_conflicts_on_update = "OVERWRITE"
  resolve_conflicts_on_create = "OVERWRITE"

  configuration_values = jsonencode({
    tolerations = [
      {
        key      = "workload"
        operator = "Equal"
        value    = "qdrant"
        effect   = "NoSchedule"
      }
    ]
  })

  depends_on = [
    aws_eks_pod_identity_association.vpc_cni,
    aws_eks_addon.pod_identity_agent
  ]

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

resource "aws_eks_pod_identity_association" "karpenter_controller" {
  cluster_name    = aws_eks_cluster.qdrant_cluster.name
  namespace       = "kube-system"
  service_account = "karpenter"          # matches the Helm chart default SA name
  role_arn        = var.karpenter_controller_role_arn
}
