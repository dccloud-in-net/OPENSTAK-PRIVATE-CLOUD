module "dns" {
  quota_contract     = var.optional_service_quotas.dns
  source             = "../modules/dns"
  region_name        = var.region_name
  project_id         = var.project_id
  execution_evidence = var.execution_evidence
  ownership          = var.ownership
  dns_zones          = var.dns_zones
  dns_records        = var.dns_records
  service_evidence   = { designate_verified = var.approved_profiles.designate_verified, dns_authority_verified = var.approved_profiles.dns_authority_verified }
}
