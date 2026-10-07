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
      var.service_evidence.octavia_verified &&
      var.service_evidence.barbican_verified &&
      var.service_evidence.load_balancer_tls_verified &&
      alltrue([for value in [lb.name, lb.availability_zone, lb.provider_name] : value != "" && value == trimspace(value)]) &&
      contains(keys(var.network_catalog), lb.network_key) &&
      length(lb.security_group_keys) > 0 &&
      alltrue([for key in lb.security_group_keys : contains(keys(var.security_group_catalog), key)]) &&
      can(regex("^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/v1/(secrets|containers)/[0-9a-fA-F-]+$", lb.tls_container_ref)) &&
      can(regex("^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/v1/secrets/[0-9a-fA-F-]+$", lb.backend_ca_ref)) &&
      length(lb.allowed_cidrs) > 0 &&
      alltrue([for cidr in lb.allowed_cidrs : can(cidrnetmask(cidr)) && try(tonumber(split("/", cidr)[1]) >= 8, false)]) &&
      length(lb.member_instance_keys) > 0 &&
      alltrue([for key in lb.member_instance_keys : contains(keys(var.member_ports), key) && try(var.member_ports[key].network_key == lb.network_key, false)]) &&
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


variable "service_evidence" {
  description = "Verified optional-service and TLS availability, supplied by the responsible operator."
  type        = object({ octavia_verified = bool, barbican_verified = bool, load_balancer_tls_verified = bool })
  nullable    = false
}
variable "member_ports" {
  description = "Ports from the workload boundary, with approved network keys and assigned addresses."
  type        = map(object({ network_key = string, ip_addresses = list(string) }))
  nullable    = false
  validation {
    condition     = alltrue([for port in values(var.member_ports) : contains(keys(var.network_catalog), port.network_key) && length(port.ip_addresses) > 0 && alltrue([for ip in port.ip_addresses : can(cidrnetmask("${ip}/32"))])])
    error_message = "Load balancer member ports require known approved networks and IPv4 addresses."
  }
}

variable "quota_contract" {
  description = "Reviewed finite remaining optional-service capacity from the privileged quota owner; no privileged state read."
  type = object({
    review_reference = string
    project_id       = string
    region           = string
    loadbalancer     = number
    listener         = number
    pool             = number
    member           = number
    health_monitor   = number
  })
  default = null
  validation {
    condition = var.quota_contract == null ? length(var.load_balancers) == 0 : (
      length(trimspace(var.quota_contract.review_reference)) > 0 &&
      var.quota_contract.project_id == var.project_id && var.quota_contract.region == var.region_name &&
      alltrue([for value in [var.quota_contract.loadbalancer, var.quota_contract.listener, var.quota_contract.pool, var.quota_contract.member, var.quota_contract.health_monitor] : value >= 0 && value == floor(value)]) &&
      length(var.load_balancers) <= var.quota_contract.loadbalancer &&
      length(var.load_balancers) <= var.quota_contract.listener &&
      length(var.load_balancers) <= var.quota_contract.pool &&
      length(var.load_balancers) <= var.quota_contract.health_monitor &&
      sum(concat([0], [for lb in values(var.load_balancers) : length(lb.member_instance_keys)])) <= var.quota_contract.member
    )
    error_message = "Optional service requests require matching project/region review evidence and finite sufficient capacity, including DNS system record reserves."
  }
}
