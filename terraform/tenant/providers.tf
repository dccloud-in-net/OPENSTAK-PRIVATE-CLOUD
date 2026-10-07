provider "openstack" {
  cloud         = var.cloud_name
  region        = var.region_name
  tenant_id     = var.project_id
  endpoint_type = "public"

  insecure       = false
  enable_logging = false
  delayed_auth   = true
}
