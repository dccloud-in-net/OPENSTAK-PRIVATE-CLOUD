locals {
  ownership_tags = [for key, value in var.ownership : "${key}=${value}"]
  network_ranges = {
    for key, network in var.networks : key => {
      first = try(sum([for index, octet in split(".", cidrhost(network.cidr, 0)) : tonumber(octet) * pow(256, 3 - index)]), 0)
      last  = try(sum([for index, octet in split(".", cidrhost(network.cidr, -1)) : tonumber(octet) * pow(256, 3 - index)]), 0)
    }
  }
  gateway_addresses = {
    for key, network in var.networks : key => network.gateway_ip == null ? null : try(sum([for index, octet in split(".", network.gateway_ip) : tonumber(octet) * pow(256, 3 - index)]), 0)
  }
  pool_ranges = {
    for key, network in var.networks : key => [
      for pool in network.allocation_pools : {
        first = try(sum([for index, octet in split(".", pool.start) : tonumber(octet) * pow(256, 3 - index)]), 0)
        last  = try(sum([for index, octet in split(".", pool.end) : tonumber(octet) * pow(256, 3 - index)]), 0)
      }
    ]
  }
}

resource "openstack_networking_network_v2" "tenant" {
  depends_on            = [data.openstack_identity_auth_scope_v3.project]
  for_each              = var.networks
  name                  = each.value.name
  description           = "Approved network profile: ${var.approved_profiles.network}; review: ${var.execution_evidence.approval_reference}"
  region                = var.region_name
  tenant_id             = var.project_id
  admin_state_up        = true
  shared                = false
  external              = false
  port_security_enabled = true
  mtu                   = each.value.mtu
  tags                  = local.ownership_tags

  lifecycle {
    prevent_destroy = true
    precondition {
      condition = alltrue([
        for other_key, other_range in local.network_ranges :
        other_key == each.key || local.network_ranges[each.key].last < other_range.first || other_range.last < local.network_ranges[each.key].first
      ])
      error_message = "Tenant subnet CIDRs must not overlap."
    }
  }
}

resource "openstack_networking_subnet_v2" "tenant" {
  depends_on      = [data.openstack_identity_auth_scope_v3.project]
  for_each        = var.networks
  name            = each.value.subnet_name
  description     = "Reserved address range under ${var.approved_profiles.network}"
  region          = var.region_name
  tenant_id       = var.project_id
  network_id      = openstack_networking_network_v2.tenant[each.key].id
  cidr            = each.value.cidr
  ip_version      = 4
  enable_dhcp     = each.value.enable_dhcp
  gateway_ip      = each.value.gateway_ip
  no_gateway      = each.value.gateway_ip == null ? true : null
  dns_nameservers = sort(tolist(each.value.dns_nameservers))
  tags            = local.ownership_tags

  dynamic "allocation_pool" {
    for_each = each.value.allocation_pools
    content {
      start = allocation_pool.value.start
      end   = allocation_pool.value.end
    }
  }

  lifecycle {
    prevent_destroy = true
    precondition {
      condition = alltrue([
        for index, pool in local.pool_ranges[each.key] :
        pool.first > local.network_ranges[each.key].first &&
        pool.last < local.network_ranges[each.key].last &&
        pool.first <= pool.last &&
        (local.gateway_addresses[each.key] == null ? true : local.gateway_addresses[each.key] < pool.first || local.gateway_addresses[each.key] > pool.last) &&
        alltrue([for other_index, other_pool in local.pool_ranges[each.key] : index == other_index || pool.last < other_pool.first || other_pool.last < pool.first])
      ])
      error_message = "Pools must be ordered, disjoint usable addresses inside the subnet, excluding its gateway."
    }
    precondition {
      condition = local.gateway_addresses[each.key] == null ? true : (
        local.gateway_addresses[each.key] > local.network_ranges[each.key].first &&
        local.gateway_addresses[each.key] < local.network_ranges[each.key].last
      )
      error_message = "A gateway must be a usable address inside its subnet."
    }
  }
}

resource "openstack_networking_router_v2" "tenant" {
  depends_on          = [data.openstack_identity_auth_scope_v3.project]
  count               = var.router == null ? 0 : 1
  name                = var.router.name
  description         = "Reviewed routing profile: ${var.approved_profiles.routing}"
  region              = var.region_name
  tenant_id           = var.project_id
  admin_state_up      = true
  external_network_id = var.router.external_network_id
  enable_snat         = var.router.enable_snat
  tags                = local.ownership_tags
  lifecycle {
    prevent_destroy = true
  }
}

resource "openstack_networking_router_interface_v2" "tenant" {
  depends_on    = [data.openstack_identity_auth_scope_v3.project]
  for_each      = var.router == null ? toset([]) : var.router.subnet_keys
  region        = var.region_name
  router_id     = openstack_networking_router_v2.tenant[0].id
  subnet_id     = openstack_networking_subnet_v2.tenant[each.key].id
  force_destroy = false
  lifecycle {
    prevent_destroy = true
  }
}
