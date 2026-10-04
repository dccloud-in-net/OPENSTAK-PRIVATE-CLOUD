variable "cloud_name" {
  description = "Explicit approved clouds.yaml profile. Credentials remain outside Terraform configuration."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.cloud_name)) > 0 && var.cloud_name == trimspace(var.cloud_name)
    error_message = "cloud_name must be a nonblank profile name without surrounding whitespace."
  }
}

variable "region_name" {
  description = "Explicit API-verified region for the approved cloud profile."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.region_name)) > 0 && var.region_name == trimspace(var.region_name)
    error_message = "region_name must be a nonblank verified region without surrounding whitespace."
  }
}
