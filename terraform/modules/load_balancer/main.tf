locals {
  ownership_tags = [for key, value in var.ownership : "${key}=${value}"]
  load_balancer_members = merge({}, [
    for lb_key, lb in var.load_balancers : {
      for instance_key in lb.member_instance_keys : "${lb_key}/${instance_key}" => {
        lb_key       = lb_key
        instance_key = instance_key
        network_key  = lb.network_key
        member_port  = lb.member_port
      }
    }
  ]...)
}

resource "openstack_lb_loadbalancer_v2" "workload" {
  depends_on            = [data.openstack_identity_auth_scope_v3.project]
  for_each              = var.load_balancers
  name                  = each.value.name
  description           = "Approved HTTPS application ingress; review: ${var.execution_evidence.approval_reference}; quota review: ${var.quota_contract.review_reference}"
  region                = var.region_name
  tenant_id             = var.project_id
  vip_subnet_id         = var.network_catalog[each.value.network_key].subnet_id
  security_group_ids    = sort([for key in each.value.security_group_keys : var.security_group_catalog[key]])
  availability_zone     = each.value.availability_zone
  loadbalancer_provider = each.value.provider_name
  flavor_id             = each.value.flavor_id
  admin_state_up        = true
  tags                  = local.ownership_tags
  lifecycle {
    prevent_destroy = true
    precondition {
      condition = var.quota_contract != null && try(
        var.quota_contract.project_id == var.project_id && var.quota_contract.region == var.region_name && length(trimspace(var.quota_contract.review_reference)) > 0,
        false
      )
      error_message = "The optional service requires a reviewed finite quota contract for this exact project and region."
    }
  }
}

resource "openstack_lb_listener_v2" "https" {
  depends_on                = [data.openstack_identity_auth_scope_v3.project]
  for_each                  = var.load_balancers
  name                      = "${each.value.name}-https"
  region                    = var.region_name
  tenant_id                 = var.project_id
  loadbalancer_id           = openstack_lb_loadbalancer_v2.workload[each.key].id
  protocol                  = "TERMINATED_HTTPS"
  protocol_port             = 443
  default_tls_container_ref = each.value.tls_container_ref
  tls_versions              = ["TLSv1.2", "TLSv1.3"]
  allowed_cidrs             = sort(tolist(each.value.allowed_cidrs))
  connection_limit          = each.value.connection_limit
  admin_state_up            = true
  tags                      = local.ownership_tags
}

resource "openstack_lb_pool_v2" "https" {
  depends_on           = [data.openstack_identity_auth_scope_v3.project]
  for_each             = var.load_balancers
  name                 = "${each.value.name}-pool"
  region               = var.region_name
  tenant_id            = var.project_id
  listener_id          = openstack_lb_listener_v2.https[each.key].id
  protocol             = "HTTPS"
  lb_method            = "ROUND_ROBIN"
  tls_enabled          = true
  ca_tls_container_ref = each.value.backend_ca_ref
  tls_versions         = ["TLSv1.2", "TLSv1.3"]
  admin_state_up       = true
  tags                 = local.ownership_tags
}

resource "openstack_lb_member_v2" "workload" {
  depends_on     = [data.openstack_identity_auth_scope_v3.project]
  for_each       = local.load_balancer_members
  name           = each.value.instance_key
  region         = var.region_name
  tenant_id      = var.project_id
  pool_id        = openstack_lb_pool_v2.https[each.value.lb_key].id
  address        = var.member_ports[each.value.instance_key].ip_addresses[0]
  subnet_id      = var.network_catalog[each.value.network_key].subnet_id
  protocol_port  = each.value.member_port
  weight         = 1
  admin_state_up = true
}

resource "openstack_lb_monitor_v2" "https" {
  depends_on     = [data.openstack_identity_auth_scope_v3.project]
  for_each       = var.load_balancers
  name           = "${each.value.name}-health"
  region         = var.region_name
  tenant_id      = var.project_id
  pool_id        = openstack_lb_pool_v2.https[each.key].id
  type           = "HTTPS"
  delay          = each.value.health_delay
  timeout        = each.value.health_timeout
  max_retries    = each.value.health_retries
  http_method    = "GET"
  url_path       = each.value.health_path
  expected_codes = "200"
  admin_state_up = true
}
