locals {
  ownership_tags = [for key, value in var.ownership : "${key}=${value}"]
}

resource "openstack_networking_secgroup_v2" "tenant" {
  depends_on           = [data.openstack_identity_auth_scope_v3.project]
  for_each             = var.security_groups
  name                 = each.value.name
  description          = "${each.value.description}; review: ${var.execution_evidence.approval_reference}"
  region               = var.region_name
  tenant_id            = var.project_id
  delete_default_rules = true
  stateful             = true
  tags                 = local.ownership_tags
  lifecycle {
    prevent_destroy = true
  }
}

resource "openstack_networking_secgroup_rule_v2" "allowlist" {
  depends_on        = [data.openstack_identity_auth_scope_v3.project]
  for_each          = var.security_rules
  region            = var.region_name
  tenant_id         = var.project_id
  security_group_id = openstack_networking_secgroup_v2.tenant[each.value.group_key].id
  description       = each.value.description
  direction         = each.value.direction
  ethertype         = "IPv4"
  protocol          = each.value.protocol
  port_range_min    = each.value.port_range_min
  port_range_max    = each.value.port_range_max
  remote_ip_prefix  = each.value.remote_ip_prefix
}
