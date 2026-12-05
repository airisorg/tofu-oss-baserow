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

variable "domain_name" {
  type        = string
  description = "Baserow's address without the scheme, from the certificate component: the only origin the bucket answers browsers for."
}
