output "quota_limits" {
  description = "Managed finite regional limits for quota-owner plan review."
  value = { for key, project in var.projects : key => {
    project_id = project.project_id
    region     = var.region_name
    compute = {
      instances            = openstack_compute_quotaset_v2.projects[key].instances
      cores                = openstack_compute_quotaset_v2.projects[key].cores
      ram                  = openstack_compute_quotaset_v2.projects[key].ram
      metadata_items       = openstack_compute_quotaset_v2.projects[key].metadata_items
      key_pairs            = openstack_compute_quotaset_v2.projects[key].key_pairs
      server_groups        = openstack_compute_quotaset_v2.projects[key].server_groups
      server_group_members = openstack_compute_quotaset_v2.projects[key].server_group_members
    }
    network = {
      floatingip          = openstack_networking_quota_v2.projects[key].floatingip
      network             = openstack_networking_quota_v2.projects[key].network
      port                = openstack_networking_quota_v2.projects[key].port
      rbac_policy         = openstack_networking_quota_v2.projects[key].rbac_policy
      router              = openstack_networking_quota_v2.projects[key].router
      security_group      = openstack_networking_quota_v2.projects[key].security_group
      security_group_rule = openstack_networking_quota_v2.projects[key].security_group_rule
      subnet              = openstack_networking_quota_v2.projects[key].subnet
      subnetpool          = openstack_networking_quota_v2.projects[key].subnetpool
    }
    storage = {
      volumes              = openstack_blockstorage_quotaset_v3.projects[key].volumes
      snapshots            = openstack_blockstorage_quotaset_v3.projects[key].snapshots
      gigabytes            = openstack_blockstorage_quotaset_v3.projects[key].gigabytes
      backups              = openstack_blockstorage_quotaset_v3.projects[key].backups
      backup_gigabytes     = openstack_blockstorage_quotaset_v3.projects[key].backup_gigabytes
      per_volume_gigabytes = openstack_blockstorage_quotaset_v3.projects[key].per_volume_gigabytes
      groups               = openstack_blockstorage_quotaset_v3.projects[key].groups
    }
  } }
}

output "load_balancing_quota_limits" {
  description = "Explicit finite Octavia quota contract; an empty map establishes no optional service support."
  value = { for key, quota in openstack_lb_quota_v2.projects : key => {
    project_id     = quota.project_id
    region         = quota.region
    health_monitor = quota.health_monitor
    l7_policy      = quota.l7_policy
    l7_rule        = quota.l7_rule
    listener       = quota.listener
    loadbalancer   = quota.loadbalancer
    member         = quota.member
    pool           = quota.pool
  } }
}

output "dns_quota_limits" {
  description = "Explicit finite Designate quota contract; an empty map establishes no optional service support."
  value = { for key, quota in openstack_dns_quota_v2.projects : key => {
    project_id        = quota.project_id
    region            = quota.region
    api_export_size   = quota.api_export_size
    recordset_records = quota.recordset_records
    zone_records      = quota.zone_records
    zone_recordsets   = quota.zone_recordsets
    zones             = quota.zones
  } }
}
