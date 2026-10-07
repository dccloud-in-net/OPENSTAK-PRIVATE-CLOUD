locals {
  required_service_types = [["identity"], ["load-balancer"], ["key-manager"]]
}

data "openstack_identity_auth_scope_v3" "project" {
  count        = length(var.load_balancers) > 0 ? 1 : 0
  name         = "approved-project-scope"
  region       = var.region_name
  set_token_id = false
  lifecycle {
    postcondition {
      condition     = self.project_id == var.project_id
      error_message = "The authenticated token project does not match the approved project identifier."
    }
    postcondition {
      condition = alltrue([
        for types in local.required_service_types :
        length(flatten([for service in self.service_catalog : [for endpoint in service.endpoints : endpoint.url if contains(types, service.type) && endpoint.interface == "public" && (contains(types, "identity") || endpoint.region == var.region_name || endpoint.region_id == var.region_name)]])) > 0 &&
        alltrue(flatten([for service in self.service_catalog : [for endpoint in service.endpoints : can(regex("^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[^?#@ ]*)?$", endpoint.url)) if contains(types, service.type) && endpoint.interface == "public" && (contains(types, "identity") || endpoint.region == var.region_name || endpoint.region_id == var.region_name)]]))
      ])
      error_message = "Required public service endpoints must be present in the selected region and use approved HTTPS URLs without embedded credentials."
    }
  }
}
