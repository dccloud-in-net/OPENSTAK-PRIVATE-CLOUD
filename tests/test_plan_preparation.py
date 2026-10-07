"""CI connection gates, private file custody and fixed error reporting."""

from contextlib import redirect_stderr
import copy
import importlib.util
from io import StringIO
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch


SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"
with patch.object(sys, "path", [str(SCRIPTS)] + sys.path):
    SPEC = importlib.util.spec_from_file_location("preparation", SCRIPTS / "prepare_plan.py")
    preparation = importlib.util.module_from_spec(SPEC)
    SPEC.loader.exec_module(preparation)


class PlanPreparationTests(unittest.TestCase):
    def environment(self, directory):
        values = {"cloud_name": "synthetic", "execution_evidence": {"approval_reference": "synthetic-approval", "https_endpoints_verified": True, "automation_scope_verified": True, "remote_state_verified": True, "production": True}}
        backend = {"bucket": "synthetic-bucket", "key": "synthetic-key", "region": "synthetic-region", "endpoints": {"s3": "https://storage.invalid"}, "encrypt": True, "use_lockfile": True}
        return {"ROOT": "tenant", "GITHUB_REF": "refs/heads/main", "DEFAULT_BRANCH": "main", "PRIVATE_REPOSITORY": "true", "CONNECTED_PLAN_ENABLED": "true", "BACKEND_CONTROLS_VERIFIED": "true", "PLAN_ARTIFACT_CUSTODY_APPROVED": "true", "RUNNER_TEMP": str(directory), "TF_VALUES": json.dumps(values), "BACKEND_VALUES": json.dumps(backend), "CLOUDS_YAML": "clouds:\n  synthetic:\n    auth:\n      auth_url: https://identity.invalid/v3\n"}

    def test_each_approval_is_required_before_creating_private_files(self):
        with tempfile.TemporaryDirectory() as directory:
            for key in ("PRIVATE_REPOSITORY", "CONNECTED_PLAN_ENABLED", "BACKEND_CONTROLS_VERIFIED", "PLAN_ARTIFACT_CUSTODY_APPROVED"):
                env = self.environment(directory)
                env[key] = "false"
                with self.assertRaises(ValueError):
                    preparation.prepare(env)
            self.assertEqual(list(Path(directory).iterdir()), [])

    def test_http_and_embedded_credentials_in_cloud_endpoint_are_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            for endpoint in ("http://identity.invalid/v3", "https://user:secret@identity.invalid/v3", "https://identity.invalid/v3?token=secret"):
                env = self.environment(directory)
                env["CLOUDS_YAML"] = "clouds:\n  synthetic:\n    auth:\n      auth_url: " + endpoint + "\n"
                with self.assertRaises(ValueError):
                    preparation.prepare(env)

    def test_unencrypted_unlocked_or_credential_bearing_backend_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            for key, value in (("encrypt", False), ("use_lockfile", False), ("access_key", "synthetic-secret"), ("endpoints", {"s3": "http://storage.invalid"})):
                env = self.environment(directory)
                backend = json.loads(env["BACKEND_VALUES"])
                backend[key] = value
                env["BACKEND_VALUES"] = json.dumps(backend)
                with self.assertRaises(ValueError):
                    preparation.prepare(env)

    def test_string_truth_value_cannot_substitute_for_verified_evidence(self):
        with tempfile.TemporaryDirectory() as directory:
            env = self.environment(directory)
            values = json.loads(env["TF_VALUES"])
            values["execution_evidence"]["https_endpoints_verified"] = "false"
            env["TF_VALUES"] = json.dumps(values)
            with self.assertRaises(ValueError):
                preparation.prepare(env)

    def test_synthetic_configuration_has_private_files_and_distinct_backend(self):
        def fake_copy(source, target):
            target.mkdir(parents=True)
        old_umask = os.umask(0o077)
        try:
            with tempfile.TemporaryDirectory() as directory, patch.object(preparation, "source_copy", side_effect=fake_copy):
                prepared = preparation.prepare(self.environment(directory))
                self.assertEqual(prepared.stat().st_mode & 0o077, 0)
                for path in prepared.rglob("*"):
                    self.assertEqual(path.stat().st_mode & 0o077, 0)
                self.assertIn('backend "s3"', (prepared / "terraform/tenant/backend.tf").read_text())
                with self.assertRaises(ValueError):
                    preparation.prepare(self.environment(directory))
        finally:
            os.umask(old_umask)

    def test_top_level_failure_does_not_print_secret_parser_details(self):
        with patch.object(preparation, "prepare", side_effect=ValueError("synthetic-secret")), redirect_stderr(StringIO()) as output:
            self.assertEqual(preparation.main(), 1)
        self.assertNotIn("synthetic-secret", output.getvalue())


if __name__ == "__main__":
    unittest.main()
