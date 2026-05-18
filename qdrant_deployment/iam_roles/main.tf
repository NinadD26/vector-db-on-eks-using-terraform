terraform {
  backend "s3" {}
}

provider "aws" {
  region = var.region
}


# ══════════════════════════════════════════════════════════════════════════════
# 1. CLUSTER ROLE
# Used by: EKS control plane
# Trust:   eks.amazonaws.com service principal
# ══════════════════════════════════════════════════════════════════════════════

resource "aws_iam_role" "eks_cluster_role" {
  name        = "qdrant-${var.environment}-eks-cluster-role"
  description = "EKS control plane role for cluster qdrant-${var.environment}-EKS"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
    Role        = "eks-cluster"
  }
}

# AWS managed policy — gives EKS control plane all permissions it needs
resource "aws_iam_role_policy_attachment" "cluster_AmazonEKSClusterPolicy" {
  role       = aws_iam_role.eks_cluster_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

# Required for EKS to manage ENIs for Pod networking
resource "aws_iam_role_policy_attachment" "cluster_AmazonEKSVPCResourceController" {
  role       = aws_iam_role.eks_cluster_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSVPCResourceController"
}


# ══════════════════════════════════════════════════════════════════════════════
# 2. NODE ROLE
# Used by: EC2 worker nodes (kubelet, containerd, kube-proxy running on nodes)
# Trust:   ec2.amazonaws.com service principal
# ══════════════════════════════════════════════════════════════════════════════

resource "aws_iam_role" "eks_node_role" {
  name        = "qdrant-${var.environment}-eks-node-role"
  description = "EC2 node role for Qdrant EKS worker nodes"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
    Role        = "eks-node"
  }
}

# Core node policies
resource "aws_iam_role_policy_attachment" "node_AmazonEKSWorkerNodePolicy" {
  role       = aws_iam_role.eks_node_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
}

resource "aws_iam_role_policy_attachment" "node_AmazonEC2ContainerRegistryReadOnly" {
  role       = aws_iam_role.eks_node_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

# Needed by vpc-cni running on the node (before Pod Identity kicks in)
resource "aws_iam_role_policy_attachment" "node_AmazonEKS_CNI_Policy" {
  role       = aws_iam_role.eks_node_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}

# SSM access — lets you shell into nodes via Session Manager (no bastion needed)
resource "aws_iam_role_policy_attachment" "node_AmazonSSMManagedInstanceCore" {
  role       = aws_iam_role.eks_node_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Instance profile — this is what gets attached to EC2 via launch template
resource "aws_iam_instance_profile" "eks_node_profile" {
  name = "qdrant-${var.environment}-eks-node-profile"
  role = aws_iam_role.eks_node_role.name

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
  }
}


# ══════════════════════════════════════════════════════════════════════════════
# 3. VPC CNI ROLE
# Used by: aws-node DaemonSet (vpc-cni add-on) via EKS Pod Identity
# Trust:   pods.eks.amazonaws.com (Pod Identity — not IRSA)
# ══════════════════════════════════════════════════════════════════════════════

resource "aws_iam_role" "vpc_cni_role" {
  name        = "qdrant-${var.environment}-vpc-cni-role"
  description = "Pod Identity role for vpc-cni (aws-node) DaemonSet"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "pods.eks.amazonaws.com"
      }
      Action = [
        "sts:AssumeRole",
        "sts:TagSession"
      ]
    }]
  })

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
    Role        = "vpc-cni"
  }
}

resource "aws_iam_role_policy_attachment" "vpc_cni_AmazonEKS_CNI_Policy" {
  role       = aws_iam_role.vpc_cni_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}


# ══════════════════════════════════════════════════════════════════════════════
# 4. CLOUDWATCH OBSERVABILITY ROLE
# Used by: cloudwatch-agent Pod via EKS Pod Identity
# Trust:   pods.eks.amazonaws.com
# ══════════════════════════════════════════════════════════════════════════════

resource "aws_iam_role" "cloudwatch_role" {
  name        = "qdrant-${var.environment}-cloudwatch-role"
  description = "Pod Identity role for CloudWatch Observability add-on"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "pods.eks.amazonaws.com"
      }
      Action = [
        "sts:AssumeRole",
        "sts:TagSession"
      ]
    }]
  })

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
    Role        = "cloudwatch"
  }
}

