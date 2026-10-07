locals {
  ownership_metadata = merge(var.ownership == null ? {} : {
    for key, value in var.ownership : "foundation:${key}" => value
    }, {
    "foundation:execution_approval_ref" = var.execution_evidence.approval_reference
  })
  flavor_access = merge({}, [for key, flavor in var.flavors : {
    for project_id in flavor.project_ids : "${key}/${project_id}" => {
      flavor_key = key
      project_id = project_id
    }
  }]...)
}
