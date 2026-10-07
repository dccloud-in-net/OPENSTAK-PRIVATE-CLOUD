# All names and identifiers in this file are synthetic, provider-mocked fixtures.
mock_provider "openstack" {}

variables {
  cloud_name  = "mock_identity"
  region_name = "mock_region"
  execution_evidence = {
    approval_reference        = "fixture_request"
    https_endpoints_verified  = true
    automation_scope_verified = true
    production                = false
    remote_state_verified     = false
  }
  approved_domains = { organization = "fixture_domain_id" }
  approved_profiles = {
    environments = ["fixture_development"]
    networks     = ["fixture_private"]
    security     = ["fixture_restricted"]
    logging      = ["fixture_logging"]
    monitoring   = ["fixture_monitoring"]
    backup       = ["fixture_backup"]
  }
  quota_profiles = {
    finite = {
      approval_reference = "fixture_quota_review"
      compute = {
        instances = 2, cores = 4, ram = 8192, metadata_items = 16,
        key_pairs = 2, server_groups = 1, server_group_members = 2
      }
      network = {
        floatingip     = 0, network = 2, port = 10, rbac_policy = 0, router = 0,
        security_group = 3, security_group_rule = 12, subnet = 2, subnetpool = 0
      }
      storage = {
        volumes          = 2, snapshots = 2, gigabytes = 40, backups = 2,
        backup_gigabytes = 40, per_volume_gigabytes = 20, groups = 0
      }
    }
  }
  projects = {
    application = {
      name               = "fixture_application"
      description        = "Synthetic application project"
      domain_key         = "organization"
      quota_profile      = "finite"
      approval_reference = "fixture_project_review"
      ownership = {
        owner       = "fixture_owner", environment = "fixture_development",
        department  = "fixture_department", application = "fixture_application",
        cost_center = "fixture_cost_center"
      }
      profiles = {
        network = "fixture_private", security = "fixture_restricted",
        logging = "fixture_logging", monitoring = "fixture_monitoring",
        backup  = "fixture_backup"
      }
    }
  }
  approved_users = {
    operator = {
      id                 = "fixture_user_id", domain_key = "organization",
      approval_reference = "fixture_membership_review"
    }
  }
  groups = {
    readers = {
      name               = "fixture_readers", description = "Synthetic reader group",
      domain_key         = "organization", member_user_keys = ["operator"],
      approval_reference = "fixture_group_review"
    }
  }
  approved_roles = {
    reader = {
      id                      = "fixture_reader_role_id", name = "reader", project_only = true,
      grants_admin_privileges = false, service_policy_review = "fixture_policy_review"
    }
  }
  group_grants = {
    application_readers = {
      project_key        = "application", group_key = "readers", role_key = "reader",
      approval_reference = "fixture_grant_review"
    }
  }
}

run "governed_project" {
  command = plan

  assert {
    condition = (
      module.identity.project_contracts["application"].domain_id == "fixture_domain_id" &&
      !module.identity.project_contracts["application"].is_domain &&
      contains(module.identity.project_contracts["application"].tags, "owner:fixture_owner") &&
      contains(module.identity.project_contracts["application"].tags, "security_profile:fixture_restricted")
    )
    error_message = "Project domain, ownership or approved profile metadata was lost."
  }

  assert {
    condition = (
      module.quotas.quota_limits["application"].compute.instances == 2 &&
      module.quotas.quota_limits["application"].network.floatingip == 0 &&
      module.quotas.quota_limits["application"].storage.per_volume_gigabytes == 20 &&
      length(module.quotas.load_balancing_quota_limits) == 0 &&
      length(module.quotas.dns_quota_limits) == 0
    )
    error_message = "The reviewed finite profile must control core quotas without making optional services prerequisites."
  }

  assert {
    condition = (
      module.identity.project_group_grants["application_readers"].role_id == "fixture_reader_role_id" &&
      module.identity.project_group_grants["application_readers"].domain_id == null &&
      module.identity.project_group_grants["application_readers"].user_id == null &&
      module.identity.group_memberships["readers/operator"].user_id == "fixture_user_id"
    )
    error_message = "Human access must use approved group membership and project-only existing roles."
  }
}

run "empty_factory" {
  command = plan

  variables {
    projects     = {}
    groups       = {}
    group_grants = {}
  }

  assert {
    condition     = length(output.project_ids) == 0 && length(output.group_ids) == 0 && length(output.created_domain_ids) == 0
    error_message = "No approved requests must create no identity resources."
  }
}

run "explicit_new_domain" {
  command = plan

  variables {
    domains = {
      delegated = {
        name               = "fixture_delegated", description = "Synthetic delegated identity boundary",
        approval_reference = "fixture_domain_review"
      }
    }
  }

  assert {
    condition     = module.identity.domain_contracts["delegated"].is_domain && length(output.created_domain_ids) == 1
    error_message = "An explicitly approved domain request must use the Keystone domain boundary."
  }
}

run "reject_unlimited_quota" {
  command = plan

  module {
    source = "../modules/quotas"
  }

  variables {
    projects = { application = { project_id = "fixture_project_id", quota_profile = "finite" } }
    quota_profiles = {
      finite = merge(var.quota_profiles.finite, {
        compute = merge(var.quota_profiles.finite.compute, { instances = -1 })
      })
    }
  }

  expect_failures = [var.quota_profiles]
}

run "reject_fractional_quota" {
  command = plan

  module {
    source = "../modules/quotas"
  }

  variables {
    projects = { application = { project_id = "fixture_project_id", quota_profile = "finite" } }
    quota_profiles = {
      finite = merge(var.quota_profiles.finite, {
        storage = merge(var.quota_profiles.finite.storage, { volumes = 0.5 })
      })
    }
  }

  expect_failures = [var.quota_profiles]
}

