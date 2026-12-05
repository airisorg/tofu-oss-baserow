variable "install_id" {
  type        = string
  description = "Nuon's id for this install. Every name this app makes starts with baserow-<install_id>."

  validation {
    condition     = can(regex("^[a-z0-9]{1,24}$", var.install_id))
    error_message = "install_id must be 1 to 24 lowercase letters and digits, as Nuon makes them (load balancer names hold 32 characters, and baserow- takes 8)."
  }
}

variable "region" {
  type        = string
  description = "The customer's AWS Region, from Nuon's setup stack."
}

variable "vpc_id" {
  type        = string
  description = "The install's VPC, from Nuon's setup stack."
}

variable "image_repository" {
  type        = string
  description = "Baserow's image in the install's own ECR repository, where Nuon copied it (component img_baserow)."
}

variable "image_tag" {
  type        = string
  description = "That image's tag."
}

variable "domain_name" {
  type        = string
  description = "Baserow's address without the scheme, from the certificate component."
}

variable "target_group_arn" {
  type        = string
  description = "The load balancer's target group, from the alb component."
}

variable "alb_security_group_id" {
  type        = string
  description = "The load balancer's security group, from the alb component."
}

variable "db_address" {
  type        = string
  description = "The database's private address, from the database component."
}

variable "db_port" {
  type        = string
  description = "The database's port, from the database component."
}

variable "db_clients_security_group_id" {
  type        = string
  description = "The group that may reach the database, from the database component."
}

variable "cache_address" {
  type        = string
  description = "The cache's private address, from the cache component."
}

variable "cache_clients_security_group_id" {
  type        = string
  description = "The group that may reach the cache, from the cache component."
}

variable "bucket_name" {
  type        = string
  description = "The files bucket, from the storage component."
}

variable "bucket_arn" {
  type        = string
  description = "The files bucket's ARN, from the storage component."
}

variable "db_password_arn" {
  type        = string
  description = "The generated database password's secret (secrets.toml db_password)."
}

variable "redis_auth_token_arn" {
  type        = string
  description = "The generated cache AUTH token's secret (secrets.toml redis_auth_token)."
}

variable "secret_key_arn" {
  type        = string
  description = "The generated Django SECRET_KEY's secret (secrets.toml secret_key)."
}

variable "jwt_signing_key_arn" {
  type        = string
  description = "The generated BASEROW_JWT_SIGNING_KEY's secret (secrets.toml jwt_signing_key)."
}

variable "admin_password_arn" {
  type        = string
  description = "The generated admin password's secret (secrets.toml admin_password)."
}

variable "admin_email" {
  type        = string
  description = "The customer's admin email: Baserow's first account, the instance admin, signs in with it."

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.admin_email))
    error_message = "admin_email must be an email address."
  }
}

variable "cpu" {
  type        = string
  default     = "2048"
  description = "The task's CPU units: 2048 is two vCPUs, as Baserow's AWS guide starts with."
}

variable "memory" {
  type        = string
  default     = "4096"
  description = "The task's memory in MiB."
}
