variable "region_name" {
  description = "Verified region for service quotas; Keystone objects are owned once across regions."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.region_name)) > 0 && var.region_name == trimspace(var.region_name)
    error_message = "region_name must be a nonblank verified region without surrounding whitespace."
  }
}

variable "execution_evidence" {
  description = "Operator attestations for the concrete request. These values do not independently verify approval, policy or backend security."
  type = object({
    approval_reference        = string
    https_endpoints_verified  = bool
    automation_scope_verified = bool
    production                = bool
    remote_state_verified     = bool
  })
  nullable = false

  validation {
    condition = (
      length(trimspace(var.execution_evidence.approval_reference)) > 0 &&
      var.execution_evidence.https_endpoints_verified &&
      var.execution_evidence.automation_scope_verified &&
      (!var.execution_evidence.production || var.execution_evidence.remote_state_verified)
    )
    error_message = "A concrete approval reference, verified HTTPS and automation scope are required; production also requires verified remote state."
  }
}

variable "quota_profiles" {
  description = "Approved finite quotas. RAM is MiB; storage is GiB. Optional legacy Nova fields must be verified supported before selection."
  type = map(object({
    approval_reference = string
    compute = object({
      instances            = number
      cores                = number
      ram                  = number
      metadata_items       = number
      key_pairs            = number
      server_groups        = number
      server_group_members = number
      legacy               = optional(map(number), {})
    })
    network = object({
      floatingip          = number
      network             = number
      port                = number
      rbac_policy         = number
      router              = number
      security_group      = number
      security_group_rule = number
      subnet              = number
      subnetpool          = number
    })
    storage = object({
      volumes              = number
      snapshots            = number
      gigabytes            = number
      backups              = number
      backup_gigabytes     = number
      per_volume_gigabytes = number
      groups               = number
    })
    load_balancing = optional(object({
      health_monitor = number
      l7_policy      = number
      l7_rule        = number
      listener       = number
      loadbalancer   = number
      member         = number
      pool           = number
    }))
    dns = optional(object({
      api_export_size   = number
      recordset_records = number
      zone_records      = number
      zone_recordsets   = number
      zones             = number
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, profile in var.quota_profiles :
      can(regex("^[a-z][a-z0-9_]*$", key)) && length(trimspace(profile.approval_reference)) > 0 &&
      alltrue([for value in concat(
        [profile.compute.instances, profile.compute.cores, profile.compute.ram, profile.compute.metadata_items, profile.compute.key_pairs, profile.compute.server_groups, profile.compute.server_group_members],
        values(profile.compute.legacy), values(profile.network), values(profile.storage),
        profile.load_balancing == null ? [] : values(profile.load_balancing),
        profile.dns == null ? [] : values(profile.dns)
      ) : value == null ? false : (value >= 0 && value == floor(value))]) &&
      alltrue([for field in keys(profile.compute.legacy) : contains(["fixed_ips", "floating_ips", "injected_file_content_bytes", "injected_file_path_bytes", "injected_files", "security_group_rules", "security_groups"], field)]) &&
      (profile.load_balancing == null || (var.quota_capabilities.octavia_verified && try(length(trimspace(var.quota_capabilities.verification_reference)) > 0, false))) &&
      (profile.dns == null || (var.quota_capabilities.designate_verified && try(length(trimspace(var.quota_capabilities.verification_reference)) > 0, false)))
    ])
    error_message = "Quota profiles require approval and nonnegative integer limits. Unlimited (-1), null or fractional limits and unsupported legacy keys are rejected. Optional quotas require independently verified services/quota APIs and a review reference."
  }
}

variable "projects" {
  description = "Explicit approved project IDs and quota profile references, keyed by stable project aliases."
  type = map(object({
    project_id    = string
    quota_profile = string
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, project in var.projects :
      can(regex("^[a-z][a-z0-9_]*$", key)) &&
      length(trimspace(project.project_id)) > 0 && project.project_id == trimspace(project.project_id) &&
      contains(keys(var.quota_profiles), project.quota_profile)
    ])
    error_message = "Quota requests require explicit project IDs, stable aliases and approved finite quota profiles."
  }

  validation {
    condition     = length(distinct([for project in var.projects : project.project_id])) == length(var.projects)
    error_message = "Each project quota set must have exactly one managing alias per regional state."
  }
}

variable "quota_capabilities" {
  description = "Operator evidence of optional quota service/API/policy support. Absent services are not required."
  type = object({
    octavia_verified       = optional(bool, false)
    designate_verified     = optional(bool, false)
    verification_reference = optional(string)
  })
  default  = {}
  nullable = false
}
