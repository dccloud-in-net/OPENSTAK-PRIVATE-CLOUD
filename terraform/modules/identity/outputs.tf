output "project_ids" {
  description = "Managed project IDs; hand over explicit values without privileged state access."
  value       = { for key, project in openstack_identity_project_v3.projects : key => project.id }
}

output "created_domain_ids" {
  description = "IDs of explicitly created domains, excluding existing references."
  value       = { for key, domain in openstack_identity_project_v3.domains : key => domain.id }
}

output "group_ids" {
  description = "Managed group IDs for identity-owner handover."
  value       = { for key, group in openstack_identity_group_v3.groups : key => group.id }
}

output "project_contracts" {
  description = "Managed project names, identity boundaries and governance tags for plan review."
  value = { for key, project in openstack_identity_project_v3.projects : key => {
    name      = project.name
    domain_id = project.domain_id
    is_domain = project.is_domain
    tags      = project.tags
  } }
}

output "domain_contracts" {
  description = "Identity boundaries of explicitly requested new domains."
  value = { for key, domain in openstack_identity_project_v3.domains : key => {
    name      = domain.name
    is_domain = domain.is_domain
  } }
}

output "project_group_grants" {
  description = "Restricted grant review mapping of principals, roles and project-only scope."
  value = { for key, grant in openstack_identity_role_assignment_v3.project_group_grants : key => {
    project_id = grant.project_id
    group_id   = grant.group_id
    role_id    = grant.role_id
    domain_id  = grant.domain_id
    user_id    = grant.user_id
  } }
}

output "group_memberships" {
  description = "Restricted membership review mapping of existing users to managed groups."
  value = { for key, membership in openstack_identity_user_membership_v3.group_members : key => {
    user_id  = membership.user_id
    group_id = membership.group_id
  } }
}
