data "aws_caller_identity" "current" {}

# KMS key policies must use Resource = "*"; the key ARN is implicit in the policy attachment.
# The account-root principal delegates key administration to IAM within this account.
data "aws_iam_policy_document" "ecr_kms" {
  #checkov:skip=CKV_AWS_111:KMS key policy uses the AWS-required wildcard resource form.
  #checkov:skip=CKV_AWS_356:KMS key policy Resource wildcard is required and scoped by the attached key.
  #checkov:skip=CKV_AWS_109:Account-root key administration is intentionally retained for recoverable key management.
  statement {
    sid    = "EnableAccountAdministration"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
    actions   = ["kms:*"]
    resources = ["*"]
  }
}

resource "aws_kms_key" "ecr" {
  description             = "Encryption key for ${var.name} ECR repository"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy                  = data.aws_iam_policy_document.ecr_kms.json
  tags                    = merge(var.tags, { Name = "${var.name}-ecr-key" })
}

resource "aws_ecr_repository" "this" {
  name                 = var.name
  image_tag_mutability = var.image_tag_mutability

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
    kms_key         = aws_kms_key.ecr.arn
  }

  tags = merge(var.tags, { Name = var.name })
}

resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Expire untagged images older than 14 days"
      selection = {
        tagStatus   = "untagged"
        countType   = "sinceImagePushed"
        countUnit   = "days"
        countNumber = 14
      }
      action = { type = "expire" }
      }, {
      rulePriority = 2
      description  = "Keep the most recent 30 tagged images"
      selection = {
        tagStatus     = "tagged"
        tagPrefixList = ["v", "sha-"]
        countType     = "imageCountMoreThan"
        countNumber   = 30
      }
      action = { type = "expire" }
    }]
  })
}
