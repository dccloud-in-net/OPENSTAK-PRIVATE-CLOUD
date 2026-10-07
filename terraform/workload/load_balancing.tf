module "load_balancer" {
  source                 = "../modules/load_balancer"
  region_name            = var.region_name
  project_id             = var.project_id
  execution_evidence     = var.execution_evidence
  ownership              = var.ownership
  network_catalog        = var.network_catalog
  security_group_catalog = var.security_group_catalog
  load_balancers         = var.load_balancers
  member_ports           = module.workload.port_addresses
  quota_contract         = var.optional_service_quotas.load_balancing
  service_evidence       = { octavia_verified = var.approved_profiles.octavia_verified, barbican_verified = var.approved_profiles.barbican_verified, load_balancer_tls_verified = var.approved_profiles.load_balancer_tls_verified }
}
