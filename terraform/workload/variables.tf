variable "cloud_name" {
  description = "Approved clouds.yaml profile; authentication material stays outside source."
  type        = string
  nullable    = false
  validation {
    condition     = var.cloud_name != "" && var.cloud_name == trimspace(var.cloud_name)
    error_message = "cloud_name must be a nonblank approved profile."
  }
}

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

variable "load_balancers" {
  description = "Optional verified Octavia HTTPS service. TLS references must be approved existing Barbican secret or legacy certificate container references; no secret content is supplied."
  type = map(object({
    name                 = string
    network_key          = string
    security_group_keys  = set(string)
    availability_zone    = string
    provider_name        = string
    flavor_id            = optional(string)
    tls_container_ref    = string
    backend_ca_ref       = string
    allowed_cidrs        = set(string)
    member_instance_keys = set(string)
    member_port          = number
    connection_limit     = number
    health_delay         = number
    health_timeout       = number
    health_retries       = number
    health_path          = string
  }))
  default  = {}
  nullable = false
  validation {
    condition = alltrue([for lb in values(var.load_balancers) : (
      var.approved_profiles.octavia_verified &&
      var.approved_profiles.barbican_verified &&
      var.approved_profiles.load_balancer_tls_verified &&
      alltrue([for value in [lb.name, lb.availability_zone, lb.provider_name] : value != "" && value == trimspace(value)]) &&
      contains(keys(var.network_catalog), lb.network_key) &&
      length(lb.security_group_keys) > 0 &&
      alltrue([for key in lb.security_group_keys : contains(keys(var.security_group_catalog), key)]) &&
      can(regex("^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/v1/(secrets|containers)/[0-9a-fA-F-]+$", lb.tls_container_ref)) &&
      can(regex("^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/v1/secrets/[0-9a-fA-F-]+$", lb.backend_ca_ref)) &&
      length(lb.allowed_cidrs) > 0 &&
      alltrue([for cidr in lb.allowed_cidrs : can(cidrnetmask(cidr)) && try(tonumber(split("/", cidr)[1]) >= 8, false)]) &&
      length(lb.member_instance_keys) > 0 &&
      alltrue([for key in lb.member_instance_keys : contains(keys(var.instances), key) && try(var.instances[key].network_key == lb.network_key, false)]) &&
      lb.member_port >= 1 && lb.member_port <= 65535 && lb.member_port == floor(lb.member_port) &&
      lb.connection_limit >= 1 && lb.connection_limit == floor(lb.connection_limit) &&
      lb.health_delay >= 2 && lb.health_delay == floor(lb.health_delay) &&
      lb.health_timeout >= 1 && lb.health_timeout < lb.health_delay && lb.health_timeout == floor(lb.health_timeout) &&
      lb.health_retries >= 1 && lb.health_retries <= 10 && lb.health_retries == floor(lb.health_retries) &&
      startswith(lb.health_path, "/")
    )])
    error_message = "Load balancers require verified Octavia/Barbican/TLS, known network/groups/members, HTTPS listener secret/container and CA secret references, restricted client CIDRs and bounded explicit health/connection settings."
  }
}

variable "dns_zones" {
  description = "Optional newly owned primary Designate zones. Existing zones are not adopted."
  type        = map(object({ name = string, email = string, ttl = number }))
  default     = {}
  nullable    = false
  validation {
    condition = alltrue([for zone in values(var.dns_zones) : (
      var.approved_profiles.designate_verified && var.approved_profiles.dns_authority_verified &&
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


variable "optional_service_quotas" {
  description = "Reviewed finite remaining capacity handover from the identity/quota owner. Null entries disable optional service provisioning."
  type = object({
    load_balancing = optional(object({
      review_reference = string
      project_id       = string
      region           = string
      loadbalancer     = number
      listener         = number
      pool             = number
      member           = number
      health_monitor   = number
    }))
    dns = optional(object({
      review_reference             = string
      project_id                   = string
      region                       = string
      zones                        = number
      zone_recordsets              = number
      zone_records                 = number
      recordset_records            = number
      reserved_recordsets_per_zone = number
      reserved_records_per_zone    = number
    }))
  })
  default  = {}
  nullable = false
  validation {
    condition = var.optional_service_quotas.load_balancing == null ? length(var.load_balancers) == 0 : (
      length(trimspace(var.optional_service_quotas.load_balancing.review_reference)) > 0 &&
      var.optional_service_quotas.load_balancing.project_id == var.project_id && var.optional_service_quotas.load_balancing.region == var.region_name &&
      alltrue([for value in [var.optional_service_quotas.load_balancing.loadbalancer, var.optional_service_quotas.load_balancing.listener, var.optional_service_quotas.load_balancing.pool, var.optional_service_quotas.load_balancing.member, var.optional_service_quotas.load_balancing.health_monitor] : value >= 0 && value == floor(value)]) &&
      length(var.load_balancers) <= var.optional_service_quotas.load_balancing.loadbalancer &&
      length(var.load_balancers) <= var.optional_service_quotas.load_balancing.listener &&
      length(var.load_balancers) <= var.optional_service_quotas.load_balancing.pool &&
      length(var.load_balancers) <= var.optional_service_quotas.load_balancing.health_monitor &&
      sum(concat([0], [for lb in values(var.load_balancers) : length(lb.member_instance_keys)])) <= var.optional_service_quotas.load_balancing.member
    )
    error_message = "Requested load balancers require a reviewed matching project/region finite capacity contract."
  }
  validation {
    condition = var.optional_service_quotas.dns == null ? length(var.dns_zones) == 0 : (
      length(trimspace(var.optional_service_quotas.dns.review_reference)) > 0 &&
      var.optional_service_quotas.dns.project_id == var.project_id && var.optional_service_quotas.dns.region == var.region_name &&
      alltrue([for value in [var.optional_service_quotas.dns.zones, var.optional_service_quotas.dns.zone_recordsets, var.optional_service_quotas.dns.zone_records, var.optional_service_quotas.dns.recordset_records, var.optional_service_quotas.dns.reserved_recordsets_per_zone, var.optional_service_quotas.dns.reserved_records_per_zone] : value >= 0 && value == floor(value)]) &&
      var.optional_service_quotas.dns.reserved_recordsets_per_zone >= 2 && var.optional_service_quotas.dns.reserved_records_per_zone >= 0 &&
      length(var.dns_zones) <= var.optional_service_quotas.dns.zones &&
      alltrue([for record in values(var.dns_records) : length(record.records) <= var.optional_service_quotas.dns.recordset_records]) &&
      alltrue([for zone_key in keys(var.dns_zones) :
        length([for record in values(var.dns_records) : record if record.zone_key == zone_key]) + var.optional_service_quotas.dns.reserved_recordsets_per_zone <= var.optional_service_quotas.dns.zone_recordsets &&
        sum(concat([0], [for record in values(var.dns_records) : length(record.records) if record.zone_key == zone_key])) + var.optional_service_quotas.dns.reserved_records_per_zone <= var.optional_service_quotas.dns.zone_records
      ])
    )
    error_message = "Requested DNS zones require reviewed matching project/region finite capacity and explicit system record reserves."
  }
}
