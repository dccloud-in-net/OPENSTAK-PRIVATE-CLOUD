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


variable "dns_zones" {
  description = "Optional newly owned primary Designate zones. Existing zones are not adopted."
  type        = map(object({ name = string, email = string, ttl = number }))
  default     = {}
  nullable    = false
  validation {
    condition = alltrue([for zone in values(var.dns_zones) : (
      var.service_evidence.designate_verified && var.service_evidence.dns_authority_verified &&
      can(regex("^([A-Za-z0-9][A-Za-z0-9-]*\\.)+[A-Za-z]{2,}\\.$", zone.name)) &&
      can(regex("^[^ @]+@[^ @]+\\.[^ @]+$", zone.email)) &&
      zone.ttl >= 60 && zone.ttl <= 86400 && zone.ttl == floor(zone.ttl)
    )])
    error_message = "DNS zones require verified service and authority, fully qualified names ending in a dot, an owner email and integer TTL 60–86400."
  }
}

variable "dns_records" {
  description = "Optional reviewed records in newly managed zones. A, AAAA and CNAME records only; no arbitrary TXT payloads."
  type = map(object({
    zone_key = string
    name     = string
    type     = string
    ttl      = number
    records  = set(string)
  }))
  default  = {}
  nullable = false
  validation {
    condition = alltrue([for record in values(var.dns_records) : (
      contains(keys(var.dns_zones), record.zone_key) &&
      try(record.name == var.dns_zones[record.zone_key].name || endswith(record.name, ".${var.dns_zones[record.zone_key].name}"), false) &&
      contains(["A", "AAAA", "CNAME"], record.type) &&
      record.ttl >= 60 && record.ttl <= 86400 && record.ttl == floor(record.ttl) &&
      length(record.records) > 0 &&
      (record.type == "CNAME" ? length(record.records) == 1 && alltrue([for value in record.records : can(regex("^([A-Za-z0-9][A-Za-z0-9-]*\\.)+[A-Za-z]{2,}\\.$", value))]) :
        record.type == "A" ? alltrue([for value in record.records : can(cidrnetmask("${value}/32"))]) :
      alltrue([for value in record.records : strcontains(value, ":") && can(cidrhost("${value}/128", 0))]))
    )])
    error_message = "DNS records require a known owned zone, names inside it, bounded TTLs and valid A/AAAA addresses or a single fully qualified CNAME."
  }
}


variable "service_evidence" {
  description = "Verified optional DNS service and authority ownership."
  type        = object({ designate_verified = bool, dns_authority_verified = bool })
  nullable    = false
}

variable "quota_contract" {
  description = "Reviewed finite remaining optional-service capacity from the privileged quota owner; no privileged state read."
  type = object({
    review_reference             = string
    project_id                   = string
    region                       = string
    zones                        = number
    zone_recordsets              = number
    zone_records                 = number
    recordset_records            = number
    reserved_recordsets_per_zone = number
    reserved_records_per_zone    = number
  })
  default = null
  validation {
    condition = var.quota_contract == null ? length(var.dns_zones) == 0 : (
      length(trimspace(var.quota_contract.review_reference)) > 0 &&
      var.quota_contract.project_id == var.project_id && var.quota_contract.region == var.region_name &&
      alltrue([for value in [var.quota_contract.zones, var.quota_contract.zone_recordsets, var.quota_contract.zone_records, var.quota_contract.recordset_records, var.quota_contract.reserved_recordsets_per_zone, var.quota_contract.reserved_records_per_zone] : value >= 0 && value == floor(value)]) &&
      var.quota_contract.reserved_recordsets_per_zone >= 2 && var.quota_contract.reserved_records_per_zone >= 0 &&
      length(var.dns_zones) <= var.quota_contract.zones &&
      alltrue([for record in values(var.dns_records) : length(record.records) <= var.quota_contract.recordset_records]) &&
      alltrue([for zone_key in keys(var.dns_zones) :
        length([for record in values(var.dns_records) : record if record.zone_key == zone_key]) + var.quota_contract.reserved_recordsets_per_zone <= var.quota_contract.zone_recordsets &&
        sum(concat([0], [for record in values(var.dns_records) : length(record.records) if record.zone_key == zone_key])) + var.quota_contract.reserved_records_per_zone <= var.quota_contract.zone_records
      ])
    )
    error_message = "Optional service requests require matching project/region review evidence and finite sufficient capacity, including DNS system record reserves."
  }
}
