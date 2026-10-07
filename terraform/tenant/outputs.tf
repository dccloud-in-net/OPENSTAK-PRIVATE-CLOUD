output "project_id" {
  description = "Explicit existing project boundary."
  value       = var.project_id
}
output "region_name" {
  description = "Explicit verified region."
  value       = var.region_name
}
output "network_ids" {
  description = "New private network identifiers."
  value       = module.tenant_network.network_ids
}
output "subnet_ids" {
  description = "New tenant subnet identifiers."
  value       = module.tenant_network.subnet_ids
}
output "router_id" {
  description = "Optional explicitly approved router identifier."
  value       = module.tenant_network.router_id
}
output "security_group_ids" {
  description = "New private security group identifiers."
  value       = module.security_groups.security_group_ids
}
output "network_configuration" {
  description = "Reviewable isolation and ownership configuration."
  value       = module.tenant_network.network_configuration
}
output "security_group_configuration" {
  description = "Reviewable security group ownership and default-rule removal."
  value       = module.security_groups.security_group_configuration
}
