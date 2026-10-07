mock_provider "openstack" {}

variables {
  cloud_name  = "offline_test"
  region_name = "offline_test"
  execution_evidence = {
    approval_reference        = "synthetic-offline-test"
    https_endpoints_verified  = true
    automation_scope_verified = true
    production                = false
    remote_state_verified     = false
  }
  ownership = {
    project     = "synthetic_test_project"
    owner       = "synthetic_test_owner"
    environment = "synthetic_test"
    department  = "synthetic_test_department"
    application = "synthetic_test_application"
    cost_center = "synthetic_test_cost_center"
  }
}

run "empty_catalog_has_no_resources" {
  command = plan

  assert {
    condition = (
      length(output.flavor_ids) == 0 && length(output.image_ids) == 0 &&
      length(output.volume_type_ids) == 0 && length(output.volume_type_access_ids) == 0
    )
    error_message = "Empty approved declarations must not select or modify the discovered catalog."
  }
}

run "private_flavor_has_only_explicit_projects" {
  command = plan

  module {
    source = "../modules/catalog"
  }

  variables {
    capabilities = { compute_catalog_verified = true }
    flavors = {
      fixture = {
        name        = "synthetic_flavor"
        vcpus       = 2
        ram_mb      = 1024
        disk_gb     = 0
        project_ids = ["11111111-1111-1111-1111-111111111111", "22222222-2222-2222-2222-222222222222"]
      }
    }
  }

  assert {
    condition = (
      !openstack_compute_flavor_v2.private_flavors["fixture"].is_public &&
      length(openstack_compute_flavor_access_v2.approved_projects) == 2 &&
      openstack_compute_flavor_v2.private_flavors["fixture"].extra_specs["foundation:owner"] == "synthetic_test_owner"
    )
    error_message = "A flavor must stay private, carry ownership and grant only the two explicitly selected test projects."
  }
}

run "negative_capacity_rejected" {
  command = plan

  variables {
    capabilities = { compute_catalog_verified = true }
    flavors = {
      fixture = {
        name        = "synthetic_flavor"
        vcpus       = -1
        ram_mb      = 1024
        disk_gb     = 0
        project_ids = ["11111111-1111-1111-1111-111111111111"]
      }
    }
  }

  expect_failures = [var.flavors]
}

run "unverified_compute_catalog_rejected" {
  command = plan

  variables {
    flavors = {
      fixture = {
        name        = "synthetic_flavor"
        vcpus       = 1
        ram_mb      = 1024
        disk_gb     = 0
        project_ids = ["11111111-1111-1111-1111-111111111111"]
      }
    }
  }

  expect_failures = [var.capabilities]
}

run "missing_ownership_rejected" {
  command = plan

  variables {
    ownership    = null
    capabilities = { compute_catalog_verified = true }
    flavors = {
      fixture = {
        name        = "synthetic_flavor"
        vcpus       = 1
        ram_mb      = 1024
        disk_gb     = 0
        project_ids = ["11111111-1111-1111-1111-111111111111"]
      }
    }
  }

  expect_failures = [var.ownership]
}

run "staged_image_keeps_protection_and_private_visibility" {
  command = plan

  module {
    source = "../modules/catalog"
  }

  variables {
    capabilities = { image_upload_verified = true }
    images = {
      fixture = {
        name            = "synthetic_image"
        local_file_path = "tests/fixtures/image.txt"
        sha256          = filesha256("tests/fixtures/image.txt")
        provenance_url  = "https://images.example.test/fixture.qcow2"
        disk_format     = "qcow2"
        min_disk_gb     = 0
        min_ram_mb      = 0
        approval_ref    = "synthetic_approval"
        scan_ref        = "synthetic_scan"
        patch_ref       = "synthetic_patch"
        expires_at      = "2099-01-01T00:00:00Z"
      }
    }
  }

  assert {
    condition = (
      openstack_images_image_v2.private_images["fixture"].visibility == "private" &&
      openstack_images_image_v2.private_images["fixture"].protected &&
      openstack_images_image_v2.private_images["fixture"].verify_checksum &&
      openstack_images_image_v2.private_images["fixture"].web_download != true &&
      openstack_images_image_v2.private_images["fixture"].properties["foundation:scan_ref"] == "synthetic_scan"
    )
    error_message = "Image registration must preserve private protected local-byte upload and approved evidence."
  }
}

