resource "openstack_blockstorage_volume_type_v3" "private_types" {
  for_each = var.volume_types

  region      = var.region_name
  name        = each.value.name
  description = each.value.description
  is_public   = false
  extra_specs = merge(each.value.extra_specs, local.ownership_metadata, {
    volume_backend_name = each.value.backend_name
  })

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = var.capabilities.block_storage_catalog_verified
      error_message = "Private type creation requires verified backend and catalog policy."
    }
  }
}

resource "openstack_blockstorage_volume_type_access_v3" "verified_encrypted_types" {
  for_each = var.volume_type_access

  region         = var.region_name
  volume_type_id = each.value.volume_type_id
  project_id     = each.value.project_id

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = var.capabilities.block_storage_catalog_verified
      error_message = "Encrypted type access requires verified Cinder catalog and access policy."
    }
  }
}
