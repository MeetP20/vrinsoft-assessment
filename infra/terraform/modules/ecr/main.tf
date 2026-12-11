resource "aws_ecr_repository" "this" {
  name = var.name
  image_tag_mutability = var.image_tag_mutability
  image_scanning_configuration {
    scan_on_push = true
  }
  encryption_configuration {
    encryption_type = "AES256"
  }
  tags = merge(var.tags, { Name = var.name })
}
resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description = "Expire untagged images older than 14 days"
      selection = {
        tagStatus = "untagged"
        countType = "sinceImagePushed"
        countUnit = "days"
        countNumber = 14
      }
      action = { type = "expire" }
    }, {
      rulePriority = 2
      description = "Keep the most recent 30 tagged images"
      selection = {
        tagStatus = "tagged"
        tagPrefixList = ["v", "sha-"]
        countType = "imageCountMoreThan"
        countNumber = 30
      }
      action = { type = "expire" }
    }]
  })
}
