"""Offline tests for exact project checks and safe failure reporting."""

from contextlib import redirect_stdout
import copy
import importlib.util
from io import StringIO
import json
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch


SPEC = importlib.util.spec_from_file_location("audit", Path(__file__).resolve().parents[1] / "python/operations/audit.py")
audit = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(audit)


class OperationsTests(unittest.TestCase):
    def request(self):
        return {"version": 1, "project_id": "synthetic-project", "region": "synthetic-region", "resources": {
            "networks": [{"id": "synthetic-network"}], "ports": [], "servers": [], "volumes": [],
        }, "denied_reads": []}

    def test_request_rejects_unknown_fields_empty_checks_and_duplicate_ids(self):
        for mutation in (lambda value: value.update(password="synthetic-secret"), lambda value: value["resources"].update(networks=[]), lambda value: value["resources"]["networks"].append({"id": "synthetic-network"})):
            request = self.request()
            mutation(request)
            with self.assertRaises(ValueError):
                audit.validate_request(request)

    def test_request_requires_exact_nonempty_port_security_groups(self):
        request = self.request()
        request["resources"]["ports"] = [{"id": "port", "network_id": "network", "security_group_ids": []}]
        with self.assertRaises(ValueError):
            audit.validate_request(request)
        request["resources"]["ports"][0]["security_group_ids"] = ["group", "group"]
        with self.assertRaises(ValueError):
            audit.validate_request(request)

    def test_plaintext_request_access_and_duplicate_json_keys_are_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "check.request.json"
            path.write_text(json.dumps(self.request()))
            path.chmod(0o644)
            with self.assertRaises(ValueError):
                audit.load_request(path)
            path.chmod(0o600)
            self.assertEqual(audit.load_request(path)["version"], 1)
            path.write_text('{"version":1,"version":1}')
            with self.assertRaises(ValueError):
                audit.load_request(path)

    def test_network_rejects_sharing_and_foreign_project(self):
        network = {"project_id": "synthetic-project", "is_port_security_enabled": True, "is_shared": False, "is_router_external": False}
        conn = SimpleNamespace(network=SimpleNamespace(get_network=lambda value: network))
        self.assertEqual(audit.audit_resource(conn, "networks", {"id": "network"}, "synthetic-project"), "PASS")
        network["is_shared"] = True
        self.assertEqual(audit.audit_resource(conn, "networks", {"id": "network"}, "synthetic-project"), "NETWORK_POLICY_MISMATCH")
        network["project_id"] = "foreign-project"
        self.assertEqual(audit.audit_resource(conn, "networks", {"id": "network"}, "synthetic-project"), "PROJECT_MISMATCH")

    def test_extra_port_group_and_disabled_security_are_rejected(self):
        port = {"project_id": "project", "network_id": "network", "is_port_security_enabled": True, "security_group_ids": ["approved"]}
        conn = SimpleNamespace(network=SimpleNamespace(get_port=lambda value: port))
        expected = {"id": "port", "network_id": "network", "security_group_ids": ["approved"]}
        self.assertEqual(audit.audit_resource(conn, "ports", expected, "project"), "PASS")
        port["security_group_ids"].append("unapproved")
        self.assertEqual(audit.audit_resource(conn, "ports", expected, "project"), "PORT_POLICY_MISMATCH")
        port.update(security_group_ids=["approved"], is_port_security_enabled=False)
        self.assertEqual(audit.audit_resource(conn, "ports", expected, "project"), "PORT_POLICY_MISMATCH")

    def test_encryption_is_checked_against_actual_volume_and_type(self):
        encryption = {"provider": "approved-driver", "cipher": "approved-cipher", "key_size": 256, "control_location": "front-end"}
        volume = {"project_id": "project", "is_encrypted": True, "volume_type": "approved-type", "status": "available"}
        conn = SimpleNamespace(block_storage=SimpleNamespace(get_volume=lambda value: volume, get_type=lambda value: {"name": "approved-type"}, get_type_encryption=lambda value: encryption))
        expected = {"id": "volume", "volume_type_id": "type-id", "encryption": copy.copy(encryption)}
        self.assertEqual(audit.audit_resource(conn, "volumes", expected, "project"), "PASS")
        encryption["cipher"] = "different-cipher"
        self.assertEqual(audit.audit_resource(conn, "volumes", expected, "project"), "ENCRYPTION_POLICY_MISMATCH")
        volume["is_encrypted"] = False
        self.assertEqual(audit.audit_resource(conn, "volumes", expected, "project"), "VOLUME_POLICY_MISMATCH")

    def test_current_project_and_region_must_match_before_resource_reads(self):
        conn = SimpleNamespace(config=SimpleNamespace(region_name="synthetic-region"))
        with patch.object(audit, "authorize_services", return_value=SimpleNamespace(project_id="foreign")), patch.object(audit, "get_resource") as get:
            self.assertEqual(audit.audit(conn, self.request())["status"], "SCOPE_MISMATCH")
            get.assert_not_called()

    def test_volume_boot_image_and_modern_flavor_name_are_verified(self):
        server = {"project_id": "project", "status": "ACTIVE", "image": {}, "flavor": {"original_name": "approved-flavor"}, "availability_zone": "approved-zone", "attached_volumes": [{"id": "boot"}]}
        boot = {"project_id": "project", "is_encrypted": True, "volume_image_metadata": {"image_id": "approved-image"}}
        conn = SimpleNamespace(compute=SimpleNamespace(get_server=lambda value: server, get_flavor=lambda value: {"name": "approved-flavor"}), block_storage=SimpleNamespace(get_volume=lambda value: boot))
        expected = {"id": "server", "image_id": "approved-image", "flavor_id": "approved-flavor-id", "availability_zone": "approved-zone", "boot_volume_id": "boot"}
        self.assertEqual(audit.audit_resource(conn, "servers", expected, "project"), "PASS")
        boot["volume_image_metadata"]["image_id"] = "other-image"
        self.assertEqual(audit.audit_resource(conn, "servers", expected, "project"), "COMPUTE_POLICY_MISMATCH")
        boot["is_encrypted"] = False
        self.assertEqual(audit.audit_resource(conn, "servers", expected, "project"), "BOOT_VOLUME_MISMATCH")

    def test_unattached_approved_boot_volume_cannot_mask_other_boot_disk(self):
        server = {"project_id": "project", "attached_volumes": [{"id": "other-volume"}]}
        conn = SimpleNamespace(compute=SimpleNamespace(get_server=lambda value: server))
        expected = {"id": "server", "image_id": "approved-image", "flavor_id": "approved-flavor", "availability_zone": "approved-zone", "boot_volume_id": "boot"}
        self.assertEqual(audit.audit_resource(conn, "servers", expected, "project"), "BOOT_VOLUME_MISMATCH")

    def test_denied_read_requires_403_and_never_prints_error_body(self):
        request = self.request()
        request["resources"]["networks"] = []
        request["denied_reads"] = [{"kind": "networks", "id": "foreign-id"}]
        conn = SimpleNamespace(config=SimpleNamespace(region_name="synthetic-region"))
        for code, expected in ((403, "PASS"), (404, "NOT_FOUND"), (401, "AUTHENTICATION_FAILED")):
            error = RuntimeError("token=synthetic-secret")
            error.status_code = code
            with patch.object(audit, "authorize_services", return_value=SimpleNamespace(project_id="synthetic-project")), patch.object(audit, "get_resource", side_effect=error):
                report = audit.audit(conn, request)
            self.assertEqual(report["checks"][0]["status"], expected)
            self.assertNotIn("synthetic-secret", json.dumps(report))

    def test_malformed_request_does_not_authenticate(self):
        with patch.object(audit, "load_request", side_effect=ValueError("synthetic-secret")), patch.object(audit.discovery, "connect_cloud") as connect, redirect_stdout(StringIO()) as output:
            self.assertEqual(audit.main(["--cloud", "synthetic", "--request", "missing"]), 2)
            connect.assert_not_called()
        self.assertNotIn("synthetic-secret", output.getvalue())

    def test_audit_never_allows_http(self):
        with patch.object(audit, "load_request", return_value=self.request()), patch.object(audit.discovery, "connect_cloud", return_value=(None, "HTTP_REQUIRES_APPROVAL")) as connect, redirect_stdout(StringIO()):
            self.assertEqual(audit.main(["--cloud", "synthetic", "--request", "request"]), 1)
        self.assertFalse(connect.call_args.args[0].allow_http)


if __name__ == "__main__":
    unittest.main()