# CloudWatch agent needs: PutMetricData, logs:*, X-Ray
resource "aws_iam_role_policy_attachment" "cloudwatch_CloudWatchAgentServerPolicy" {
  role       = aws_iam_role.cloudwatch_role.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_role_policy_attachment" "cloudwatch_AWSXRayDaemonWriteAccess" {
  role       = aws_iam_role.cloudwatch_role.name
  policy_arn = "arn:aws:iam::aws:policy/AWSXRayDaemonWriteAccess"
}

# Inline policy for Container Insights — allows describe/list on EKS resources
resource "aws_iam_role_policy" "cloudwatch_container_insights" {
  name = "qdrant-${var.environment}-container-insights"
  role = aws_iam_role.cloudwatch_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogStreams",
        ]
        Resource = "arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/containerinsights/*"
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:DescribeVolumes",
          "ec2:DescribeTags",
          "eks:DescribeCluster",
        ]
        Resource = "*"
      }
    ]
  })
}


# ══════════════════════════════════════════════════════════════════════════════
# 5. EBS CSI ROLE
# Used by: ebs-csi-controller-sa via EKS Pod Identity
# Trust:   pods.eks.amazonaws.com
# This is included here so ALL role ARNs come from one stage output
# ══════════════════════════════════════════════════════════════════════════════

resource "aws_iam_role" "ebs_csi_role" {
  name        = "qdrant-${var.environment}-ebs-csi-role"
  description = "Pod Identity role for EBS CSI driver controller"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "pods.eks.amazonaws.com"
      }
      Action = [
        "sts:AssumeRole",
        "sts:TagSession"
      ]
    }]
  })

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
    Role        = "ebs-csi"
  }
}

resource "aws_iam_role_policy_attachment" "ebs_csi_AmazonEBSCSIDriverPolicy" {
  role       = aws_iam_role.ebs_csi_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

# KMS decrypt permission — needed for encrypted gp3 volumes
resource "aws_iam_role_policy" "ebs_csi_kms" {
  name = "qdrant-${var.environment}-ebs-csi-kms"
  role = aws_iam_role.ebs_csi_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "kms:CreateGrant",
        "kms:ListGrants",
        "kms:RevokeGrant",
        "kms:Encrypt",
        "kms:Decrypt",
        "kms:ReEncrypt*",
        "kms:GenerateDataKey*",
        "kms:DescribeKey",
      ]
      Resource = "*"
      Condition = {
        Bool = {
          "kms:GrantIsForAWSResource" = "true"
        }
      }
    }]
  })
}

#LBC#
# ══════════════════════════════════════════════════════════════════════════════
# 6. AWS LOAD BALANCER CONTROLLER ROLE
# Used by: aws-load-balancer-controller Pod via EKS Pod Identity
# Trust:   pods.eks.amazonaws.com
# ══════════════════════════════════════════════════════════════════════════════

data "aws_iam_policy_document" "alb_controller_policy" {
  # Full policy from https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/main/docs/install/iam_policy.json
  # Abbreviated here — use the official JSON file in production
  statement {
    effect    = "Allow"
    actions   = [
      "elasticloadbalancing:*",
      "ec2:Describe*",
      "ec2:AuthorizeSecurityGroupIngress",
      "ec2:RevokeSecurityGroupIngress",
      "ec2:CreateSecurityGroup",
      "ec2:CreateTags",
      "ec2:DeleteTags",
      "cognito-idp:DescribeUserPoolClient",
      "acm:ListCertificates",
      "acm:DescribeCertificate",
      "iam:ListServerCertificates",
      "iam:GetServerCertificate",
      "waf-regional:GetWebACL",
      "waf-regional:GetWebACLForResource",
      "waf-regional:AssociateWebACL",
      "waf-regional:DisassociateWebACL",
      "wafv2:GetWebACL",
      "wafv2:GetWebACLForResource",
      "wafv2:AssociateWebACL",
      "wafv2:DisassociateWebACL",
      "shield:DescribeProtection",
      "shield:GetSubscriptionState",
      "shield:DeleteProtection",
      "shield:CreateProtection",
      "shield:DescribeSubscription",
      "shield:ListProtections",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "alb_controller" {
  name   = "qdrant-${var.environment}-alb-controller-policy"
  policy = data.aws_iam_policy_document.alb_controller_policy.json
}

resource "aws_iam_role" "alb_controller_role" {
  name        = "qdrant-${var.environment}-alb-controller-role"
  description = "Pod Identity role for AWS Load Balancer Controller"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
    Role        = "alb-controller"
  }
}

resource "aws_iam_role_policy_attachment" "alb_controller" {
  role       = aws_iam_role.alb_controller_role.name
  policy_arn = aws_iam_policy.alb_controller.arn
}

##########karpenter

# IAM Role for Karpenter Nodes
resource "aws_iam_role" "karpenter_node_role" {
  name = "KarpenterNodeRole-qdrant"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

# Attach standard EKS node policies
resource "aws_iam_role_policy_attachment" "karpenter_node_AmazonEKSWorkerNodePolicy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
  role       = aws_iam_role.karpenter_node_role.name
}

resource "aws_iam_role_policy_attachment" "karpenter_node_AmazonEKS_CNI_Policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
  role       = aws_iam_role.karpenter_node_role.name
}

resource "aws_iam_role_policy_attachment" "karpenter_node_AmazonEC2ContainerRegistryReadOnly" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
  role       = aws_iam_role.karpenter_node_role.name
}

