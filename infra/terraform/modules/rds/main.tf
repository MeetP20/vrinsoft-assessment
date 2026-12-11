resource "random_password" "database" {
  length = 32
  special = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}
resource "aws_security_group" "database" {
  name = "${var.name}-postgres-sg"
  description = "PostgreSQL access only from EKS cluster security group"
  vpc_id = var.vpc_id
  ingress {
    description = "PostgreSQL from EKS cluster"
    from_port = 5432
    to_port = 5432
    protocol = "tcp"
    security_groups = [var.allowed_security_group_id]
  }
  egress {
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = merge(var.tags, { Name = "${var.name}-postgres-sg" })
}
resource "aws_db_subnet_group" "this" {
  name = "${var.name}-db-subnets"
  subnet_ids = var.private_subnet_ids
  tags = merge(var.tags, { Name = "${var.name}-db-subnets" })
}
resource "aws_secretsmanager_secret" "database" {
  name = "${var.name}/database"
  description = "Generated PostgreSQL credentials for ${var.name}"
  recovery_window_in_days = var.environment == "prod" ? 30 : 0
  tags = var.tags
}
resource "aws_secretsmanager_secret_version" "database" {
  secret_id = aws_secretsmanager_secret.database.id
  secret_string = jsonencode({
    username = var.db_username
    password = random_password.database.result
    engine = "postgres"
    host = aws_db_instance.this.address
    port = 5432
    dbname = var.db_name
  })
}
resource "aws_db_instance" "this" {
  identifier = "${var.name}-postgres"
  engine = "postgres"
  engine_version = var.engine_version
  instance_class = var.instance_class
  allocated_storage = var.allocated_storage
  storage_type = "gp3"
  storage_encrypted = true
  db_name = var.db_name
  username = var.db_username
  password = random_password.database.result
  port = 5432
  db_subnet_group_name = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.database.id]
  publicly_accessible = false
  multi_az = var.environment == "prod"
  backup_retention_period = var.backup_retention_period
  deletion_protection = var.deletion_protection
  auto_minor_version_upgrade = true
  copy_tags_to_snapshot = true
  skip_final_snapshot = var.environment != "prod"
  final_snapshot_identifier = var.environment == "prod" ? "${var.name}-final-snapshot" : null
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]
  depends_on = [aws_secretsmanager_secret_version.database]
  tags = merge(var.tags, { Name = "${var.name}-postgres" })
}
