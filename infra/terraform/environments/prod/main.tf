terraform {
  required_version = ">= 1.10.0"
  required_providers {
    aws    = { source = "hashicorp/aws", version = "= 6.75.0" }
    random = { source = "hashicorp/random", version = "= 3.7.2" }
  }
  # Configure an S3 backend with native state locking before shared use.
  # backend "s3" {
  #   bucket       = "REPLACE_WITH_TERRAFORM_STATE_BUCKET"
  #   key          = "shoplite/prod/terraform.tfstate"
  #   region       = "ap-south-1"
  #   encrypt      = true
  #   use_lockfile = true
  # }
}
provider "aws" {
  region = var.aws_region
  default_tags { tags = { project = var.project, env = "prod", owner = var.owner, managed_by = "terraform" } }
}
locals {
  name = "${var.project}-prod"
  tags = { project = var.project, env = "prod", owner = var.owner }
}
module "network" {
  source               = "../../modules/network"
  name                 = local.name
  environment          = "prod"
  vpc_cidr             = var.vpc_cidr
  availability_zones   = var.availability_zones
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  tags                 = local.tags
}
module "eks" {
  source              = "../../modules/eks"
  name                = local.name
  vpc_id              = module.network.vpc_id
  kubernetes_version  = var.kubernetes_version
  private_subnet_ids  = module.network.private_subnet_ids
  node_instance_types = var.node_instance_types
  node_desired_size   = var.node_desired_size
  node_min_size       = var.node_min_size
  node_max_size       = var.node_max_size
  tags                = local.tags
}
module "database" {
  source                    = "../../modules/rds"
  name                      = local.name
  environment               = "prod"
  private_subnet_ids        = module.network.private_subnet_ids
  vpc_id                    = module.network.vpc_id
  allowed_security_group_id = module.eks.cluster_security_group_id
  instance_class            = var.db_instance_class
  allocated_storage         = var.db_allocated_storage
  backup_retention_period   = 7
  deletion_protection       = true
  tags                      = local.tags
}
module "ecr" {
  source               = "../../modules/ecr"
  name                 = local.name
  image_tag_mutability = "IMMUTABLE"
  tags                 = local.tags
}
module "pod_secret_access" {
  source               = "../../modules/iam-irsa"
  name                 = "${local.name}-orders-api"
  namespace            = "shoplite"
  service_account_name = "orders-api"
  oidc_provider_arn    = module.eks.oidc_provider_arn
  oidc_issuer_url      = module.eks.oidc_issuer_url
  secret_arn           = module.database.secret_arn
  tags                 = local.tags
}

output "vpc_id" {
  value = module.network.vpc_id
}
output "eks_cluster_name" {
  value = module.eks.cluster_name
}
output "ecr_repository_url" {
  value = module.ecr.repository_url
}
output "database_endpoint" {
  value = module.database.db_endpoint
}
output "database_secret_arn" {
  value = module.database.secret_arn
}
output "orders_api_irsa_role_arn" {
  value = module.pod_secret_access.role_arn
}
