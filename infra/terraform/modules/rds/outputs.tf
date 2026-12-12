output "secret_arn" {
  description = "ARN of the Secrets Manager secret; password is never output."
  value       = aws_secretsmanager_secret.database.arn
}
output "db_endpoint" {
  description = "Private RDS endpoint."
  value       = aws_db_instance.this.address
}
output "db_name" {
  value = var.db_name
}
