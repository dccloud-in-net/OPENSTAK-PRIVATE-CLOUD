resource "openstack_compute_quotaset_v2" "projects" {
  for_each = var.projects

  project_id           = each.value.project_id
  region               = var.region_name
  instances            = try(var.quota_profiles[each.value.quota_profile].compute.instances, 0)
  cores                = try(var.quota_profiles[each.value.quota_profile].compute.cores, 0)
  ram                  = try(var.quota_profiles[each.value.quota_profile].compute.ram, 0)
  metadata_items       = try(var.quota_profiles[each.value.quota_profile].compute.metadata_items, 0)
  key_pairs            = try(var.quota_profiles[each.value.quota_profile].compute.key_pairs, 0)
  server_groups        = try(var.quota_profiles[each.value.quota_profile].compute.server_groups, 0)
  server_group_members = try(var.quota_profiles[each.value.quota_profile].compute.server_group_members, 0)

  fixed_ips                   = try(var.quota_profiles[each.value.quota_profile].compute.legacy.fixed_ips, null)
  floating_ips                = try(var.quota_profiles[each.value.quota_profile].compute.legacy.floating_ips, null)
  injected_file_content_bytes = try(var.quota_profiles[each.value.quota_profile].compute.legacy.injected_file_content_bytes, null)
  injected_file_path_bytes    = try(var.quota_profiles[each.value.quota_profile].compute.legacy.injected_file_path_bytes, null)
  injected_files              = try(var.quota_profiles[each.value.quota_profile].compute.legacy.injected_files, null)
  security_group_rules        = try(var.quota_profiles[each.value.quota_profile].compute.legacy.security_group_rules, null)
  security_groups             = try(var.quota_profiles[each.value.quota_profile].compute.legacy.security_groups, null)

  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = var.execution_evidence.https_endpoints_verified && var.execution_evidence.automation_scope_verified
      error_message = "Verified HTTPS and the approved quota administration scope are required."
    }
  }
}

resource "openstack_networking_quota_v2" "projects" {
  for_each = var.projects

  project_id          = each.value.project_id
  region              = var.region_name
  floatingip          = try(var.quota_profiles[each.value.quota_profile].network.floatingip, 0)
  network             = try(var.quota_profiles[each.value.quota_profile].network.network, 0)
  port                = try(var.quota_profiles[each.value.quota_profile].network.port, 0)
  rbac_policy         = try(var.quota_profiles[each.value.quota_profile].network.rbac_policy, 0)
  router              = try(var.quota_profiles[each.value.quota_profile].network.router, 0)
  security_group      = try(var.quota_profiles[each.value.quota_profile].network.security_group, 0)
  security_group_rule = try(var.quota_profiles[each.value.quota_profile].network.security_group_rule, 0)
  subnet              = try(var.quota_profiles[each.value.quota_profile].network.subnet, 0)
  subnetpool          = try(var.quota_profiles[each.value.quota_profile].network.subnetpool, 0)

  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = var.execution_evidence.https_endpoints_verified && var.execution_evidence.automation_scope_verified
      error_message = "Verified HTTPS and the approved quota administration scope are required."
    }
  }
}

resource "openstack_blockstorage_quotaset_v3" "projects" {
  for_each = var.projects

  project_id           = each.value.project_id
  region               = var.region_name
  volumes              = try(var.quota_profiles[each.value.quota_profile].storage.volumes, 0)
  snapshots            = try(var.quota_profiles[each.value.quota_profile].storage.snapshots, 0)
  gigabytes            = try(var.quota_profiles[each.value.quota_profile].storage.gigabytes, 0)
  backups              = try(var.quota_profiles[each.value.quota_profile].storage.backups, 0)
  backup_gigabytes     = try(var.quota_profiles[each.value.quota_profile].storage.backup_gigabytes, 0)
  per_volume_gigabytes = try(var.quota_profiles[each.value.quota_profile].storage.per_volume_gigabytes, 0)
  groups               = try(var.quota_profiles[each.value.quota_profile].storage.groups, 0)

  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = var.execution_evidence.https_endpoints_verified && var.execution_evidence.automation_scope_verified
      error_message = "Verified HTTPS and the approved quota administration scope are required."
    }
  }
}

resource "openstack_lb_quota_v2" "projects" {
  for_each = {
    for key, project in var.projects : key => project
    if try(var.quota_profiles[project.quota_profile].load_balancing, null) != null
  }

  project_id     = each.value.project_id
  region         = var.region_name
  health_monitor = var.quota_profiles[each.value.quota_profile].load_balancing.health_monitor
  l7_policy      = var.quota_profiles[each.value.quota_profile].load_balancing.l7_policy
  l7_rule        = var.quota_profiles[each.value.quota_profile].load_balancing.l7_rule
  listener       = var.quota_profiles[each.value.quota_profile].load_balancing.listener
  loadbalancer   = var.quota_profiles[each.value.quota_profile].load_balancing.loadbalancer
  member         = var.quota_profiles[each.value.quota_profile].load_balancing.member
  pool           = var.quota_profiles[each.value.quota_profile].load_balancing.pool

  lifecycle {
    prevent_destroy = true
  }
}

resource "openstack_dns_quota_v2" "projects" {
  for_each = {
    for key, project in var.projects : key => project
    if try(var.quota_profiles[project.quota_profile].dns, null) != null
  }

  project_id        = each.value.project_id
  region            = var.region_name
  api_export_size   = var.quota_profiles[each.value.quota_profile].dns.api_export_size
  recordset_records = var.quota_profiles[each.value.quota_profile].dns.recordset_records
  zone_records      = var.quota_profiles[each.value.quota_profile].dns.zone_records
  zone_recordsets   = var.quota_profiles[each.value.quota_profile].dns.zone_recordsets
  zones             = var.quota_profiles[each.value.quota_profile].dns.zones

  lifecycle {
    prevent_destroy = true
  }
}
