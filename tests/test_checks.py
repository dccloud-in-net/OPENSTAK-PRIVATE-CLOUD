"""Offline validation isolation and mock-only test guards."""

import importlib.util
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch


SPEC = importlib.util.spec_from_file_location("checks", Path(__file__).resolve().parents[1] / "scripts/check.py")
checks = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(checks)


class CheckIsolationTests(unittest.TestCase):
    def test_inherited_credentials_debug_and_cli_injection_are_dropped(self):
        with patch.dict(os.environ, {"OS_PASSWORD": "synthetic", "AWS_SECRET_ACCESS_KEY": "synthetic", "TF_LOG": "TRACE", "TF_CLI_ARGS_init": "-migrate-state", "TF_DATA_DIR": "/active", "TF_VAR_password": "synthetic"}):
            env = checks.clean_environment()
        self.assertFalse(any(key.startswith(("OS_", "AWS_", "TF_VAR_", "TF_CLI_ARGS")) for key in env))
        self.assertNotIn("TF_DATA_DIR", env)
        self.assertNotIn("TF_LOG", env)

    def test_source_copy_excludes_state_credentials_settings_and_sidecars(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "source"
            source.mkdir()
            for name in ("main.tf", ".terraform.lock.hcl", ".env", "private.tfvars", "terraform.tfstate", "._main.tf", "override.tf", "local_override.tf"):
                (source / name).write_text("synthetic")
            (source / "link.tf").symlink_to(source / "main.tf")
            target = Path(directory) / "target"
            checks.source_copy(source, target)
            self.assertEqual({path.name for path in target.iterdir()}, {"main.tf", ".terraform.lock.hcl"})

    def test_unmocked_and_apply_tests_are_rejected(self):
        for text in ('run "test" { command = plan }', 'mock_provider "openstack" {}\nrun "test" { command = apply }', 'mock_provider "openstack" {}\nrun "test" {}', 'mock_provider "openstack" { alias = "unused" }\nrun "test" { command = plan }'):
            with tempfile.TemporaryDirectory() as directory:
                path = Path(directory)
                (path / "test.tftest.hcl").write_text(text)
                with self.assertRaises(ValueError):
                    checks.check_mock_tests(path)

    def test_mock_plan_test_is_accepted(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            (path / "test.tftest.hcl").write_text('mock_provider "openstack" {}\nrun "test" { command = plan }')
            checks.check_mock_tests(path)


if __name__ == "__main__":
    unittest.main()
