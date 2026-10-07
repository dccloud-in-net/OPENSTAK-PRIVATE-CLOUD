variable "region_name" {
  description = "Verified region for this project state."
  type        = string
  nullable    = false
  validation {
    condition     = var.region_name != "" && var.region_name == trimspace(var.region_name)
    error_message = "region_name must be a nonblank verified region."
  }
}

variable "project_id" {
  description = "Existing approved project identifier; no project adoption or creation occurs here."
  type        = string
  nullable    = false
  validation {
    condition     = can(regex("^([0-9a-fA-F]{32}|[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})$", var.project_id))
    error_message = "project_id must be the verified existing project identifier."
  }
}

variable "execution_evidence" {
  description = "Operator attestations and change reference; these are gates, not automatic verification."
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
    error_message = "Execution requires a reviewed approval reference, verified HTTPS and project automation scope, and verified remote state for production."
  }
}

variable "ownership" {
  description = "Approved ownership labels recorded as resource tags."
  type = object({
    owner       = string
    environment = string
    department  = string
    application = string
    cost_center = string
  })
  nullable = false
  validation {
    condition     = alltrue([for value in values(var.ownership) : value != "" && value == trimspace(value) && !strcontains(value, "\n")])
    error_message = "All ownership labels must be nonblank, without surrounding whitespace or newlines."
  }
}

variable "security_groups" {
  description = "Private project security groups; Neutron default rules are removed."
  type        = map(object({ name = string, description = string }))
  nullable    = false
  validation {
    condition     = length(var.security_groups) > 0 && alltrue([for group in values(var.security_groups) : length(trimspace(group.name)) > 0 && length(trimspace(group.description)) > 0])
    error_message = "Provide at least one explicitly described security group."
  }
}

variable "security_rules" {
  description = "Approved IPv4 ingress and egress allowlists. Empty rules deny traffic; unrestricted CIDRs and protocols are rejected."
  type = map(object({
    group_key        = string
    description      = string
    direction        = string
    protocol         = string
    port_range_min   = number
    port_range_max   = number
    remote_ip_prefix = string
  }))
  default  = {}
  nullable = false
  validation {
    condition = alltrue([for rule in values(var.security_rules) : (
      contains(keys(var.security_groups), rule.group_key) &&
      length(trimspace(rule.description)) > 0 &&
      contains(["ingress", "egress"], rule.direction) &&
      contains(["tcp", "udp", "icmp"], rule.protocol) &&
      can(cidrnetmask(rule.remote_ip_prefix)) &&
      try(cidrhost(rule.remote_ip_prefix, 0) == split("/", rule.remote_ip_prefix)[0], false) &&
      try(tonumber(split("/", rule.remote_ip_prefix)[1]) >= 8, false) &&
      rule.port_range_min == floor(rule.port_range_min) && rule.port_range_max == floor(rule.port_range_max) &&
      (rule.protocol == "icmp" ?
        rule.port_range_min >= 0 && rule.port_range_min <= 255 && rule.port_range_max >= 0 && rule.port_range_max <= 255 :
      rule.port_range_min >= 1 && rule.port_range_max <= 65535 && rule.port_range_min <= rule.port_range_max)
    )])
    error_message = "Rules require known groups, explicit directions, TCP/UDP ports or ICMP type/code, and canonical IPv4 allowlist CIDRs with prefixes /8 or narrower."
  }
}
