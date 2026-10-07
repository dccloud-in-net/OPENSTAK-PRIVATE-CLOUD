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
}

variables {
  cloud_name  = "synthetic-test-profile"
  region_name = "synthetic-test-region"
  project_id  = "11111111111141118111111111111111"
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
    network                        = "synthetic-network-profile"
    security                       = "synthetic-security-profile"
    routing                        = "synthetic-routing-profile"
    logging                        = "synthetic-logging-profile"
    monitoring                     = "synthetic-monitoring-profile"
    quota_capacity_verified        = true
    address_ranges_reserved        = true
    network_mtu_verified           = true
    project_isolation_verified     = true
    external_connectivity_verified = false
  }
  networks = {
    application = {
      name             = "synthetic-network"
      subnet_name      = "synthetic-subnet"
      cidr             = "192.0.2.0/24"
      mtu              = 1442
      enable_dhcp      = true
      gateway_ip       = "192.0.2.1"
      dns_nameservers  = ["192.0.2.53"]
      allocation_pools = [{ start = "192.0.2.10", end = "192.0.2.50" }]
    }
  }
  security_groups = {
    application = { name = "synthetic-security-group", description = "Synthetic deny by default group" }
  }
  security_rules = {
    dns = {
      group_key        = "application"
      description      = "Synthetic DNS egress"
      direction        = "egress"
      protocol         = "udp"
      port_range_min   = 53
      port_range_max   = 53
      remote_ip_prefix = "192.0.2.53/32"
    }
  }
}

run "private_network_and_allowlist" {
  command = plan
  assert {
    condition = (
      output.network_configuration["application"].project_id == var.project_id &&
      !output.network_configuration["application"].shared &&
      !output.network_configuration["application"].external &&
      output.network_configuration["application"].port_security_enabled &&
      output.security_group_configuration["application"].delete_default_rules &&
      output.router_id == null
    )
    error_message = "Project networks must remain private, protected and isolated without implicit routing/default rules."
  }
}

run "reject_unrestricted_egress" {
  command = plan
  module { source = "../modules/security_groups" }
  variables {
    security_rules = {
      unsafe = {
        group_key        = "application"
        description      = "Synthetic unsafe traffic"
        direction        = "egress"
        protocol         = "tcp"
        port_range_min   = 1
        port_range_max   = 65535
        remote_ip_prefix = "0.0.0.0/0"
      }
    }
  }
  expect_failures = [var.security_rules]
}

run "reject_outside_allocation_pool" {
  command = plan
  module { source = "../modules/tenant_network" }
  variables {
    networks = {
      application = {
        name             = "synthetic-network"
        subnet_name      = "synthetic-subnet"
        cidr             = "192.0.2.0/24"
        mtu              = 1442
        enable_dhcp      = true
        gateway_ip       = "192.0.2.1"
        dns_nameservers  = []
        allocation_pools = [{ start = "198.51.100.10", end = "198.51.100.20" }]
      }
    }
  }
  expect_failures = [openstack_networking_subnet_v2.tenant]
}

run "reject_overlapping_subnets" {
  command = plan
  module { source = "../modules/tenant_network" }
  variables {
    networks = {
      first = {
        name             = "synthetic-first", subnet_name = "synthetic-first-subnet", cidr = "192.0.2.0/24", mtu = 1442,
        enable_dhcp      = true, gateway_ip = null, dns_nameservers = [],
        allocation_pools = [{ start = "192.0.2.10", end = "192.0.2.20" }]
      }
      second = {
        name             = "synthetic-second", subnet_name = "synthetic-second-subnet", cidr = "192.0.2.0/25", mtu = 1442,
        enable_dhcp      = true, gateway_ip = null, dns_nameservers = [],
        allocation_pools = [{ start = "192.0.2.30", end = "192.0.2.40" }]
      }
    }
  }
  expect_failures = [openstack_networking_network_v2.tenant]
}

run "reject_unverified_external_router" {
  command = plan
  module { source = "../modules/tenant_network" }
  variables {
    router = {
      name                = "synthetic-router"
      external_network_id = "22222222-2222-4222-8222-222222222222"
      enable_snat         = true
      subnet_keys         = ["application"]
    }
  }
  expect_failures = [var.router]
}

run "reject_production_local_state" {
  command = plan
  module { source = "../modules/tenant_network" }
  variables {
    execution_evidence = {
      approval_reference        = "synthetic-review"
      https_endpoints_verified  = true
      automation_scope_verified = true
      production                = true
      remote_state_verified     = false
    }
  }
  expect_failures = [var.execution_evidence]
}






run "reject_authenticated_project_mismatch" {
  command = plan
  module { source = "../modules/tenant_network" }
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
  module { source = "../modules/tenant_network" }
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

run "reject_router_subnet_without_gateway" {
  command = plan
  module { source = "../modules/tenant_network" }
  variables {
    approved_profiles = merge(var.approved_profiles, { external_connectivity_verified = true })
    networks          = { application = merge(var.networks.application, { gateway_ip = null }) }
    router            = { name = "synthetic-router", external_network_id = "22222222-2222-4222-8222-222222222222", enable_snat = true, subnet_keys = ["application"] }
  }
  expect_failures = [var.router]
}
run "compact_project_identifier_integration" {
  command = plan
  assert {
    condition     = output.project_id == "11111111111141118111111111111111" && output.network_configuration["application"].project_id == output.project_id
    error_message = "Tenant roots must accept verified compact Keystone project identifiers."
  }
}
