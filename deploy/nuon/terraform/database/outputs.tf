output "address" {
  value       = aws_db_instance.app.address
  description = "The database server's private address (DATABASE_HOST)."
}

output "port" {
  value       = tostring(aws_db_instance.app.port)
  description = "Its port (DATABASE_PORT)."
}

output "db_clients_security_group_id" {
  value       = aws_security_group.db_clients.id
  description = "The security group a service attaches to reach the database."
}
