output "project_ids" {
  description = "Managed project IDs for explicit handover to project foundation owners."
  value       = module.identity.project_ids
}

output "created_domain_ids" {
  description = "Only domains created by this state; existing domain references remain externally owned."
  value       = module.identity.created_domain_ids
}

output "group_ids" {
  description = "Managed group IDs for identity-owner handover."
  value       = module.identity.group_ids
}

output "project_profiles" {
  description = "Approved ownership and profile references, without granting consumers privileged state access."
  value = {
    for key, project in var.projects : key => {
      region        = var.region_name
      ownership     = project.ownership
      quota_profile = project.quota_profile
      profiles      = project.profiles
    }
  }
}

output "optional_quota_contracts" {
  description = "Finite optional-service quotas and privileged review evidence for explicit workload-owner handover."
  value = {
    load_balancing    = module.quotas.load_balancing_quota_limits
    dns               = module.quotas.dns_quota_limits
    review_reference  = var.quota_capabilities.verification_reference
    profile_approvals = { for key, profile in var.quota_profiles : key => profile.approval_reference }
  }
}
