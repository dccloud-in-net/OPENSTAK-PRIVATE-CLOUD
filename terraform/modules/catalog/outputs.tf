output "flavor_ids" {
  description = "Only the newly managed private flavor IDs, keyed by approved configuration key."
  value       = { for key, flavor in openstack_compute_flavor_v2.private_flavors : key => flavor.id }
}

output "image_ids" {
  description = "Only newly registered private image IDs. Approval does not prove guest boot or patch state."
  value       = { for key, image in openstack_images_image_v2.private_images : key => image.id }
}

output "volume_type_ids" {
  description = "New private type IDs requiring operator encryption setup; creation alone is not an encrypted storage profile."
  value       = { for key, volume_type in openstack_blockstorage_volume_type_v3.private_types : key => volume_type.id }
}

output "volume_type_access_ids" {
  description = "Managed access grants for independently verified existing encrypted private types."
  value       = { for key, access in openstack_blockstorage_volume_type_access_v3.verified_encrypted_types : key => access.id }
}
