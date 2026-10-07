# Synthetic fixtures only. Mock providers execute plans without cloud requests.
mock_provider "openstack" {
  mock_data "openstack_identity_auth_scope_v3" {
    defaults = { project_id = "11111111111141118111111111111111", service_catalog = [
      { id = "synthetic-identity", name = "synthetic-identity", type = "identity", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://identity.example.invalid/v1" }] },
      { id = "synthetic-network", name = "synthetic-network", type = "network", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://network.example.invalid/v1" }] },
      { id = "synthetic-compute", name = "synthetic-compute", type = "compute", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://compute.example.invalid/v1" }] },
      { id = "synthetic-volumev3", name = "synthetic-volumev3", type = "volumev3", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://volumev3.example.invalid/v1" }] },
      { id = "synthetic-load-balancer", name = "synthetic-load-balancer", type = "load-balancer", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://load-balancer.example.invalid/v1" }] },
      { id = "synthetic-key-manager", name = "synthetic-key-manager", type = "key-manager", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://key-manager.example.invalid/v1" }] },
      { id = "synthetic-dns", name = "synthetic-dns", type = "dns", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://dns.example.invalid/v1" }] }
    ] }
  }
  mock_resource "openstack_networking_port_v2" {
    defaults = { all_fixed_ips = ["192.0.2.10"] }
  }
}

variables {
  cloud_name  = "synthetic-test-profile"
  region_name = "synthetic-test-region"
  project_id  = "11111111111141118111111111111111"
  review_time = "2026-01-01T00:00:00Z"
  execution_evidence = {
    approval_reference        = "synthetic-review"
    https_endpoints_verified  = true
    automation_scope_verified = true
    production                = false
    remote_state_verified     = false
  }
  ownership = {
    owner       = "synthetic-owner"
    environment = "synthetic-test"
    department  = "synthetic-department"
    application = "synthetic-application"
    cost_center = "synthetic-cost-center"
  }
  approved_profiles = {
    security                      = "synthetic-security"
    logging                       = "synthetic-logging"
    monitoring                    = "synthetic-monitoring"
    backup                        = "synthetic-backup"
    recovery                      = "synthetic-recovery"
    retention_days                = 7
    rpo_seconds                   = 3600
    rto_seconds                   = 7200
    compute_capacity_verified     = true
    quota_capacity_verified       = true
    availability_mapping_verified = true
    network_access_verified       = true
    recovery_owner_verified       = true
    octavia_verified              = false
    barbican_verified             = false
    load_balancer_tls_verified    = false
    designate_verified            = false
    dns_authority_verified        = false
  }
  image_catalog = {
    approved = {
      id      = "22222222-2222-4222-8222-222222222222", visibility = "private",
      patched = true, scan_passed = true, expires_at = "2027-01-01T00:00:00Z"
    }
  }
  flavor_catalog = {
    approved = { id = "synthetic-flavor", vcpus = 2, ram_mb = 2048, disk_gib = 0, ephemeral_gib = 0, swap_mb = 0, approved = true }
  }
  volume_type_catalog = {
    approved = {
      id                  = "33333333-3333-4333-8333-333333333333",
      encryption_verified = true, backup_policy_verified = true
    }
  }
  network_catalog = {
    application = {
      network_id = "44444444-4444-4444-8444-444444444444",
      subnet_id  = "55555555-5555-4555-8555-555555555555", cidr = "192.0.2.0/24"
    }
  }
  security_group_catalog = {
    application = "66666666-6666-4666-8666-666666666666"
  }
  instances = {
    application = {
      name            = "synthetic-instance", image_key = "approved", flavor_key = "approved",
      volume_type_key = "approved", boot_size_gib = 20,
      compute_zone    = "synthetic-compute-zone", storage_zone = "synthetic-storage-zone",
      failure_domain  = "synthetic-failure-domain", key_pair = "synthetic-existing-keypair",
      network_key     = "application", security_group_keys = ["application"], fixed_ip = "192.0.2.10"
    }
  }
  capacity_limits = { instances = 1, vcpus = 2, ram_mb = 2048, volumes = 1, volume_gib = 20 }
}

run "protected_volume_boot_and_explicit_ports" {
  command = plan
  assert {
    condition = (
      output.port_configuration["application"].project_id == var.project_id &&
      output.port_configuration["application"].port_security_enabled &&
      !output.port_configuration["application"].no_security_groups &&
      length(output.port_configuration["application"].security_group_ids) == 1 &&
      output.boot_configuration["application"].delete_on_termination == false &&
      output.boot_configuration["application"].destination_type == "volume" &&
      length(output.load_balancer_ids) == 0 &&
      length(output.dns_zone_ids) == 0
    )
    error_message = "Workloads require explicit secured ports, persistent volume boot and optional services absent by default."
  }
}

run "reject_unencrypted_volume_type" {
  command = plan
  module { source = "../modules/workload" }
  variables {
    volume_type_catalog = {
      approved = {
        id                  = "33333333-3333-4333-8333-333333333333",
        encryption_verified = false, backup_policy_verified = true
      }
    }
  }
  expect_failures = [var.volume_type_catalog]
}

run "reject_expired_image" {
  command = plan
  module { source = "../modules/workload" }
  variables {
    image_catalog = {
      approved = {
        id      = "22222222-2222-4222-8222-222222222222", visibility = "private",
        patched = true, scan_passed = true, expires_at = "2025-01-01T00:00:00Z"
      }
    }
  }
  expect_failures = [var.image_catalog]
}

run "reject_capacity_overrun" {
  command = plan
  module { source = "../modules/workload" }
  variables {
    capacity_limits = { instances = 1, vcpus = 1, ram_mb = 2048, volumes = 1, volume_gib = 20 }
  }
  expect_failures = [openstack_networking_port_v2.workload, openstack_blockstorage_volume_v3.boot]
}

run "reject_unverified_optional_octavia" {
  command = plan
  module { source = "../modules/load_balancer" }
  variables {
    service_evidence = { octavia_verified = false, barbican_verified = false, load_balancer_tls_verified = false }
    member_ports     = { application = { network_key = "application", ip_addresses = ["192.0.2.10"] } }
    quota_contract   = { review_reference = "synthetic-quota-review", project_id = "11111111111141118111111111111111", region = "synthetic-test-region", loadbalancer = 1, listener = 1, pool = 1, member = 1, health_monitor = 1 }
    load_balancers = {
      application = {
        name              = "synthetic-lb", network_key = "application", security_group_keys = ["application"],
        availability_zone = "synthetic-lb-zone", provider_name = "synthetic-provider",
        tls_container_ref = "https://secrets.example.invalid/v1/containers/77777777-7777-4777-8777-777777777777",
        backend_ca_ref    = "https://secrets.example.invalid/v1/secrets/88888888-8888-4888-8888-888888888888",
        allowed_cidrs     = ["192.0.2.0/24"], member_instance_keys = ["application"],
        member_port       = 443, connection_limit = 100, health_delay = 10,
        health_timeout    = 5, health_retries = 3, health_path = "/health"
      }
    }
  }
  expect_failures = [var.load_balancers]
}

run "reject_unverified_optional_designate" {
  command = plan
  module { source = "../modules/dns" }
  variables {
    service_evidence = { designate_verified = false, dns_authority_verified = false }
    quota_contract   = { review_reference = "synthetic-quota-review", project_id = "11111111111141118111111111111111", region = "synthetic-test-region", zones = 1, zone_recordsets = 10, zone_records = 20, recordset_records = 4, reserved_recordsets_per_zone = 2, reserved_records_per_zone = 2 }
    dns_zones = {
      application = { name = "synthetic.example.invalid.", email = "owner@example.invalid", ttl = 300 }
    }
  }
  expect_failures = [var.dns_zones]
}

run "reject_single_domain_ha" {
  command = plan
  module { source = "../modules/workload" }
  variables {
    require_high_availability = true
    server_group_name         = "synthetic-anti-affinity"
  }
  expect_failures = [var.require_high_availability]
}

run "reject_outside_fixed_address" {
  command = plan
  module { source = "../modules/workload" }
  variables {
    instances = {
      application = {
        name            = "synthetic-instance", image_key = "approved", flavor_key = "approved",
        volume_type_key = "approved", boot_size_gib = 20,
        compute_zone    = "synthetic-compute-zone", storage_zone = "synthetic-storage-zone",
        failure_domain  = "synthetic-failure-domain", key_pair = "synthetic-existing-keypair",
        network_key     = "application", security_group_keys = ["application"], fixed_ip = "198.51.100.10"
      }
    }
  }
  expect_failures = [openstack_networking_port_v2.workload]
}

run "reject_public_image" {
  command = plan
  module { source = "../modules/workload" }
  variables {
    image_catalog = {
      approved = {
        id      = "22222222-2222-4222-8222-222222222222", visibility = "public",
        patched = true, scan_passed = true, expires_at = "2027-01-01T00:00:00Z"
      }
    }
  }
  expect_failures = [var.image_catalog]
}






run "reject_authenticated_project_mismatch" {
  command = plan
  module { source = "../modules/workload" }
  override_data {
    target = data.openstack_identity_auth_scope_v3.project
    values = { project_id = "99999999999949998999999999999999", service_catalog = [
      { id = "synthetic-identity", name = "synthetic-identity", type = "identity", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://identity.example.invalid/v1" }] },
      { id = "synthetic-network", name = "synthetic-network", type = "network", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://network.example.invalid/v1" }] },
      { id = "synthetic-compute", name = "synthetic-compute", type = "compute", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://compute.example.invalid/v1" }] },
      { id = "synthetic-volumev3", name = "synthetic-volumev3", type = "volumev3", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://volumev3.example.invalid/v1" }] },
      { id = "synthetic-load-balancer", name = "synthetic-load-balancer", type = "load-balancer", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://load-balancer.example.invalid/v1" }] },
      { id = "synthetic-key-manager", name = "synthetic-key-manager", type = "key-manager", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://key-manager.example.invalid/v1" }] },
      { id = "synthetic-dns", name = "synthetic-dns", type = "dns", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://dns.example.invalid/v1" }] }
    ] }
  }
  expect_failures = [data.openstack_identity_auth_scope_v3.project]
}

run "reject_http_service_catalog" {
  command = plan
  module { source = "../modules/workload" }
  override_data {
    target = data.openstack_identity_auth_scope_v3.project
    values = { project_id = "11111111111141118111111111111111", service_catalog = [
      { id = "synthetic-identity", name = "synthetic-identity", type = "identity", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://identity.example.invalid/v1" }] },
      { id = "synthetic-network", name = "synthetic-network", type = "network", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "http://network.example.invalid/v1" }] },
      { id = "synthetic-compute", name = "synthetic-compute", type = "compute", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://compute.example.invalid/v1" }] },
      { id = "synthetic-volumev3", name = "synthetic-volumev3", type = "volumev3", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://volumev3.example.invalid/v1" }] },
      { id = "synthetic-load-balancer", name = "synthetic-load-balancer", type = "load-balancer", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://load-balancer.example.invalid/v1" }] },
      { id = "synthetic-key-manager", name = "synthetic-key-manager", type = "key-manager", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://key-manager.example.invalid/v1" }] },
      { id = "synthetic-dns", name = "synthetic-dns", type = "dns", endpoints = [{ id = "synthetic-endpoint", interface = "public", region = "synthetic-test-region", region_id = "synthetic-test-region", url = "https://dns.example.invalid/v1" }] }
    ] }
  }
  expect_failures = [data.openstack_identity_auth_scope_v3.project]
}

run "reject_plaintext_ephemeral_flavor" {
  command = plan
  module { source = "../modules/workload" }
  variables { flavor_catalog = { approved = merge(var.flavor_catalog.approved, { ephemeral_gib = 1 }) } }
  expect_failures = [var.flavor_catalog]
}
run "reject_plaintext_swap_flavor" {
  command = plan
  module { source = "../modules/workload" }
  variables { flavor_catalog = { approved = merge(var.flavor_catalog.approved, { swap_mb = 512 }) } }
  expect_failures = [var.flavor_catalog]
}
run "compact_project_identifier_integration" {
  command = plan
  assert {
    condition     = output.project_id == "11111111111141118111111111111111" && output.port_configuration["application"].project_id == output.project_id
    error_message = "Workload roots must accept verified compact Keystone project identifiers."
  }
}

run "optional_https_and_owned_dns_integration" {
  command = plan
  variables {
    approved_profiles = merge(var.approved_profiles, { octavia_verified = true, barbican_verified = true, load_balancer_tls_verified = true, designate_verified = true, dns_authority_verified = true })
    load_balancers = {
      application = { name = "synthetic-lb", network_key = "application", security_group_keys = ["application"], availability_zone = "synthetic-lb-zone", provider_name = "synthetic-provider", tls_container_ref = "https://secrets.example.invalid/v1/secrets/77777777-7777-4777-8777-777777777777", backend_ca_ref = "https://secrets.example.invalid/v1/secrets/88888888-8888-4888-8888-888888888888", allowed_cidrs = ["192.0.2.0/24"], member_instance_keys = ["application"], member_port = 443, connection_limit = 100, health_delay = 10, health_timeout = 5, health_retries = 3, health_path = "/health" }
    }
    dns_zones               = { application = { name = "synthetic.example.invalid.", email = "owner@example.invalid", ttl = 300 } }
    dns_records             = { application = { zone_key = "application", name = "app.synthetic.example.invalid.", type = "A", ttl = 300, records = ["192.0.2.10"] } }
    optional_service_quotas = { load_balancing = { review_reference = "synthetic-quota-review", project_id = "11111111111141118111111111111111", region = "synthetic-test-region", loadbalancer = 1, listener = 1, pool = 1, member = 1, health_monitor = 1 }, dns = { review_reference = "synthetic-quota-review", project_id = "11111111111141118111111111111111", region = "synthetic-test-region", zones = 1, zone_recordsets = 10, zone_records = 20, recordset_records = 4, reserved_recordsets_per_zone = 2, reserved_records_per_zone = 2 } }
  }
  assert {
    condition     = length(output.load_balancer_ids) == 1 && length(output.dns_zone_ids) == 1 && module.load_balancer.listener_configuration["application"].protocol == "TERMINATED_HTTPS"
    error_message = "Explicitly verified optional services must wire HTTPS and owned DNS with finite quota contracts."
  }
}

run "reject_tls_reference_userinfo" {
  command = plan
  module { source = "../modules/load_balancer" }
  variables {
    service_evidence = { octavia_verified = true, barbican_verified = true, load_balancer_tls_verified = true }
    member_ports     = { application = { network_key = "application", ip_addresses = ["192.0.2.10"] } }
    quota_contract   = { review_reference = "synthetic-quota-review", project_id = "11111111111141118111111111111111", region = "synthetic-test-region", loadbalancer = 1, listener = 1, pool = 1, member = 1, health_monitor = 1 }
    load_balancers = {
      application = { name = "synthetic-lb", network_key = "application", security_group_keys = ["application"], availability_zone = "synthetic-lb-zone", provider_name = "synthetic-provider", tls_container_ref = "https://user:secret@secrets.example.invalid/v1/containers/77777777-7777-4777-8777-777777777777", backend_ca_ref = "https://secrets.example.invalid/v1/secrets/88888888-8888-4888-8888-888888888888", allowed_cidrs = ["192.0.2.0/24"], member_instance_keys = ["application"], member_port = 443, connection_limit = 100, health_delay = 10, health_timeout = 5, health_retries = 3, health_path = "/health" }
    }
  }
  expect_failures = [var.load_balancers]
}

run "reject_tls_reference_query_secret" {
  command = plan
  module { source = "../modules/load_balancer" }
  variables {
    service_evidence = { octavia_verified = true, barbican_verified = true, load_balancer_tls_verified = true }
    member_ports     = { application = { network_key = "application", ip_addresses = ["192.0.2.10"] } }
    quota_contract   = { review_reference = "synthetic-quota-review", project_id = "11111111111141118111111111111111", region = "synthetic-test-region", loadbalancer = 1, listener = 1, pool = 1, member = 1, health_monitor = 1 }
    load_balancers = {
      application = { name = "synthetic-lb", network_key = "application", security_group_keys = ["application"], availability_zone = "synthetic-lb-zone", provider_name = "synthetic-provider", tls_container_ref = "https://secrets.example.invalid/v1/containers/77777777-7777-4777-8777-777777777777?token=secret", backend_ca_ref = "https://secrets.example.invalid/v1/secrets/88888888-8888-4888-8888-888888888888", allowed_cidrs = ["192.0.2.0/24"], member_instance_keys = ["application"], member_port = 443, connection_limit = 100, health_delay = 10, health_timeout = 5, health_retries = 3, health_path = "/health" }
    }
  }
  expect_failures = [var.load_balancers]
}

run "reject_missing_optional_quota_contract" {
  command = plan
  module { source = "../modules/load_balancer" }
  variables {
    service_evidence = { octavia_verified = true, barbican_verified = true, load_balancer_tls_verified = true }
    member_ports     = { application = { network_key = "application", ip_addresses = ["192.0.2.10"] } }
    load_balancers = {
      application = { name = "synthetic-lb", network_key = "application", security_group_keys = ["application"], availability_zone = "synthetic-lb-zone", provider_name = "synthetic-provider", tls_container_ref = "https://secrets.example.invalid/v1/containers/77777777-7777-4777-8777-777777777777", backend_ca_ref = "https://secrets.example.invalid/v1/secrets/88888888-8888-4888-8888-888888888888", allowed_cidrs = ["192.0.2.0/24"], member_instance_keys = ["application"], member_port = 443, connection_limit = 100, health_delay = 10, health_timeout = 5, health_retries = 3, health_path = "/health" }
    }
  }
  expect_failures = [var.quota_contract]
}

run "reject_optional_dns_capacity_overrun" {
  command = plan
  module { source = "../modules/dns" }
  variables {
    service_evidence = { designate_verified = true, dns_authority_verified = true }
    dns_zones        = { application = { name = "synthetic.example.invalid.", email = "owner@example.invalid", ttl = 300 } }
    quota_contract   = { review_reference = "synthetic-quota-review", project_id = "11111111111141118111111111111111", region = "synthetic-test-region", zones = 0, zone_recordsets = 10, zone_records = 20, recordset_records = 4, reserved_recordsets_per_zone = 2, reserved_records_per_zone = 2 }
  }
  expect_failures = [var.quota_contract]
}

run "reject_ca_container_wrong_kind" {
  command = plan
  module { source = "../modules/load_balancer" }
  variables {
    service_evidence = { octavia_verified = true, barbican_verified = true, load_balancer_tls_verified = true }
    member_ports     = { application = { network_key = "application", ip_addresses = ["192.0.2.10"] } }
    quota_contract   = { review_reference = "synthetic-quota-review", project_id = "11111111111141118111111111111111", region = "synthetic-test-region", loadbalancer = 1, listener = 1, pool = 1, member = 1, health_monitor = 1 }
    load_balancers   = { application = { name = "synthetic-lb", network_key = "application", security_group_keys = ["application"], availability_zone = "synthetic-lb-zone", provider_name = "synthetic-provider", tls_container_ref = "https://secrets.example.invalid/v1/secrets/77777777-7777-4777-8777-777777777777", backend_ca_ref = "https://secrets.example.invalid/v1/containers/88888888-8888-4888-8888-888888888888", allowed_cidrs = ["192.0.2.0/24"], member_instance_keys = ["application"], member_port = 443, connection_limit = 100, health_delay = 10, health_timeout = 5, health_retries = 3, health_path = "/health" } }
  }
  expect_failures = [var.load_balancers]
}
