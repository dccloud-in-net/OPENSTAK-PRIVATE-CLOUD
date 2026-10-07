variable "cloud_name" {
  description = "Explicit approved clouds.yaml profile; credentials remain outside configuration."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.cloud_name)) > 0 && var.cloud_name == trimspace(var.cloud_name)
    error_message = "cloud_name must be a nonblank approved profile without surrounding whitespace."
  }
}

variable "region_name" {
  description = "Explicit API-verified region."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.region_name)) > 0 && var.region_name == trimspace(var.region_name)
    error_message = "region_name must be a nonblank verified region without surrounding whitespace."
  }
}

variable "execution_evidence" {
  description = "Operator attestations tied to reviewed evidence; these flags do not perform verification."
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
    error_message = "Reviewed approval, verified HTTPS and automation scope are required; production also requires verified remote state."
  }
}

variable "ownership" {
  description = "Approved accountable ownership, recorded where catalog resources support metadata."
  type = object({
    project     = string
    owner       = string
    environment = string
    department  = string
    application = string
    cost_center = string
  })
  default = null

  validation {
    condition = var.ownership == null ? (
      length(var.flavors) + length(var.images) + length(var.volume_types) + length(var.volume_type_access) == 0
    ) : alltrue([for value in var.ownership : length(trimspace(value)) > 0 && value == trimspace(value)])
    error_message = "Every nonempty catalog change requires all six nonblank approved ownership fields."
  }
}

