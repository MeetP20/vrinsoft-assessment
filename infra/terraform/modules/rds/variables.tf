variable "name" {
  type = string
}
variable "environment" {
  type = string
}
variable "vpc_id" {
  type = string
}
variable "private_subnet_ids" {
  type = list(string)
}
variable "allowed_security_group_id" {
  type = string
}
variable "instance_class" {
  type = string
}
variable "allocated_storage" {
  type = number
}
variable "backup_retention_period" {
  type = number
}
variable "deletion_protection" {
  type = bool
}
variable "db_username" {
  type    = string
  default = "shoplite_app"
}
variable "db_name" {
  type    = string
  default = "shoplite"
}
variable "engine_version" {
  type    = string
  default = "16.4"
}
variable "tags" {
  type    = map(string)
  default = {}
}
