#!/usr/bin/env python3
"""Read-only checks of approved project resources, encryption and denied access."""

import argparse
from datetime import datetime, timezone
import importlib.util
import json
import logging
from pathlib import Path
import stat
import sys
from types import SimpleNamespace
import warnings


SPEC = importlib.util.spec_from_file_location("foundation_discovery", Path(__file__).resolve().parents[1] / "discovery/discover.py")
discovery = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(discovery)

KINDS = {"networks": "network", "ports": "network", "servers": "compute", "volumes": "block-storage"}
REQUIRED = {
    "networks": {"id"},
    "ports": {"id", "network_id", "security_group_ids"},
    "servers": {"id", "image_id", "flavor_id", "availability_zone", "boot_volume_id"},
    "volumes": {"id", "volume_type_id", "encryption"},
}
ENCRYPTION = {"provider", "cipher", "key_size", "control_location"}


def no_duplicates(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("Duplicate request field.")
        result[key] = value
    return result


def identifier(value):
    return isinstance(value, str) and bool(value.strip()) and value == value.strip() and len(value) <= 255 and not any(ord(char) < 32 for char in value)


def validate_request(request):
    if not isinstance(request, dict) or set(request) != {"version", "project_id", "region", "resources", "denied_reads"}:
        raise ValueError("Unexpected or missing request fields.")
    if type(request["version"]) is not int or request["version"] != 1 or not all(identifier(request[key]) for key in ("project_id", "region")):
        raise ValueError("Invalid request version or project/region.")
    resources = request["resources"]
    if not isinstance(resources, dict) or set(resources) != set(KINDS):
        raise ValueError("All four resource lists are required.")
    total = 0
    for kind, records in resources.items():
        if not isinstance(records, list):
            raise ValueError("Resource checks must be lists.")
        seen = set()
        for record in records:
            if not isinstance(record, dict) or set(record) != REQUIRED[kind] or not identifier(record["id"]) or record["id"] in seen:
                raise ValueError("Invalid or duplicate resource check.")
            seen.add(record["id"])
            for key, value in record.items():
                if key not in ("security_group_ids", "encryption") and not identifier(value):
                    raise ValueError("Invalid resource reference.")
            if kind == "ports":
                groups = record["security_group_ids"]
                if not isinstance(groups, list) or not groups or not all(identifier(value) for value in groups) or len(set(groups)) != len(groups):
                    raise ValueError("Explicit unique approved security groups are required.")
            if kind == "volumes":
                encryption = record["encryption"]
                if not isinstance(encryption, dict) or set(encryption) != ENCRYPTION or not all(identifier(encryption[key]) for key in ("provider", "cipher", "control_location")):
                    raise ValueError("Expected encryption attributes are required.")
                if type(encryption["key_size"]) is not int or encryption["key_size"] <= 0 or encryption["control_location"] not in ("front-end", "back-end"):
                    raise ValueError("Invalid encryption parameters.")
        total += len(records)
    denied = request["denied_reads"]
    if not isinstance(denied, list):
        raise ValueError("Denied reads must be a list.")
    for probe in denied:
        if not isinstance(probe, dict) or set(probe) != {"kind", "id"} or probe["kind"] not in KINDS or not identifier(probe["id"]):
            raise ValueError("Invalid approved denied-read probe.")
        if probe["id"] in {item["id"] for item in resources[probe["kind"]]}:
            raise ValueError("A positive check cannot also be a denied-read probe.")
    if not 1 <= total + len(denied) <= 1000:
        raise ValueError("Between one and 1000 checks are required.")
    return request


def load_request(path):
    path = Path(path)
    if path.is_symlink() or not path.is_file() or path.stat().st_size > 1048576 or stat.S_IMODE(path.stat().st_mode) & 0o077:
        raise ValueError("Request must be a restricted regular file of at most one MiB.")
    return validate_request(json.loads(path.read_text(), object_pairs_hook=no_duplicates))


def authorize_services(conn, required):
    """Approve only HTTPS endpoints selected from the authenticated catalog."""
    access = conn.session.auth.get_access(conn.session)
    for service in required:
        entries = [entry for entry in access.service_catalog.catalog if discovery.ALIASES.get(entry.get("type"), entry.get("type")) == service]
        region = conn.config.get_region_name(service)
        interface = conn.config.get_interface(service)
        interfaces = [interface] if isinstance(interface, str) else interface
        candidates = [endpoint for entry in entries for endpoint in entry.get("endpoints", []) if (not region or (endpoint.get("region_id") or endpoint.get("region")) == region) and (not interfaces or endpoint.get("interface") in interfaces)]
        override = conn.config.get_endpoint(service)
        if interfaces and candidates:
            preferred = next(value for value in interfaces if any(endpoint.get("interface") == value for endpoint in candidates))
            candidates = [endpoint for endpoint in candidates if endpoint.get("interface") == preferred]
        urls = [override] if override else [endpoint.get("url") for endpoint in candidates]
        if not urls or any(discovery.endpoint_status(url) != "OK" for url in urls):
            raise ValueError("Required service has no verified HTTPS endpoint.")
        for url in urls:
            conn.session.session.allow_endpoint(url)
    return access


def field(resource, key, default=None):
    return resource.get(key, default) if isinstance(resource, dict) else getattr(resource, key, default)


def get_resource(conn, kind, resource_id):
    proxy = getattr(conn, discovery.SERVICES[KINDS[kind]])
    method = {"networks": "get_network", "ports": "get_port", "servers": "get_server", "volumes": "get_volume"}[kind]
    return getattr(proxy, method)(resource_id)


def audit_resource(conn, kind, expected, project_id):
    resource = get_resource(conn, kind, expected["id"])
    if resource is None or field(resource, "project_id", field(resource, "tenant_id")) != project_id:
        return "PROJECT_MISMATCH"
    if kind == "networks":
        return "PASS" if field(resource, "is_port_security_enabled") is True and field(resource, "is_shared") is False and field(resource, "is_router_external") is False else "NETWORK_POLICY_MISMATCH"
    if kind == "ports":
        if field(resource, "is_port_security_enabled") is not True or field(resource, "network_id") != expected["network_id"] or set(field(resource, "security_group_ids", []) or []) != set(expected["security_group_ids"]):
            return "PORT_POLICY_MISMATCH"
        return "PASS"
    if kind == "servers":
        image, flavor = field(resource, "image", {}) or {}, field(resource, "flavor", {}) or {}
        attached = field(resource, "attached_volumes", []) or []
        if expected["boot_volume_id"] not in {field(volume, "id") for volume in attached}:
            return "BOOT_VOLUME_MISMATCH"
        boot = conn.block_storage.get_volume(expected["boot_volume_id"])
        if field(boot, "project_id") != project_id or field(boot, "is_encrypted") is not True:
            return "BOOT_VOLUME_MISMATCH"
        image_matches = field(image, "id") == expected["image_id"]
        if not field(image, "id"):
            image_matches = field(field(boot, "volume_image_metadata", {}) or {}, "image_id") == expected["image_id"]
        flavor_matches = field(flavor, "id") == expected["flavor_id"]
        if not field(flavor, "id") and field(flavor, "original_name"):
            flavor_matches = field(conn.compute.get_flavor(expected["flavor_id"]), "name") == field(flavor, "original_name")
        if not image_matches or not flavor_matches or field(resource, "availability_zone") != expected["availability_zone"]:
            return "COMPUTE_POLICY_MISMATCH"
        return "PASS" if field(resource, "status") == "ACTIVE" else "SERVER_NOT_ACTIVE"
    proxy = conn.block_storage
    volume_type = proxy.get_type(expected["volume_type_id"])
    if field(resource, "volume_type") != field(volume_type, "name") or field(resource, "is_encrypted") is not True or field(resource, "status") not in ("available", "in-use"):
        return "VOLUME_POLICY_MISMATCH"
    actual = proxy.get_type_encryption(expected["volume_type_id"])
    return "PASS" if all(field(actual, key) == value for key, value in expected["encryption"].items()) else "ENCRYPTION_POLICY_MISMATCH"


def audit(conn, request):
    required = {KINDS[kind] for kind, records in request["resources"].items() if records} | {KINDS[probe["kind"]] for probe in request["denied_reads"]}
    if request["resources"]["servers"]:
        required.add("block-storage")
    access = authorize_services(conn, required)
    if access.project_id != request["project_id"] or conn.config.region_name != request["region"]:
        return {"status": "SCOPE_MISMATCH", "checks": []}
    checks = []
    for kind, records in request["resources"].items():
        for index, expected in enumerate(records):
            try:
                status = audit_resource(conn, kind, expected, request["project_id"])
            except Exception as error:
                status = discovery.failure_status(error)
            checks.append({"kind": kind, "index": index, "status": status})
            if status == "AUTHENTICATION_FAILED":
                return {"status": "FAIL", "checks": checks}
    for index, probe in enumerate(request["denied_reads"]):
        try:
            get_resource(conn, probe["kind"], probe["id"])
            status = "DENIAL_NOT_ENFORCED"
        except Exception as error:
            # A hidden or nonexistent object (404) cannot prove authorization.
            status = "PASS" if discovery.failure_status(error) == "ACCESS_DENIED" else discovery.failure_status(error)
        checks.append({"kind": "denied_read", "index": index, "status": status})
        if status == "AUTHENTICATION_FAILED":
            break
    return {"status": "PASS" if all(item["status"] == "PASS" for item in checks) else "FAIL", "checks": checks, "checked_at": datetime.now(timezone.utc).isoformat()}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--cloud")
    source.add_argument("--env-file")
    parser.add_argument("--request", required=True)
    parser.add_argument("--timeout", type=int, default=10)
    args = parser.parse_args(argv)
    conn = None
    logging.disable(logging.CRITICAL)
    try:
        if not 1 <= args.timeout <= 60:
            raise ValueError("Invalid timeout.")
        request = load_request(args.request)
        connection_args = SimpleNamespace(cloud=args.cloud, env_file=args.env_file, region=request["region"], timeout=args.timeout, allow_http=False)
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            conn, status = discovery.connect_cloud(connection_args)
            if status != "OK":
                print(json.dumps({"status": status}))
                return 1
            report = audit(conn, request)
        print(json.dumps(report, indent=2, sort_keys=True))
        return 0 if report["status"] == "PASS" else 1
    except (ValueError, OSError, json.JSONDecodeError):
        print(json.dumps({"status": "INVALID_REQUEST_OR_ENDPOINT"}))
        return 2
    except ImportError:
        print(json.dumps({"status": "SDK_NOT_INSTALLED"}))
        return 2
    except Exception as error:
        print(json.dumps({"status": discovery.failure_status(error)}))
        return 1
    finally:
        if conn is not None:
            try:
                try:
                    conn.session.session.close()
                finally:
                    conn.close()
            except Exception:
                print("Connection cleanup failed.", file=sys.stderr)


if __name__ == "__main__":
    sys.exit(main())
