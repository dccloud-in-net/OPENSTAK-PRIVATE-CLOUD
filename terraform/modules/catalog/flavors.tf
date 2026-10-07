resource "openstack_compute_flavor_v2" "private_flavors" {
  for_each = var.flavors

  region    = var.region_name
  name      = each.value.name
  vcpus     = each.value.vcpus
  ram       = each.value.ram_mb
  disk      = each.value.disk_gb
  ephemeral = each.value.ephemeral_gb
  swap      = each.value.swap_mb
  is_public = false
  extra_specs = merge(
    each.value.extra_specs,
    local.ownership_metadata
  )

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = var.capabilities.compute_catalog_verified && (length(each.value.extra_specs) == 0 || var.capabilities.flavor_extra_specs_verified)
      error_message = "Private flavor creation requires verified catalog policy and any requested scheduling specifications."
    }
  }
}

resource "openstack_compute_flavor_access_v2" "approved_projects" {
  for_each = local.flavor_access

  region    = var.region_name
  flavor_id = openstack_compute_flavor_v2.private_flavors[each.value.flavor_key].id
  tenant_id = each.value.project_id

  lifecycle {
    prevent_destroy = true
  }
}
