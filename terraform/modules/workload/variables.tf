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


variable "review_time" {
  description = "Approved review timestamp used to evaluate image expiry, in RFC3339 UTC."
  type        = string
  nullable    = false
  validation {
    condition     = can(timecmp(var.review_time, var.review_time))
    error_message = "review_time must be a valid RFC3339 timestamp."
  }
}

variable "approved_profiles" {
  description = "Existing operational policy references and factual readiness attestations."
  type = object({
    security                      = string
    logging                       = string
    monitoring                    = string
    backup                        = string
    recovery                      = string
    retention_days                = number
    rpo_seconds                   = number
    rto_seconds                   = number
    compute_capacity_verified     = bool
    quota_capacity_verified       = bool
    availability_mapping_verified = bool
    network_access_verified       = bool
    recovery_owner_verified       = bool
    octavia_verified              = bool
    barbican_verified             = bool
    load_balancer_tls_verified    = bool
    designate_verified            = bool
    dns_authority_verified        = bool
  })
  nullable = false
  validation {
    condition = (
      alltrue([for value in [var.approved_profiles.security, var.approved_profiles.logging, var.approved_profiles.monitoring, var.approved_profiles.backup, var.approved_profiles.recovery] : length(trimspace(value)) > 0]) &&
      var.approved_profiles.retention_days >= 1 && var.approved_profiles.retention_days == floor(var.approved_profiles.retention_days) &&
      var.approved_profiles.rpo_seconds >= 0 && var.approved_profiles.rpo_seconds == floor(var.approved_profiles.rpo_seconds) &&
      var.approved_profiles.rto_seconds >= 1 && var.approved_profiles.rto_seconds == floor(var.approved_profiles.rto_seconds) &&
      var.approved_profiles.compute_capacity_verified &&
      var.approved_profiles.quota_capacity_verified &&
      var.approved_profiles.availability_mapping_verified &&
      var.approved_profiles.network_access_verified &&
      var.approved_profiles.recovery_owner_verified
    )
    error_message = "Approved operational references, integer recovery/retention targets, verified capacity, quota, AZ mapping, network access and recovery ownership are required."
  }
}

variable "image_catalog" {
  description = "Approved existing images. Public images are excluded; patching, scanning and expiry must be verified before execution."
  type = map(object({
    id          = string
    visibility  = string
    patched     = bool
    scan_passed = bool
    expires_at  = string
  }))
  nullable = false
  validation {
    condition = length(var.image_catalog) > 0 && alltrue([for image in values(var.image_catalog) : (
      can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", image.id)) &&
      contains(["private", "shared"], image.visibility) &&
      image.patched && image.scan_passed &&
      try(timecmp(image.expires_at, var.review_time) > 0, false)
    )])
    error_message = "Catalog images require existing UUIDs, private/shared visibility, approved patch/scan results, and expiry after review_time."
  }
}

variable "flavor_catalog" {
  description = "Approved existing volume-boot flavors and their verified CPU/RAM demand."
  type = map(object({
    id            = string
    vcpus         = number
    ram_mb        = number
    disk_gib      = number
    ephemeral_gib = number
    swap_mb       = number
    approved      = bool
  }))
  nullable = false
  validation {
    condition = length(var.flavor_catalog) > 0 && alltrue([for flavor in values(var.flavor_catalog) : (
      length(trimspace(flavor.id)) > 0 && flavor.id == trimspace(flavor.id) &&
      flavor.vcpus >= 1 && flavor.vcpus == floor(flavor.vcpus) &&
      flavor.ram_mb >= 1 && flavor.ram_mb == floor(flavor.ram_mb) &&
      flavor.disk_gib == 0 && flavor.ephemeral_gib == 0 && flavor.swap_mb == 0 && flavor.approved
    )])
    error_message = "Use approved existing flavors with positive integer CPU/RAM and zero local root disk, ephemeral disk and swap for the encrypted volume-boot policy."
  }
}

variable "volume_type_catalog" {
  description = "Existing approved encrypted Cinder volume type IDs. Encryption must be observed on the type; this root cannot enable it."
  type = map(object({
    id                     = string
    encryption_verified    = bool
    backup_policy_verified = bool
  }))
  nullable = false
  validation {
    condition = length(var.volume_type_catalog) > 0 && alltrue([for volume_type in values(var.volume_type_catalog) : (
      can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", volume_type.id)) &&
      volume_type.encryption_verified && volume_type.backup_policy_verified
    )])
    error_message = "Volume types require approved existing UUIDs and independently verified encryption and backup policies."
  }
}

