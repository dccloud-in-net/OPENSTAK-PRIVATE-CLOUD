output "dns_zone_ids" {
  description = "Newly managed owned Designate zone identifiers."
  value       = { for key, zone in openstack_dns_zone_v2.workload : key => zone.id }
}
