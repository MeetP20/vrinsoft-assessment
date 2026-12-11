variable "name" {
  description = "Name prefix for the EKS cluster and managed node group."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID where EKS is deployed."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version for the EKS control plane."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnets used by the EKS control plane and managed nodes."
  type        = list(string)
}

variable "node_instance_types" {
  type = list(string)
}

variable "node_desired_size" {
  type = number
}

variable "node_min_size" {
  type = number
}

variable "node_max_size" {
  type = number
}

variable "tags" {
  type    = map(string)
  default = {}
}
