# Checkov CKV_TF_1 is not applicable to Terraform Registry modules:
# the registry source is pinned to the immutable module release version below.
#checkov:skip=CKV_TF_1:Terraform Registry module is pinned to exact version 21.30.2.
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.30.2"

  name               = var.name
  kubernetes_version = var.kubernetes_version
  vpc_id             = var.vpc_id
  subnet_ids         = var.private_subnet_ids

  endpoint_private_access = true
  endpoint_public_access  = false

  enable_irsa                               = true
  enable_cluster_creator_admin_permissions = true

  addons = {
    coredns    = {}
    kube-proxy = {}
    vpc-cni = {
      before_compute = true
    }
  }

  eks_managed_node_groups = {
    default = {
      name           = "${var.name}-workers"
      subnet_ids     = var.private_subnet_ids
      instance_types = var.node_instance_types
      min_size       = var.node_min_size
      max_size       = var.node_max_size
      desired_size   = var.node_desired_size
      capacity_type  = "ON_DEMAND"
    }
  }

  tags = var.tags
}