variable "network_catalog" {
  description = "Approved existing project-private networks/subnets supplied by the tenant owner; no remote-state access is needed."
  type = map(object({
    network_id = string
    subnet_id  = string
    cidr       = string
  }))
  nullable = false
  validation {
    condition = length(var.network_catalog) > 0 && alltrue([for network in values(var.network_catalog) : (
      alltrue([for id in [network.network_id, network.subnet_id] : can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", id))]) &&
      can(cidrnetmask(network.cidr)) &&
      try(cidrhost(network.cidr, 0) == split("/", network.cidr)[0], false) &&
      try(tonumber(split("/", network.cidr)[1]) >= 8 && tonumber(split("/", network.cidr)[1]) <= 29, false)
    )])
    error_message = "Network references require verified UUIDs and canonical IPv4 /8–/29 subnet ranges."
  }
}

variable "security_group_catalog" {
  description = "Approved existing project security group IDs with effective ingress and egress reviewed."
  type        = map(string)
  nullable    = false
  validation {
    condition     = length(var.security_group_catalog) > 0 && alltrue([for id in values(var.security_group_catalog) : can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", id))])
    error_message = "Security group references must be approved existing UUIDs."
  }
}

variable "instances" {
  description = "Approved instance requests. Key pairs must already exist; no private keys or guest secret payloads are accepted."
  type = map(object({
    name                = string
    image_key           = string
    flavor_key          = string
    volume_type_key     = string
    boot_size_gib       = number
    compute_zone        = string
    storage_zone        = string
    failure_domain      = string
    key_pair            = string
    network_key         = string
    security_group_keys = set(string)
    fixed_ip            = optional(string)
  }))
  nullable = false
  validation {
    condition = length(var.instances) > 0 && alltrue([for instance in values(var.instances) : (
      alltrue([for value in [instance.name, instance.compute_zone, instance.storage_zone, instance.failure_domain, instance.key_pair] : value != "" && value == trimspace(value)]) &&
      contains(keys(var.image_catalog), instance.image_key) &&
      contains(keys(var.flavor_catalog), instance.flavor_key) &&
      contains(keys(var.volume_type_catalog), instance.volume_type_key) &&
      contains(keys(var.network_catalog), instance.network_key) &&
      length(instance.security_group_keys) > 0 &&
      alltrue([for key in instance.security_group_keys : contains(keys(var.security_group_catalog), key)]) &&
      instance.boot_size_gib >= 1 && instance.boot_size_gib == floor(instance.boot_size_gib) &&
      (instance.fixed_ip == null || can(cidrnetmask("${instance.fixed_ip}/32")))
    )])
    error_message = "Instances require known approved catalog keys, explicit zones/failure domain/key pair/security groups, integer boot capacity and valid optional IPv4 addresses."
  }
}

variable "capacity_limits" {
  description = "Approved remaining capacity allocated to this request, not cloud-wide quota defaults."
  type = object({
    instances  = number
    vcpus      = number
    ram_mb     = number
    volumes    = number
    volume_gib = number
  })
  nullable = false
  validation {
    condition     = alltrue([for limit in values(var.capacity_limits) : limit >= 1 && limit == floor(limit)])
    error_message = "All request capacity limits must be finite positive integers."
  }
}

variable "require_high_availability" {
  description = "Require verified distinct compute zones/failure domains and strict host anti-affinity. This does not prove application or platform HA."
  type        = bool
  default     = false
  nullable    = false
  validation {
    condition = !var.require_high_availability || (
      length(var.instances) >= 2 &&
      length(toset([for instance in values(var.instances) : instance.compute_zone])) >= 2 &&
      length(toset([for instance in values(var.instances) : instance.failure_domain])) >= 2
    )
    error_message = "HA requests require at least two instances in independently verified distinct compute zones and failure domains."
  }
}

variable "server_group_name" {
  description = "Approved anti-affinity server group name, required when HA is requested."
  type        = string
  default     = null
  validation {
    condition     = !var.require_high_availability || try(length(trimspace(var.server_group_name)) > 0, false)
    error_message = "Provide an approved server_group_name for the HA anti-affinity group."
  }
}

variable "data_volumes" {
  description = "Optional persistent data volumes attached to known instances. They are protected against destruction."
  type = map(object({
    name            = string
    instance_key    = string
    size_gib        = number
    volume_type_key = string
    storage_zone    = string
  }))
  default  = {}
  nullable = false
  validation {
    condition = alltrue([for volume in values(var.data_volumes) : (
      length(trimspace(volume.name)) > 0 &&
      contains(keys(var.instances), volume.instance_key) &&
      contains(keys(var.volume_type_catalog), volume.volume_type_key) &&
      volume.size_gib >= 1 && volume.size_gib == floor(volume.size_gib) &&
      length(trimspace(volume.storage_zone)) > 0
    )])
    error_message = "Data volumes require names, known instances/types, explicit storage zones and positive integer capacity."
  }
}
