module "identity" {
  source = "../modules/identity"

  region_name             = var.region_name
  execution_evidence      = var.execution_evidence
  approved_domains        = var.approved_domains
  domains                 = var.domains
  approved_profiles       = var.approved_profiles
  approved_quota_profiles = toset(keys(var.quota_profiles))
  projects                = var.projects
  approved_users          = var.approved_users
  groups                  = var.groups
  approved_roles          = var.approved_roles
  group_grants            = var.group_grants
}

module "quotas" {
  source = "../modules/quotas"

  region_name        = var.region_name
  execution_evidence = var.execution_evidence
  quota_profiles     = var.quota_profiles
  quota_capabilities = var.quota_capabilities
  projects = {
    for key, project in var.projects : key => {
      project_id    = module.identity.project_ids[key]
      quota_profile = project.quota_profile
    }
  }
}
