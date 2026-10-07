resource "openstack_dns_zone_v2" "workload" {
  depends_on  = [data.openstack_identity_auth_scope_v3.project]
  for_each    = var.dns_zones
  name        = each.value.name
  email       = each.value.email
  ttl         = each.value.ttl
  description = "Owned by ${var.ownership.owner}; application ${var.ownership.application}; review: ${var.execution_evidence.approval_reference}; quota review: ${var.quota_contract.review_reference}"
  type        = "PRIMARY"
  region      = var.region_name
  project_id  = var.project_id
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

resource "openstack_dns_recordset_v2" "workload" {
  depends_on  = [data.openstack_identity_auth_scope_v3.project]
  for_each    = var.dns_records
  zone_id     = openstack_dns_zone_v2.workload[each.value.zone_key].id
  name        = each.value.name
  type        = each.value.type
  ttl         = each.value.ttl
  records     = sort(tolist(each.value.records))
  description = "Reviewed application record; owner ${var.ownership.owner}"
  region      = var.region_name
  project_id  = var.project_id
}
