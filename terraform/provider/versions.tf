terraform {
  required_version = "~> 1.14.3"

  required_providers {
    openstack = {
      source  = "registry.terraform.io/terraform-provider-openstack/openstack"
      version = "= 3.4.0"
    }
  }
}