run "changed_image_bytes_rejected" {
  command = plan

  module {
    source = "../modules/catalog"
  }

  variables {
    capabilities = { image_upload_verified = true }
    images = {
      fixture = {
        name            = "synthetic_image"
        local_file_path = "tests/fixtures/image.txt"
        sha256          = "0000000000000000000000000000000000000000000000000000000000000000"
        provenance_url  = "https://images.example.test/fixture.qcow2"
        disk_format     = "qcow2"
        min_disk_gb     = 0
        min_ram_mb      = 0
        approval_ref    = "synthetic_approval"
        scan_ref        = "synthetic_scan"
        patch_ref       = "synthetic_patch"
        expires_at      = "2099-01-01T00:00:00Z"
      }
    }
  }

  expect_failures = [openstack_images_image_v2.private_images]
}

run "expired_image_approval_rejected" {
  command = plan

  module {
    source = "../modules/catalog"
  }

  variables {
    capabilities = { image_upload_verified = true }
    images = {
      fixture = {
        name            = "synthetic_image"
        local_file_path = "tests/fixtures/image.txt"
        sha256          = filesha256("tests/fixtures/image.txt")
        provenance_url  = "https://images.example.test/fixture.qcow2"
        disk_format     = "qcow2"
        min_disk_gb     = 0
        min_ram_mb      = 0
        approval_ref    = "synthetic_approval"
        scan_ref        = "synthetic_scan"
        patch_ref       = "synthetic_patch"
        expires_at      = "2000-01-01T00:00:00Z"
      }
    }
  }

  expect_failures = [openstack_images_image_v2.private_images]
}

run "new_private_type_grants_no_project_access" {
  command = plan

  module {
    source = "../modules/catalog"
  }

  variables {
    capabilities = { block_storage_catalog_verified = true }
    volume_types = {
      fixture = {
        name         = "synthetic_type"
        description  = "Synthetic private type awaiting encryption setup"
        backend_name = "synthetic_verified_backend"
      }
    }
  }

  assert {
    condition = (
      !openstack_blockstorage_volume_type_v3.private_types["fixture"].is_public &&
      length(openstack_blockstorage_volume_type_access_v3.verified_encrypted_types) == 0 &&
      openstack_blockstorage_volume_type_v3.private_types["fixture"].extra_specs["volume_backend_name"] == "synthetic_verified_backend"
    )
    error_message = "New private type creation must not automatically expose an unverified encryption profile."
  }
}

run "verified_encrypted_reference_grants_only_selected_project" {
  command = plan

  module {
    source = "../modules/catalog"
  }

  variables {
    capabilities = { block_storage_catalog_verified = true }
    volume_type_access = {
      fixture = {
        volume_type_id         = "11111111-1111-1111-1111-111111111111"
        project_id             = "22222222-2222-2222-2222-222222222222"
        private_type_verified  = true
        encryption_verified    = true
        backend_name           = "synthetic_verified_backend"
        encryption_provider    = "synthetic_verified_provider"
        cipher                 = "synthetic_verified_cipher"
        key_size               = 256
        control_location       = "front-end"
        verification_reference = "synthetic_read_only_evidence"
      }
    }
  }

  assert {
    condition = (
      length(openstack_blockstorage_volume_type_v3.private_types) == 0 &&
      length(openstack_blockstorage_volume_type_access_v3.verified_encrypted_types) == 1 &&
      openstack_blockstorage_volume_type_access_v3.verified_encrypted_types["fixture"].project_id == "22222222-2222-2222-2222-222222222222"
    )
    error_message = "Existing types remain references while only the explicit project grant is managed."
  }
}

run "unverified_encryption_grant_rejected" {
  command = plan

  variables {
    capabilities = { block_storage_catalog_verified = true }
    volume_type_access = {
      fixture = {
        volume_type_id         = "11111111-1111-1111-1111-111111111111"
        project_id             = "22222222-2222-2222-2222-222222222222"
        private_type_verified  = true
        encryption_verified    = false
        backend_name           = "synthetic_verified_backend"
        encryption_provider    = "synthetic_verified_provider"
        cipher                 = "synthetic_verified_cipher"
        key_size               = 256
        control_location       = "front-end"
        verification_reference = "synthetic_read_only_evidence"
      }
    }
  }

  expect_failures = [var.volume_type_access]
}

run "production_without_remote_state_rejected" {
  command = plan

  variables {
    execution_evidence = {
      approval_reference        = "synthetic_production_request"
      https_endpoints_verified  = true
      automation_scope_verified = true
      production                = true
      remote_state_verified     = false
    }
  }

  expect_failures = [var.execution_evidence]
}
