output "security_group_ids" {
  description = "Project security group identifiers for approved onboarding catalogs."
  value       = { for key, group in openstack_networking_secgroup_v2.tenant : key => group.id }
}
output "security_group_configuration" {
  description = "Reviewed project ownership and removal of default rules."
  value       = { for key, group in openstack_networking_secgroup_v2.tenant : key => { project_id = group.tenant_id, delete_default_rules = group.delete_default_rules } }
}
