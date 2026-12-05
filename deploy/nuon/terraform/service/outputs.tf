output "cluster_name" {
  value       = aws_ecs_cluster.app.name
  description = "The ECS cluster Baserow runs in."
}

output "service_name" {
  value       = aws_ecs_service.app.name
  description = "Baserow's ECS service."
}

output "log_group" {
  value       = aws_cloudwatch_log_group.app.name
  description = "Where Baserow's logs are."
}
