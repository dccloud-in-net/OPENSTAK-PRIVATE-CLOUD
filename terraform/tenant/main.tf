module "tenant_network" {
  source             = "../modules/tenant_network"
  region_name        = var.region_name
  project_id         = var.project_id
  execution_evidence = var.execution_evidence
  ownership          = var.ownership
  approved_profiles  = var.approved_profiles
  networks           = var.networks
  router             = var.router
}

module "security_groups" {
  source             = "../modules/security_groups"
  region_name        = var.region_name
  project_id         = var.project_id
  execution_evidence = var.execution_evidence
  ownership          = var.ownership
  security_groups    = var.security_groups
  security_rules     = var.security_rules
}
