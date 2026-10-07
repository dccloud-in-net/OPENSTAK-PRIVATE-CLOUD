output "project_id" {
  description = "Explicit existing project boundary."
  value       = var.project_id
}
output "instance_ids" {
  description = "Managed workload identifiers."
  value       = module.workload.instance_ids
}
output "port_ids" {
  description = "Secured workload port identifiers."
  value       = module.workload.port_ids
}
output "boot_volume_ids" {
  description = "Protected persistent encrypted boot volume identifiers."
  value       = module.workload.boot_volume_ids
}
output "data_volume_ids" {
  description = "Protected persistent encrypted data volume identifiers."
  value       = module.workload.data_volume_ids
}
output "load_balancer_ids" {
  description = "Optional verified Octavia identifiers."
  value       = module.load_balancer.load_balancer_ids
}
output "dns_zone_ids" {
  description = "Optional newly owned Designate zone identifiers."
  value       = module.dns.dns_zone_ids
}
output "port_configuration" {
  description = "Reviewable project and port security configuration."
  value       = module.workload.port_configuration
}
output "boot_configuration" {
  description = "Reviewable persistent volume boot configuration."
  value       = module.workload.boot_configuration
}
