provider "openstack" {
  cloud         = var.cloud_name
  region        = var.region_name
  endpoint_type = "public"

  insecure       = false
  enable_logging = false
  delayed_auth   = true
}