# ══════════════════════════════════════════════════════════════════════════════
# 7. KARPENTER CONTROLLER ROLE
# Used by: Karpenter Pod via EKS Pod Identity
# ══════════════════════════════════════════════════════════════════════════════



resource "aws_iam_role" "karpenter_controller_role" {
  name        = "KarpenterControllerRole-qdrant"
  description = "Pod Identity role for Karpenter Controller"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
    Role        = "karpenter-controller"
  }
}

resource "aws_iam_role_policy" "karpenter_controller_policy" {
  name = "karpenter-controller-policy"
  role = aws_iam_role.karpenter_controller_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "eks:DescribeCluster",
          "iam:ListInstanceProfiles",    # Added for Garbage Collection
          "iam:GetInstanceProfile",      # Added for Garbage Collection
          "ssm:GetParameter",
          "ec2:DescribeImages",
          "ec2:RunInstances",
          "ec2:DescribeSubnets",
          "ec2:DescribeSecurityGroups",
          "ec2:DescribeLaunchTemplates",
          "ec2:DescribeInstances",
          "ec2:DescribeInstanceTypes",
          "ec2:DescribeInstanceTypeOfferings",
          "ec2:DescribeAvailabilityZones",
          "ec2:DeleteLaunchTemplate",
          "ec2:CreateTags",
          "ec2:CreateLaunchTemplate",
          "ec2:CreateFleet",
          "ec2:DescribeSpotPriceHistory",
          "pricing:GetProducts"
        ],
        Effect   = "Allow"
        Resource = "*"
      },
      {
        Action = "ec2:TerminateInstances",
        Condition = {
          "StringLike" = { "ec2:ResourceTag/karpenter.sh/nodepool" = "*" }
        },
        Effect   = "Allow"
        Resource = "*"
      },
      {
        Action   = "iam:PassRole",
        Effect   = "Allow",
        Resource = aws_iam_role.karpenter_node_role.arn
      }
    ]
  })
}

# Instance profile — Karpenter sets this on every node it launches via EC2NodeClass.role
resource "aws_iam_instance_profile" "karpenter_node_profile" {
  name = "KarpenterNodeRole-qdrant"   # must match EC2NodeClass.spec.role exactly
  role = aws_iam_role.karpenter_node_role.name

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
  }
}

# SSM — lets you shell into Karpenter-managed nodes without a bastion
resource "aws_iam_role_policy_attachment" "karpenter_node_ssm" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  role       = aws_iam_role.karpenter_node_role.name
}

# KMS — allows Karpenter nodes to use encrypted EBS volumes with account default KMS key
resource "aws_iam_role_policy" "karpenter_node_kms" {
  name = "karpenter-node-kms-policy"
  role = aws_iam_role.karpenter_node_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "kms:Decrypt",
        "kms:DescribeKey",
        "kms:CreateGrant",
        "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext",
        "kms:ReEncrypt*"
      ]
      Resource = "arn:aws:kms:${var.region}:${var.account_id}:key/ae1a3025-520a-47dc-8155-ac636c342dbd"
    }]
  })
}
