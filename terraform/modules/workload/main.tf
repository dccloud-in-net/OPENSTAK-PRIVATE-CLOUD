locals {
  metadata = merge(var.ownership, {
    project_id         = var.project_id
    approval_reference = var.execution_evidence.approval_reference
    logging_profile    = var.approved_profiles.logging
    monitor_profile    = var.approved_profiles.monitoring
    backup_profile     = var.approved_profiles.backup
    recovery_profile   = var.approved_profiles.recovery
  })
  ownership_tags   = [for key, value in var.ownership : "${key}=${value}"]
  requested_vcpus  = sum([for instance in values(var.instances) : try(var.flavor_catalog[instance.flavor_key].vcpus, 0)])
  requested_ram_mb = sum([for instance in values(var.instances) : try(var.flavor_catalog[instance.flavor_key].ram_mb, 0)])
  requested_volume_gib = sum(concat(
    [for instance in values(var.instances) : instance.boot_size_gib],
    [for volume in values(var.data_volumes) : volume.size_gib]
  ))
  capacity_sufficient = (
    length(var.instances) <= var.capacity_limits.instances &&
    local.requested_vcpus <= var.capacity_limits.vcpus &&
    local.requested_ram_mb <= var.capacity_limits.ram_mb &&
    length(var.instances) + length(var.data_volumes) <= var.capacity_limits.volumes &&
    local.requested_volume_gib <= var.capacity_limits.volume_gib
  )
  network_ranges = {
    for key, network in var.network_catalog : key => {
      first = try(sum([for index, octet in split(".", cidrhost(network.cidr, 0)) : tonumber(octet) * pow(256, 3 - index)]), 0)
      last  = try(sum([for index, octet in split(".", cidrhost(network.cidr, -1)) : tonumber(octet) * pow(256, 3 - index)]), 0)
    }
  }
  fixed_addresses = {
    for key, instance in var.instances : key => instance.fixed_ip == null ? null : try(sum([for index, octet in split(".", instance.fixed_ip) : tonumber(octet) * pow(256, 3 - index)]), 0)
  }
}

resource "openstack_networking_port_v2" "workload" {
  depends_on            = [data.openstack_identity_auth_scope_v3.project]
  for_each              = var.instances
  name                  = "${each.value.name}-port"
  description           = "Approved security profile: ${var.approved_profiles.security}"
  region                = var.region_name
  tenant_id             = var.project_id
  network_id            = var.network_catalog[each.value.network_key].network_id
  admin_state_up        = true
  port_security_enabled = true
  no_security_groups    = false
  security_group_ids    = sort([for key in each.value.security_group_keys : var.security_group_catalog[key]])
  tags                  = local.ownership_tags

  fixed_ip {
    subnet_id  = var.network_catalog[each.value.network_key].subnet_id
    ip_address = each.value.fixed_ip
  }
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = local.capacity_sufficient
      error_message = "Requested instance, CPU, RAM, volume count or storage exceeds approved finite capacity."
    }
    precondition {
      condition = local.fixed_addresses[each.key] == null ? true : (
        local.fixed_addresses[each.key] > local.network_ranges[each.value.network_key].first &&
        local.fixed_addresses[each.key] < local.network_ranges[each.value.network_key].last &&
        alltrue([for other_key, other in var.instances : other_key == each.key || other.network_key != each.value.network_key || other.fixed_ip != each.value.fixed_ip])
      )
      error_message = "Fixed addresses must be unique usable addresses inside the approved subnet; reserved gateways/pools must also be checked by the network owner."
    }
  }
}

resource "openstack_blockstorage_volume_v3" "boot" {
  depends_on           = [data.openstack_identity_auth_scope_v3.project]
  for_each             = var.instances
  name                 = "${each.value.name}-boot"
  description          = "Encrypted boot volume under ${var.approved_profiles.backup}"
  region               = var.region_name
  size                 = each.value.boot_size_gib
  image_id             = var.image_catalog[each.value.image_key].id
  volume_type          = var.volume_type_catalog[each.value.volume_type_key].id
  availability_zone    = each.value.storage_zone
  metadata             = local.metadata
  enable_online_resize = false
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = local.capacity_sufficient
      error_message = "Requested workload exceeds approved finite capacity."
    }
  }
}

resource "openstack_compute_servergroup_v2" "anti_affinity" {
  depends_on = [data.openstack_identity_auth_scope_v3.project]
  count      = var.require_high_availability ? 1 : 0
  region     = var.region_name
  name       = var.server_group_name
  policies   = ["anti-affinity"]
  lifecycle {
    prevent_destroy = true
  }
}

resource "openstack_compute_instance_v2" "workload" {
  depends_on          = [data.openstack_identity_auth_scope_v3.project]
  for_each            = var.instances
  name                = each.value.name
  region              = var.region_name
  flavor_id           = var.flavor_catalog[each.value.flavor_key].id
  key_pair            = each.value.key_pair
  availability_zone   = each.value.compute_zone
  metadata            = merge(local.metadata, { failure_domain = each.value.failure_domain })
  tags                = local.ownership_tags
  config_drive        = false
  force_delete        = false
  stop_before_destroy = true

  network {
    port = openstack_networking_port_v2.workload[each.key].id
  }
  block_device {
    uuid                  = openstack_blockstorage_volume_v3.boot[each.key].id
    source_type           = "volume"
    destination_type      = "volume"
    boot_index            = 0
    delete_on_termination = false
    multiattach           = false
  }
  dynamic "scheduler_hints" {
    for_each = var.require_high_availability ? [1] : []
    content {
      group = openstack_compute_servergroup_v2.anti_affinity[0].id
    }
  }
  lifecycle {
    prevent_destroy = true
  }
}

resource "openstack_blockstorage_volume_v3" "data" {
  depends_on           = [data.openstack_identity_auth_scope_v3.project]
  for_each             = var.data_volumes
  name                 = each.value.name
  description          = "Persistent encrypted data under ${var.approved_profiles.backup}"
  region               = var.region_name
  size                 = each.value.size_gib
  volume_type          = var.volume_type_catalog[each.value.volume_type_key].id
  availability_zone    = each.value.storage_zone
  metadata             = local.metadata
  enable_online_resize = false
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = local.capacity_sufficient
      error_message = "Requested workload exceeds approved finite capacity."
    }
    precondition {
      condition     = each.value.storage_zone == var.instances[each.value.instance_key].storage_zone
      error_message = "Data volumes must use the instance's approved storage zone; operators must verify compute/storage attachment compatibility."
    }
  }
}

resource "openstack_compute_volume_attach_v2" "data" {
  depends_on  = [data.openstack_identity_auth_scope_v3.project]
  for_each    = var.data_volumes
  region      = var.region_name
  instance_id = openstack_compute_instance_v2.workload[each.value.instance_key].id
  volume_id   = openstack_blockstorage_volume_v3.data[each.key].id
  multiattach = false
  lifecycle {
    prevent_destroy = true
  }
}
