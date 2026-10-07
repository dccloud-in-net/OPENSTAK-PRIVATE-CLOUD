output "flavor_ids" {
  description = "Only the newly managed private flavor IDs, keyed by approved configuration key."
  value       = module.catalog.flavor_ids
}

output "image_ids" {
  description = "Only newly registered private image IDs. Approval does not prove guest boot or patch state."
  value       = module.catalog.image_ids
}

output "volume_type_ids" {
  description = "New private type IDs requiring operator encryption setup; creation alone is not an encrypted storage profile."
  value       = module.catalog.volume_type_ids
}

output "volume_type_access_ids" {
  description = "Managed access grants for independently verified existing encrypted private types."
  value       = module.catalog.volume_type_access_ids
}
