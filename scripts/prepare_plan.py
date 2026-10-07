#!/usr/bin/env python3
"""Prepare isolated CI inputs after explicit backend and artifact approvals."""

import json
import os
from pathlib import Path
import sys

import yaml

from check import REPOSITORY, ROOTS, source_copy


def https_url(value):
    from urllib.parse import urlsplit
    try:
        parsed = urlsplit(value)
        return parsed.scheme == "https" and bool(parsed.hostname) and not parsed.username and not parsed.password and not parsed.query and not parsed.fragment and bool(parsed.port or 443)
    except (TypeError, ValueError):
        return False


def prepare(env):
    root = env.get("ROOT")
    if root not in ROOTS[1:] or env.get("GITHUB_REF") != "refs/heads/" + env.get("DEFAULT_BRANCH", ""):
        raise ValueError("Approved root and default branch required.")
    approvals = ("PRIVATE_REPOSITORY", "CONNECTED_PLAN_ENABLED", "BACKEND_CONTROLS_VERIFIED", "PLAN_ARTIFACT_CUSTODY_APPROVED")
    if any(env.get(key) != "true" for key in approvals):
        raise ValueError("Private repository, connection, backend and artifact approvals required.")
    values = json.loads(env["TF_VALUES"])
    evidence = values["execution_evidence"]
    if any(evidence.get(key) is not True for key in ("https_endpoints_verified", "automation_scope_verified", "remote_state_verified")) or not isinstance(evidence.get("approval_reference"), str) or not evidence["approval_reference"].strip():
        raise ValueError("Execution evidence is incomplete.")
    clouds = yaml.safe_load(env["CLOUDS_YAML"])
    profile = clouds["clouds"][values["cloud_name"]]
    if not https_url(profile["auth"]["auth_url"]) or profile.get("insecure", False) or profile.get("verify", True) is False or profile.get("vendor_hook") or clouds.get("cache", {}).get("auth"):
        raise ValueError("Cloud profile must verify TLS and avoid hooks or persistent authentication caching.")
    for key, value in profile.items():
        if key.endswith("endpoint_override") and not https_url(value):
            raise ValueError("Service endpoint overrides require HTTPS.")
    backend = json.loads(env["BACKEND_VALUES"])
    permitted = {"bucket", "key", "region", "endpoints", "encrypt", "use_lockfile", "kms_key_id", "use_path_style", "skip_credentials_validation", "skip_region_validation", "skip_requesting_account_id", "skip_metadata_api_check"}
    if set(backend) - permitted or backend.get("encrypt") is not True or backend.get("use_lockfile") is not True or not all(isinstance(backend.get(key), str) and backend[key].strip() for key in ("bucket", "key", "region")):
        raise ValueError("Approved encrypted, locked S3 backend required; credentials must use environment variables.")
    endpoints = backend.get("endpoints", {})
    if set(endpoints) != {"s3"} or not https_url(endpoints["s3"]):
        raise ValueError("An explicitly verified HTTPS object-storage endpoint is required.")
    directory = Path(env["RUNNER_TEMP"]) / "openstack-plan"
    if directory.exists():
        raise ValueError("Private plan directory must be new.")
    directory.mkdir(mode=0o700)
    (directory / "terraform").mkdir()
    source_copy(REPOSITORY / "terraform/modules", directory / "terraform/modules")
    target = directory / "terraform" / root
    source_copy(REPOSITORY / "terraform" / root, target)
    (target / "backend.tf").write_text('terraform {\n  backend "s3" {}\n}\n')
    (directory / "clouds.yaml").write_text(env["CLOUDS_YAML"])
    (directory / "values.tfvars.json").write_text(json.dumps(values))
    (directory / "backend.json").write_text(json.dumps(backend))
    (directory / "terraform.tfrc").write_text("disable_checkpoint = true\nprovider_installation { direct {} }\n")
    return directory


def main():
    os.umask(0o077)
    try:
        prepare(os.environ)
        print("Approved configuration prepared in private runner storage.")
        return 0
    except Exception:
        # Configuration and parser errors can contain secrets; never echo them.
        print("Plan preparation failed; check protected inputs and approvals.", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
