output "address" {
  value       = aws_elasticache_replication_group.app.primary_endpoint_address
  description = "The cache's private address (REDIS_HOST)."
}

output "cache_clients_security_group_id" {
  value       = aws_security_group.cache_clients.id
  description = "The security group a service attaches to reach the cache."
}
