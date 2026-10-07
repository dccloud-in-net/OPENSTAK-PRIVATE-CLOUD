variable "cloud_name" {
  description = "Explicit approved clouds.yaml profile for privileged identity and quota administration."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.cloud_name)) > 0 && var.cloud_name == trimspace(var.cloud_name)
    error_message = "cloud_name must be a nonblank approved profile without surrounding whitespace."
  }
}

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

variable "approved_domains" {
  description = "Approved existing domain IDs keyed by stable request aliases. Existing domains are references, never adopted."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key, id in var.approved_domains : can(regex("^[a-z][a-z0-9_]*$", key)) && length(trimspace(id)) > 0 && id == trimspace(id)])
    error_message = "Domain aliases must use snake_case and IDs must be explicit nonblank values."
  }

  validation {
    condition     = length(distinct(values(var.approved_domains))) == length(var.approved_domains)
    error_message = "Each existing domain ID must have exactly one approved alias."
  }
}

variable "domains" {
  description = "Separately approved new identity domains. An empty map creates none."
  type = map(object({
    name               = string
    description        = string
    approval_reference = string
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, domain in var.domains :
      can(regex("^[a-z][a-z0-9_]*$", key)) &&
      alltrue([for value in [domain.name, domain.description, domain.approval_reference] : length(trimspace(value)) > 0 && value == trimspace(value)]) &&
      !contains(keys(var.approved_domains), key)
    ])
    error_message = "New domains require a unique snake_case alias, approved name, description and concrete approval reference."
  }

  validation {
    condition     = length(distinct([for domain in var.domains : domain.name])) == length(var.domains)
    error_message = "New domain names must be unique within this request."
  }
}

