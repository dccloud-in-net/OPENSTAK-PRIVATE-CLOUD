output "project_id" {
  description = "Explicit project boundary for reviewed onboarding references."
  value       = var.project_id
}
output "region_name" {
  description = "Explicit region boundary."
  value       = var.region_name
}
output "network_ids" {
  description = "New private network IDs, keyed by approved input keys."
  value       = { for key, network in openstack_networking_network_v2.tenant : key => network.id }
}
output "subnet_ids" {
  description = "New subnet IDs for the matching network keys."
  value       = { for key, subnet in openstack_networking_subnet_v2.tenant : key => subnet.id }
}
output "router_id" {
  description = "Optional approved router ID; null for isolated networks."
  value       = var.router == null ? null : openstack_networking_router_v2.tenant[0].id
}


output "network_configuration" {
  description = "Reviewable tenant ownership and isolation configuration."
  value       = { for key, network in openstack_networking_network_v2.tenant : key => { project_id = network.tenant_id, shared = network.shared, external = network.external, port_security_enabled = network.port_security_enabled } }
}
