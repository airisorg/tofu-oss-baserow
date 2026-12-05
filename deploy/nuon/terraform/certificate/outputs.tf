output "arn" {
  value       = aws_acm_certificate_validation.app.certificate_arn
  description = "The issued certificate, for the load balancer's HTTPS listener."
}

output "domain_name" {
  value       = local.domain_name
  description = "Baserow's address without the scheme, such as baserow.inl123.nuon.run."
}
