module "catalog" {
  source = "../modules/catalog"

  region_name        = var.region_name
  execution_evidence = var.execution_evidence
  ownership          = var.ownership
  capabilities       = var.capabilities
  flavors            = var.flavors
  images             = var.images
  volume_types       = var.volume_types
  volume_type_access = var.volume_type_access
}