variable "capabilities" {
  description = "Explicit operator attestations of service, policy and metadata compatibility. No service is assumed available."
  type = object({
    compute_catalog_verified       = optional(bool, false)
    flavor_extra_specs_verified    = optional(bool, false)
    image_upload_verified          = optional(bool, false)
    block_storage_catalog_verified = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition = (
      (length(var.flavors) == 0 || var.capabilities.compute_catalog_verified) &&
      (length(var.images) == 0 || var.capabilities.image_upload_verified) &&
      (length(var.volume_types) + length(var.volume_type_access) == 0 || var.capabilities.block_storage_catalog_verified) &&
      (alltrue([for flavor in var.flavors : length(flavor.extra_specs) == 0]) || var.capabilities.flavor_extra_specs_verified)
    )
    error_message = "Nonempty catalog changes need verified service/policy capabilities; flavor scheduling extra_specs require separate verification."
  }
}

variable "flavors" {
  description = "New private flavors with explicit project access. Existing flavors remain external references."
  type = map(object({
    name         = string
    vcpus        = number
    ram_mb       = number
    disk_gb      = number
    ephemeral_gb = optional(number, 0)
    swap_mb      = optional(number, 0)
    project_ids  = set(string)
    extra_specs  = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, flavor in var.flavors :
      length(trimspace(key)) > 0 && length(trimspace(flavor.name)) > 0 &&
      flavor.name == trimspace(flavor.name) &&
      alltrue([for amount in [flavor.vcpus, flavor.ram_mb] : amount > 0 && amount == floor(amount)]) &&
      alltrue([for amount in [flavor.disk_gb, flavor.ephemeral_gb, flavor.swap_mb] : amount >= 0 && amount == floor(amount)]) &&
      length(flavor.project_ids) > 0 &&
      alltrue([for id in flavor.project_ids : can(regex("^([0-9a-fA-F]{32}|[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})$", id))]) &&
      alltrue([for name, value in flavor.extra_specs : length(trimspace(name)) > 0 && length(trimspace(value)) > 0 && !startswith(name, "foundation:")])
    ])
    error_message = "Flavors need positive integer CPU/RAM, finite nonnegative integer disk values, explicit verified project IDs, names and approved extra_specs; foundation: metadata is reserved."
  }

  validation {
    condition     = length(distinct([for flavor in var.flavors : flavor.name])) == length(var.flavors)
    error_message = "Managed flavor names must be unique within this state."
  }
}

variable "images" {
  description = "New private images from immutable, operator-staged and independently approved bytes; no source authentication is accepted."
  type = map(object({
    name            = string
    local_file_path = string
    sha256          = string
    provenance_url  = string
    disk_format     = string
    min_disk_gb     = number
    min_ram_mb      = number
    approval_ref    = string
    scan_ref        = string
    patch_ref       = string
    expires_at      = string
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, image in var.images :
      length(trimspace(key)) > 0 &&
      alltrue([for value in [image.name, image.local_file_path, image.approval_ref, image.scan_ref, image.patch_ref] : length(trimspace(value)) > 0 && value == trimspace(value)]) &&
      can(regex("^[0-9a-f]{64}$", image.sha256)) &&
      can(regex("^https://[a-zA-Z0-9.-]+(:[0-9]+)?/[^@?#[:space:]]*$", image.provenance_url)) &&
      contains(["raw", "qcow2"], image.disk_format) &&
      alltrue([for amount in [image.min_disk_gb, image.min_ram_mb] : amount >= 0 && amount == floor(amount)]) &&
      can(timecmp(image.expires_at, "2000-01-01T00:00:00Z"))
    ])
    error_message = "Images need approved names/bytes, lowercase SHA-256, credential-free HTTPS provenance without query or fragment, raw/qcow2 format, nonnegative integer limits, approval/scan/patch references and RFC3339 expiry."
  }

  validation {
    condition     = length(distinct([for image in var.images : image.name])) == length(var.images)
    error_message = "Managed image names must be unique within this state."
  }
}

variable "volume_types" {
  description = "New private volume types for operator encryption setup. No project access is granted here."
  type = map(object({
    name         = string
    description  = string
    backend_name = string
    extra_specs  = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, volume_type in var.volume_types :
      length(trimspace(key)) > 0 &&
      alltrue([for value in [volume_type.name, volume_type.description, volume_type.backend_name] : length(trimspace(value)) > 0 && value == trimspace(value)]) &&
      alltrue([for name, value in volume_type.extra_specs : length(trimspace(name)) > 0 && length(trimspace(value)) > 0 && name != "volume_backend_name" && !startswith(name, "foundation:")])
    ])
    error_message = "Private volume types need verified names/backend, an approved description and explicit extra_specs; backend and foundation: keys are reserved."
  }

  validation {
    condition     = length(distinct([for volume_type in var.volume_types : volume_type.name])) == length(var.volume_types)
    error_message = "Managed volume type names must be unique within this state."
  }
}

variable "volume_type_access" {
  description = "Explicit grants to existing private encrypted types after operator setup and independent read-only verification."
  type = map(object({
    volume_type_id         = string
    project_id             = string
    private_type_verified  = bool
    encryption_verified    = bool
    backend_name           = string
    encryption_provider    = string
    cipher                 = string
    key_size               = number
    control_location       = string
    verification_reference = string
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([for key, access in var.volume_type_access :
      length(trimspace(key)) > 0 && access.private_type_verified && access.encryption_verified &&
      alltrue([for id in [access.volume_type_id, access.project_id] : can(regex("^([0-9a-fA-F]{32}|[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})$", id))]) &&
      alltrue([for value in [access.backend_name, access.encryption_provider, access.cipher, access.verification_reference] : length(trimspace(value)) > 0 && value == trimspace(value)]) &&
      access.key_size > 0 && access.key_size == floor(access.key_size) && access.key_size % 8 == 0 &&
      contains(["front-end", "back-end"], access.control_location)
    ])
    error_message = "Type grants require verified private encrypted existing types, verified IDs/backend/cipher/provider, positive whole-byte key size, front-end/back-end control location and evidence."
  }

  validation {
    condition     = length(distinct([for access in var.volume_type_access : "${access.volume_type_id}/${access.project_id}"])) == length(var.volume_type_access)
    error_message = "Each volume type/project access pair must be managed exactly once."
  }
}
