terraform {
  backend "s3" {}
}

provider "aws" {
  region = var.region
}

# ── Lookup existing launch template by name ───────────────────────────────────
data "aws_launch_template" "qdrant_eks_lt" {
  name = var.launch_template_name
}

# ── EKS Managed Node Group ────────────────────────────────────────────────────
resource "aws_eks_node_group" "qdrant_ng" {
  cluster_name    = var.cluster_name
  node_group_name = var.node_group_name
  node_role_arn   = var.node_role_arn
  subnet_ids      = var.private_subnet_ids
  instance_types  = var.instance_types

  launch_template {
    name    = data.aws_launch_template.qdrant_eks_lt.name
    version = var.launch_template_version
  }

  scaling_config {
    desired_size = var.node_desired_size
    min_size     = var.node_min_size
    max_size     = var.node_max_size
  }

  update_config {
    max_unavailable = 1   # rolling update — keep at least (desired - 1) healthy
  }

  # Taint nodes so only Qdrant workloads are scheduled here
  taint {
    key    = "workload"
    value  = "qdrant"
    effect = "NO_SCHEDULE"
  }

  labels = {
    workload    = "qdrant"
    environment = var.environment
  }

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
    # Required so the ALB controller can discover these nodes
    "kubernetes.io/cluster/${var.cluster_name}" = "owned"
  }

  lifecycle {
    ignore_changes = [scaling_config[0].desired_size]  # allow cluster-autoscaler to manage
  }

  timeouts {
    create = "45m"
    update = "45m"
    delete = "30m"
  }
}

# ── CoreDNS add-on ───────────────────────────────────────────────────────────
resource "aws_eks_addon" "coredns" {
  cluster_name                = var.cluster_name
  addon_name                  = "coredns"
  addon_version               = var.coredns_version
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

  depends_on = [aws_eks_node_group.qdrant_ng]

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# ── EBS CSI Pod Identity association ─────────────────────────────────────────
resource "aws_eks_pod_identity_association" "ebs_csi" {
  cluster_name    = var.cluster_name
  namespace       = "kube-system"
  service_account = "ebs-csi-controller-sa"
  role_arn        = var.ebs_csi_role_arn
}

# ── EBS CSI add-on ───────────────────────────────────────────────────────────
resource "aws_eks_addon" "ebs_csi_driver" {
  cluster_name                = var.cluster_name
  addon_name                  = "aws-ebs-csi-driver"
  addon_version               = var.ebs_csi_version
  resolve_conflicts_on_update = "OVERWRITE"
  resolve_conflicts_on_create = "OVERWRITE"

  # Apply toleration ONLY to the controller deployment
  configuration_values = jsonencode({
    controller = {
      tolerations = [
        {
          key      = "workload"
          operator = "Equal"
          value    = "qdrant"
          effect   = "NoSchedule"
        }
      ]
    }
  })

  depends_on = [
    aws_eks_node_group.qdrant_ng,
    aws_eks_pod_identity_association.ebs_csi,
  ]

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# ── CloudWatch Observability Pod Identity association ────────────────────────
resource "aws_eks_pod_identity_association" "cloudwatch_observability" {
  cluster_name    = var.cluster_name
  namespace       = "amazon-cloudwatch"
  service_account = "cloudwatch-agent"
  role_arn        = var.cloudwatch_role_arn
}

# ── CloudWatch Observability add-on ──────────────────────────────────────────
resource "aws_eks_addon" "cloudwatch_observability" {
  cluster_name                = var.cluster_name
  addon_name                  = "amazon-cloudwatch-observability"
  resolve_conflicts_on_update = "OVERWRITE"
  resolve_conflicts_on_create = "OVERWRITE"

  # Wildcard tolerations applied to the root (for daemonsets) AND the manager (for deployments)
  configuration_values = jsonencode({
    tolerations = [{ operator = "Exists" }]
    manager = {
      tolerations = [{ operator = "Exists" }]
    }
  })

  depends_on = [
    aws_eks_node_group.qdrant_ng,
    aws_eks_pod_identity_association.cloudwatch_observability,
  ]

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

resource "aws_ec2_tag" "karpenter_subnet_tag" {
  for_each    = toset(var.private_subnet_ids)
  resource_id = each.value
  key         = "karpenter.sh/discovery"
  value       = var.cluster_name
}

# Tag the node security group so Karpenter assigns it to launched instances.
# sg-08860ee51d8fbc936 is the node SG referenced in your existing manifests.
resource "aws_ec2_tag" "karpenter_sg_tag" {
  resource_id = var.node_security_group_id
  key         = "karpenter.sh/discovery"
  value       = var.cluster_name
}
