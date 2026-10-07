locals {
  domain_ids = merge(var.approved_domains, { for key, domain in openstack_identity_project_v3.domains : key => domain.id })
  memberships = {
    for membership in flatten([
      for group_key, group in var.groups : [
        for user_key in group.member_user_keys : { group_key = group_key, user_key = user_key }
      ]
    ]) : "${membership.group_key}/${membership.user_key}" => membership
  }
}

resource "openstack_identity_project_v3" "domains" {
  for_each = var.domains

  name        = each.value.name
  description = each.value.description
  is_domain   = true
  enabled     = true
  region      = var.region_name

  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = var.execution_evidence.https_endpoints_verified && var.execution_evidence.automation_scope_verified
      error_message = "Verified HTTPS and the approved identity administration scope are required."
    }
  }
}

resource "openstack_identity_project_v3" "projects" {
  for_each = var.projects

  name        = each.value.name
  description = each.value.description
  domain_id   = try(local.domain_ids[each.value.domain_key], null)
  is_domain   = false
  enabled     = true
  region      = var.region_name
  tags = [
    "project:${each.value.name}",
    "owner:${each.value.ownership.owner}",
    "environment:${each.value.ownership.environment}",
    "department:${each.value.ownership.department}",
    "application:${each.value.ownership.application}",
    "cost_center:${each.value.ownership.cost_center}",
    "quota_profile:${each.value.quota_profile}",
    "network_profile:${each.value.profiles.network}",
    "security_profile:${each.value.profiles.security}",
    "logging_profile:${each.value.profiles.logging}",
    "monitoring_profile:${each.value.profiles.monitoring}",
    "backup_profile:${each.value.profiles.backup}",
  ]

  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = var.execution_evidence.https_endpoints_verified && var.execution_evidence.automation_scope_verified
      error_message = "Verified HTTPS and the approved identity administration scope are required."
    }
  }
}

resource "openstack_identity_group_v3" "groups" {
  for_each = var.groups

  name        = each.value.name
  description = each.value.description
  domain_id   = try(local.domain_ids[each.value.domain_key], null)
  region      = var.region_name

  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = var.execution_evidence.https_endpoints_verified && var.execution_evidence.automation_scope_verified
      error_message = "Verified HTTPS and the approved identity administration scope are required."
    }
  }
}

resource "openstack_identity_user_membership_v3" "group_members" {
  for_each = local.memberships

  group_id = openstack_identity_group_v3.groups[each.value.group_key].id
  user_id  = try(var.approved_users[each.value.user_key].id, "")
  region   = var.region_name
}

resource "openstack_identity_role_assignment_v3" "project_group_grants" {
  for_each = var.group_grants

  project_id = try(openstack_identity_project_v3.projects[each.value.project_key].id, null)
  group_id   = try(openstack_identity_group_v3.groups[each.value.group_key].id, null)
  role_id    = try(var.approved_roles[each.value.role_key].id, "")
  region     = var.region_name
}