variable "approved_profiles" {
  description = "Approved profile references. Their operational enforcement belongs to the respective foundation, workload and service owners."
  type = object({
    environments = set(string)
    networks     = set(string)
    security     = set(string)
    logging      = set(string)
    monitoring   = set(string)
    backup       = set(string)
  })
  default = {
    environments = [], networks = [], security = [], logging = [], monitoring = [], backup = []
  }
  nullable = false

  validation {
    condition     = alltrue(flatten([for profiles in var.approved_profiles : [for value in profiles : length(trimspace(value)) > 0 && length(value) <= 200 && value == trimspace(value) && !can(regex("[,/]", value))]]))
    error_message = "Approved profile references must be nonblank, at most 200 characters, and contain no commas or slashes."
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
  description = "Approved new projects and their ownership/profile references. This root does not adopt existing projects."
  type = map(object({
    name               = string
    description        = string
    domain_key         = string
    quota_profile      = string
    approval_reference = string
    ownership = object({
      owner       = string
      environment = string
      department  = string
      application = string
      cost_center = string
    })
    profiles = object({
      network    = string
      security   = string
      logging    = string
      monitoring = string
      backup     = string
    })
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, project in var.projects :
      can(regex("^[a-z][a-z0-9_]*$", key)) &&
      alltrue([for value in [project.name, project.description, project.approval_reference] : length(trimspace(value)) > 0 && value == trimspace(value)]) &&
      alltrue([for value in concat(values(project.ownership), values(project.profiles), [project.name, project.quota_profile]) : length(trimspace(value)) > 0 && value == trimspace(value) && length(value) <= 200 && !can(regex("[,/\\r\\n]", value))]) &&
      contains(concat(keys(var.approved_domains), keys(var.domains)), project.domain_key) &&
      contains(keys(var.quota_profiles), project.quota_profile) &&
      contains(var.approved_profiles.environments, project.ownership.environment) &&
      contains(var.approved_profiles.networks, project.profiles.network) &&
      contains(var.approved_profiles.security, project.profiles.security) &&
      contains(var.approved_profiles.logging, project.profiles.logging) &&
      contains(var.approved_profiles.monitoring, project.profiles.monitoring) &&
      contains(var.approved_profiles.backup, project.profiles.backup)
    ])
    error_message = "Projects require complete ownership, approved domain/quota/environment/operational profiles, valid tag values and a concrete approval reference."
  }

  validation {
    condition     = length(distinct([for project in var.projects : jsonencode([project.domain_key, project.name])])) == length(var.projects)
    error_message = "Project names must be unique within each domain."
  }
}

variable "approved_users" {
  description = "Verified existing user IDs and domains. Passwords and user creation remain with the approved identity system."
  type = map(object({
    id                 = string
    domain_key         = string
    approval_reference = string
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, user in var.approved_users :
      can(regex("^[a-z][a-z0-9_]*$", key)) &&
      length(trimspace(user.id)) > 0 && user.id == trimspace(user.id) &&
      length(trimspace(user.approval_reference)) > 0 &&
      contains(concat(keys(var.approved_domains), keys(var.domains)), user.domain_key)
    ])
    error_message = "Existing users require a snake_case alias, verified nonblank ID, approved domain and membership approval reference."
  }

  validation {
    condition     = length(distinct([for user in var.approved_users : user.id])) == length(var.approved_users)
    error_message = "Each existing user ID must have exactly one approved alias."
  }
}

variable "groups" {
  description = "Approved new human-access groups and explicitly approved existing users."
  type = map(object({
    name               = string
    description        = string
    domain_key         = string
    member_user_keys   = set(string)
    approval_reference = string
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, group in var.groups :
      can(regex("^[a-z][a-z0-9_]*$", key)) &&
      alltrue([for value in [group.name, group.description, group.approval_reference] : length(trimspace(value)) > 0 && value == trimspace(value)]) &&
      contains(concat(keys(var.approved_domains), keys(var.domains)), group.domain_key) &&
      alltrue([for user_key in group.member_user_keys : try(var.approved_users[user_key].domain_key == group.domain_key, false)])
    ])
    error_message = "Groups require approved names, domains and approval references; members must reference approved users from the same domain."
  }

  validation {
    condition     = length(distinct([for group in var.groups : jsonencode([group.domain_key, group.name])])) == length(var.groups)
    error_message = "Group names must be unique within each domain."
  }
}

variable "approved_roles" {
  description = "Existing project-only nonprivileged roles, verified against service policy and role implications by the identity owner."
  type = map(object({
    id                      = string
    name                    = string
    project_only            = bool
    grants_admin_privileges = bool
    service_policy_review   = string
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, role in var.approved_roles :
      can(regex("^[a-z][a-z0-9_]*$", key)) &&
      alltrue([for value in [role.id, role.name, role.service_policy_review] : length(trimspace(value)) > 0 && value == trimspace(value)]) &&
      role.project_only && !role.grants_admin_privileges &&
      !contains(["admin", "administrator", "manager", "system_admin", "domain_admin", "project_admin"], lower(role.name))
    ])
    error_message = "Role catalog entries require verified existing IDs, project-only non-admin policy evidence; administrative or manager roles are rejected."
  }

  validation {
    condition     = length(distinct([for role in var.approved_roles : role.id])) == length(var.approved_roles)
    error_message = "Each existing role ID must have exactly one approved alias."
  }
}

variable "group_grants" {
  description = "Approved project-scoped grants to managed groups. System, domain, inherited and direct-user grants are not exposed."
  type = map(object({
    project_key        = string
    group_key          = string
    role_key           = string
    approval_reference = string
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, grant in var.group_grants :
      can(regex("^[a-z][a-z0-9_]*$", key)) && length(trimspace(grant.approval_reference)) > 0 &&
      contains(keys(var.projects), grant.project_key) &&
      contains(keys(var.groups), grant.group_key) &&
      contains(keys(var.approved_roles), grant.role_key) &&
      try(var.projects[grant.project_key].domain_key == var.groups[grant.group_key].domain_key, false)
    ])
    error_message = "Grants require managed projects/groups in the same domain, an approved non-admin role and a concrete approval reference."
  }

  validation {
    condition     = length(distinct([for grant in var.group_grants : jsonencode([grant.project_key, grant.group_key, grant.role_key])])) == length(var.group_grants)
    error_message = "A project/group/role grant must have exactly one managing request alias."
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
