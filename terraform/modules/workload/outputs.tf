output "project_id" {
  description = "Explicit existing project boundary."
  value       = var.project_id
}
output "instance_ids" {
  description = "New managed instances keyed by reviewed requests."
  value       = { for key, instance in openstack_compute_instance_v2.workload : key => instance.id }
}
output "port_ids" {
  description = "Secured project ports."
  value       = { for key, port in openstack_networking_port_v2.workload : key => port.id }
}
output "boot_volume_ids" {
  description = "Persistent encrypted boot volumes; data survives instance termination."
  value       = { for key, volume in openstack_blockstorage_volume_v3.boot : key => volume.id }
}
output "data_volume_ids" {
  description = "Protected persistent data volumes."
  value       = { for key, volume in openstack_blockstorage_volume_v3.data : key => volume.id }
}

output "port_addresses" {
  description = "Managed port addresses and network keys for approved load-balancer membership."
  value       = { for key, port in openstack_networking_port_v2.workload : key => { network_key = var.instances[key].network_key, ip_addresses = port.all_fixed_ips } }
}
output "port_configuration" {
  description = "Reviewable port security and project ownership."
  value       = { for key, port in openstack_networking_port_v2.workload : key => { project_id = port.tenant_id, port_security_enabled = port.port_security_enabled, no_security_groups = port.no_security_groups, security_group_ids = port.security_group_ids } }
}
output "boot_configuration" {
  description = "Persistent volume boot configuration."
  value       = { for key, instance in openstack_compute_instance_v2.workload : key => { delete_on_termination = instance.block_device[0].delete_on_termination, destination_type = instance.block_device[0].destination_type } }
}
