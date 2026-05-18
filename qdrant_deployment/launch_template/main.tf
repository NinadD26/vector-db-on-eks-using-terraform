# terraform {
#   backend "s3" {}
# }

# provider "aws" {
#   region = var.region
# }

# # ── Bootstrap userdata (AL2023 nodeadm format - INLINE) ───────────────────────
# locals {
#   user_data = base64encode(<<-EOT
#     #!/bin/bash
#     set -o xtrace

#     cat <<EOF > /etc/nodeadm/config.yaml
#     apiVersion: node.eks.aws/v1alpha1
#     kind: NodeConfig
#     spec:
#       cluster:
#         name: ${var.cluster_name}
#         apiServerEndpoint: ${var.api_server_endpoint}
#         certificateAuthority: ${var.certificate_authority}
#         cidr: 10.100.0.0/16
#       kubelet:
#         config:
#           clusterDNS:
#             - 10.100.0.10
#         flags:
#           - --node-labels=environment=${var.environment},nodegroup=${var.node_group_name}
#     EOF

#     nodeadm init
#   EOT
#   )
# }

# # ── Launch Template ───────────────────────────────────────────────────────────
# resource "aws_launch_template" "qdrant_eks_lt" {
#   name        = var.launch_template_name
#   description = "Launch template for Qdrant EKS nodes — env: ${var.environment}"
#   image_id    = var.ami_id

#   vpc_security_group_ids = [var.node_security_group_id]

#   user_data = local.user_data

#   block_device_mappings {
#     device_name = "/dev/xvda"
#     ebs {
#       volume_size           = var.node_volume_size_gb
#       volume_type           = "gp3"
#       encrypted             = true
#       delete_on_termination = true
#     }
#   }

#   metadata_options {
#     http_endpoint               = "enabled"
#     http_tokens                 = "required"
#     http_put_response_hop_limit = 2
#   }

#   monitoring {
#     enabled = true
#   }

#   tag_specifications {
#     resource_type = "instance"
#     tags = {
#       Name        = "qdrant-${var.environment}-node"
#       Environment = var.environment
#       ManagedBy   = "terraform"
#       Project     = "qdrant"
#     }
#   }

#   tag_specifications {
#     resource_type = "volume"
#     tags = {
#       Name        = "qdrant-${var.environment}-node-vol"
#       Environment = var.environment
#       ManagedBy   = "terraform"
#     }
#   }

#   tags = {
#     Environment = var.environment
#     ManagedBy   = "terraform"
#     Project     = "qdrant"
#   }

#   lifecycle {
#     create_before_destroy = true
#   }
# }

#####
terraform {
  backend "s3" {}
}

provider "aws" {
  region = var.region
}

# ── Bootstrap userdata (AL2023 nodeadm format - INLINE) ───────────────────────
locals {
  # For AL2, we use a shell script instead of the NodeConfig YAML
  user_data = base64encode(<<-EOT
    MIME-Version: 1.0
    Content-Type: multipart/mixed; boundary="BOUNDARY"

    --BOUNDARY
    Content-Type: text/x-shellscript; charset="us-ascii"

    #!/bin/bash
    set -ex
    # Standard EKS bootstrap script for Amazon Linux 2
    /etc/eks/bootstrap.sh ${var.cluster_name} \
      --b64-cluster-ca ${var.certificate_authority} \
      --apiserver-endpoint ${var.api_server_endpoint} \
      --kubelet-extra-args '--node-labels=environment=${var.environment},eks.amazonaws.com/capacityType=ON_DEMAND,eks.amazonaws.com/nodegroup=${var.node_group_name},workload=qdrant --register-with-taints=workload=qdrant:NoSchedule'

    --BOUNDARY--
  EOT
  )
}

# ── Launch Template ───────────────────────────────────────────────────────────
resource "aws_launch_template" "qdrant_eks_lt" {
  name        = var.launch_template_name
  description = "Launch template for Qdrant EKS nodes — env: ${var.environment}"
  image_id    = var.ami_id

  # vpc_security_group_ids = [var.node_security_group_id]

  user_data = local.user_data

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = var.node_volume_size_gb
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  monitoring {
    enabled = true
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name        = "qdrant-${var.environment}-node"
      Environment = var.environment
      ManagedBy   = "terraform"
      Project     = "qdrant"
    }
  }

  tag_specifications {
    resource_type = "volume"
    tags = {
      Name        = "qdrant-${var.environment}-node-vol"
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "qdrant"
  }

  lifecycle {
    create_before_destroy = true
  }
}