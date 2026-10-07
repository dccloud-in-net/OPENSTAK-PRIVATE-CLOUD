resource "openstack_images_image_v2" "private_images" {
  for_each = var.images

  region           = var.region_name
  name             = each.value.name
  local_file_path  = each.value.local_file_path
  container_format = "bare"
  disk_format      = each.value.disk_format
  min_disk_gb      = each.value.min_disk_gb
  min_ram_mb       = each.value.min_ram_mb
  visibility       = "private"
  protected        = true
  hidden           = true
  decompress       = false
  verify_checksum  = true
  properties = merge(local.ownership_metadata, {
    "foundation:sha256"         = each.value.sha256
    "foundation:provenance_url" = each.value.provenance_url
    "foundation:approval_ref"   = each.value.approval_ref
    "foundation:scan_ref"       = each.value.scan_ref
    "foundation:patch_ref"      = each.value.patch_ref
    "foundation:expires_at"     = each.value.expires_at
  })

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = var.capabilities.image_upload_verified
      error_message = "Private image registration requires verified Glance upload and metadata policy."
    }

    precondition {
      condition     = try(filesha256(each.value.local_file_path) == each.value.sha256, false)
      error_message = "Staged image bytes must exist and match the independently approved SHA-256 before upload."
    }

    precondition {
      condition     = try(timecmp(each.value.expires_at, plantimestamp()) > 0, false)
      error_message = "An expired image approval cannot be used for registration."
    }
  }
}
