# Baserow's cache and task queue: one Valkey node on ElastiCache in the install's private subnets, with TLS in
# transit, encryption at rest and an AUTH token, reachable only from the "cache clients" security group. The token is
# the one Nuon's setup stack generated; Terraform passes it write-only, and Baserow reads the same secret as
# REDIS_PASSWORD at start.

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

resource "aws_security_group" "cache_clients" {
  name        = "${local.name}-cache-clients"
  description = "Baserow: may connect to the cache"
  vpc_id      = var.vpc_id
}

resource "aws_security_group" "cache" {
  name        = "${local.name}-cache"
  description = "Baserow: the cache, open only to its clients"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Valkey from Baserow"
    from_port       = 6379
    to_port         = 6379
    protocol        = "tcp"
    security_groups = [aws_security_group.cache_clients.id]
  }
}

resource "aws_elasticache_subnet_group" "app" {
  name       = local.name
  subnet_ids = data.aws_subnets.private.ids
}

ephemeral "aws_secretsmanager_secret_version" "auth_token" {
  secret_id = var.auth_token_secret_arn
}

resource "aws_elasticache_replication_group" "app" {
  replication_group_id = local.name
  description          = "Baserow's cache and task queue"
  engine               = "valkey"
  engine_version       = "8.0"
  parameter_group_name = "default.valkey8"
  node_type            = var.node_type
  num_cache_clusters   = 1
  port                 = 6379

  subnet_group_name  = aws_elasticache_subnet_group.app.name
  security_group_ids = [aws_security_group.cache.id]

  transit_encryption_enabled = true
  at_rest_encryption_enabled = true
  auth_token_wo              = ephemeral.aws_secretsmanager_secret_version.auth_token.secret_string
  auth_token_wo_version      = 1

  automatic_failover_enabled = false
  apply_immediately          = true
  snapshot_retention_limit   = 0
}
