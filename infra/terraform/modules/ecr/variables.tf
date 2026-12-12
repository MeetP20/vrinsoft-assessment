variable "name" {
  type = string
}
variable "image_tag_mutability" {
  type    = string
  default = "IMMUTABLE"
}
variable "tags" {
  type    = map(string)
  default = {}
}
