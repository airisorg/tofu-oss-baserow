# Baserow's database: one PostgreSQL 16 server on RDS in the install's private subnets, reachable only from what
# carries the "database clients" security group (the Baserow service). Its password is the one Nuon's setup stack
# generated into the customer's Secrets Manager; Terraform reads it as an ephemeral value and hands it to RDS through
# a write-only argument, so it is never in Terraform's state, plan or Nuon's outputs. Baserow reads the same secret
# as DATABASE_PASSWORD at start. Connections must use TLS (rds.force_ssl): Baserow's driver asks for it by default.

locals {
  name = "baserow-${var.install_id}"
}

data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [var.vpc_id]
  }

  tags = {
    "install.nuon.co/id"     = var.install_id
    "network.nuon.co/domain" = "internal"
  }
}

resource "aws_security_group" "db_clients" {
  name        = "${local.name}-db-clients"
  description = "Baserow: may connect to the database"
  vpc_id      = var.vpc_id
}

resource "aws_security_group" "db" {
  name        = "${local.name}-db"
  description = "Baserow: the database, open only to its clients"
  vpc_id      = var.vpc_id

  ingress {
    description     = "PostgreSQL from Baserow"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.db_clients.id]
  }
}

resource "aws_db_subnet_group" "app" {
  name       = local.name
  subnet_ids = data.aws_subnets.private.ids
}

resource "aws_db_parameter_group" "app" {
  name   = local.name
  family = "postgres16"

  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }
}

ephemeral "aws_secretsmanager_secret_version" "db_password" {
  secret_id = var.db_password_secret_arn
}

resource "aws_db_instance" "app" {
  identifier     = local.name
  engine         = "postgres"
  engine_version = "16"
  instance_class = var.db_instance_class

  allocated_storage     = 20
  max_allocated_storage = 100
  storage_type          = "gp3"
  storage_encrypted     = true

  db_name             = "baserow"
  username            = "baserow"
  password_wo         = ephemeral.aws_secretsmanager_secret_version.db_password.secret_string
  password_wo_version = 1

  db_subnet_group_name   = aws_db_subnet_group.app.name
  vpc_security_group_ids = [aws_security_group.db.id]
  parameter_group_name   = aws_db_parameter_group.app.name
  publicly_accessible    = false
  multi_az               = false

  backup_retention_period    = tonumber(var.backup_retention_days)
  auto_minor_version_upgrade = true
  apply_immediately          = true
  copy_tags_to_snapshot      = true

  # Removing the install removes the database with it. A customer who wants a last snapshot takes one first.
  deletion_protection      = false
  skip_final_snapshot      = true
  delete_automated_backups = true
}