run "reject_administrative_role" {
  command = plan

  module {
    source = "../modules/identity"
  }

  variables {
    approved_quota_profiles = ["finite"]
    approved_roles = {
      reader = merge(var.approved_roles.reader, { name = "admin", grants_admin_privileges = true })
    }
  }

  expect_failures = [var.approved_roles]
}

run "reject_unknown_profile" {
  command = plan

  module {
    source = "../modules/identity"
  }

  variables {
    approved_quota_profiles = ["finite"]
    projects = {
      application = merge(var.projects.application, {
        profiles = merge(var.projects.application.profiles, { security = "unreviewed_security" })
      })
    }
  }

  expect_failures = [var.projects]
}

run "reject_cross_domain_membership" {
  command = plan

  module {
    source = "../modules/identity"
  }

  variables {
    approved_quota_profiles = ["finite"]
    approved_domains        = { organization = "fixture_domain_id", unrelated = "fixture_unrelated_domain_id" }
    approved_users = {
      operator = merge(var.approved_users.operator, { domain_key = "unrelated" })
    }
  }

  expect_failures = [var.groups]
}

run "reject_production_local_state" {
  command = plan

  module {
    source = "../modules/identity"
  }

  variables {
    approved_quota_profiles = ["finite"]
    execution_evidence = {
      approval_reference        = "fixture_production_review", https_endpoints_verified = true,
      automation_scope_verified = true, production = true, remote_state_verified = false
    }
  }

  expect_failures = [var.execution_evidence]
}

run "reject_unverified_https" {
  command = plan

  module {
    source = "../modules/identity"
  }

  variables {
    approved_quota_profiles = ["finite"]
    execution_evidence = {
      approval_reference        = "fixture_request", https_endpoints_verified = false,
      automation_scope_verified = true, production = false, remote_state_verified = false
    }
  }

  expect_failures = [var.execution_evidence]
}

run "reject_malformed_ownership" {
  command = plan

  module {
    source = "../modules/identity"
  }

  variables {
    approved_quota_profiles = ["finite"]
    projects = {
      application = merge(var.projects.application, {
        ownership = merge(var.projects.application.ownership, { owner = "fixture\nowner" })
      })
    }
  }

  expect_failures = [var.projects]
}

run "reject_duplicate_role_ownership" {
  command = plan

  module {
    source = "../modules/identity"
  }

  variables {
    approved_quota_profiles = ["finite"]
    approved_roles          = merge(var.approved_roles, { another_reader = var.approved_roles.reader })
  }

  expect_failures = [var.approved_roles]
}

run "reject_duplicate_user_ownership" {
  command = plan

  module {
    source = "../modules/identity"
  }

  variables {
    approved_quota_profiles = ["finite"]
    approved_users          = merge(var.approved_users, { another_operator = var.approved_users.operator })
  }

  expect_failures = [var.approved_users]
}

run "finite_optional_quotas" {
  command = plan

  variables {
    quota_capabilities = {
      octavia_verified       = true, designate_verified = true,
      verification_reference = "fixture_optional_quota_review"
    }
    quota_profiles = {
      finite = merge(var.quota_profiles.finite, {
        load_balancing = {
          health_monitor = 1, l7_policy = 0, l7_rule = 0,
          listener       = 1, loadbalancer = 1, member = 2, pool = 1
        }
        dns = {
          api_export_size = 100, recordset_records = 2,
          zone_records    = 10, zone_recordsets = 5, zones = 1
        }
      })
    }
  }

  assert {
    condition = (
      module.quotas.load_balancing_quota_limits["application"].member == 2 &&
      module.quotas.dns_quota_limits["application"].zones == 1 &&
      output.optional_quota_contracts.review_reference == "fixture_optional_quota_review"
    )
    error_message = "Optional services must receive reviewed finite quotas in the privileged project scope."
  }
}

run "reject_unverified_octavia_quota" {
  command = plan

  module {
    source = "../modules/quotas"
  }

  variables {
    projects = { application = { project_id = "fixture_project_id", quota_profile = "finite" } }
    quota_profiles = {
      finite = merge(var.quota_profiles.finite, {
        load_balancing = {
          health_monitor = 1, l7_policy = 0, l7_rule = 0,
          listener       = 1, loadbalancer = 1, member = 2, pool = 1
        }
      })
    }
  }

  expect_failures = [var.quota_profiles]
}

run "reject_unverified_designate_quota" {
  command = plan

  module {
    source = "../modules/quotas"
  }

  variables {
    projects = { application = { project_id = "fixture_project_id", quota_profile = "finite" } }
    quota_profiles = {
      finite = merge(var.quota_profiles.finite, {
        dns = {
          api_export_size = 100, recordset_records = 2,
          zone_records    = 10, zone_recordsets = 5, zones = 1
        }
      })
    }
  }

  expect_failures = [var.quota_profiles]
}

run "reject_missing_finite_optional_quota" {
  command = plan

  module {
    source = "../modules/quotas"
  }

  variables {
    projects = { application = { project_id = "fixture_project_id", quota_profile = "finite" } }
    quota_capabilities = {
      octavia_verified = true, verification_reference = "fixture_optional_quota_review"
    }
    quota_profiles = {
      finite = merge(var.quota_profiles.finite, {
        load_balancing = {
          health_monitor = 1, l7_policy = 0, l7_rule = 0,
          listener       = 1, loadbalancer = 1, member = null, pool = 1
        }
      })
    }
  }

  expect_failures = [var.quota_profiles]
}
