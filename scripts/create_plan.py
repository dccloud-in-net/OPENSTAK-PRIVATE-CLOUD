#!/usr/bin/env python3
"""Create a restricted, scanned review plan; never apply it."""

import hashlib
import json
import os
from pathlib import Path
import subprocess  # nosec B404: native tools run as fixed argument lists, without a shell.
import sys

from check import ROOTS, clean_environment


def execute(command, env, log):
    with log.open("a") as output:
        result = subprocess.run(command, env=env, stdout=output, stderr=output)  # nosec B603: fixed Terraform/Checkov argv, no command strings or shell.
    if result.returncode not in (0, 2):
        raise RuntimeError("Private command failed.")
    return result.returncode


def main():
    os.umask(0o077)
    try:
        root = os.environ["ROOT"]
        if root not in ROOTS[1:]:
            raise ValueError("Invalid root.")
        directory = Path(os.environ["RUNNER_TEMP"]) / "openstack-plan"
        if directory.is_symlink() or not directory.is_dir():
            raise ValueError("Private prepared directory is required.")
        env = clean_environment()
        env.update({key: os.environ[key] for key in ("AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN", "AWS_EC2_METADATA_DISABLED") if os.environ.get(key)})
        env.update(TF_DATA_DIR=str(directory / ".terraform"), TF_CLI_CONFIG_FILE=str(directory / "terraform.tfrc"), OS_CLIENT_CONFIG_FILE=str(directory / "clouds.yaml"))
        target = directory / "terraform" / root
        cli = ["terraform", "-chdir=" + str(target)]
        log = directory / "private.log"
        if execute(cli + ["init", "-input=false", "-lockfile=readonly", "-backend-config=" + str(directory / "backend.json"), "-no-color"], env, log) != 0:
            raise RuntimeError("Backend initialization failed.")
        result = execute(cli + ["plan", "-input=false", "-lock-timeout=60s", "-detailed-exitcode", "-var-file=" + str(directory / "values.tfvars.json"), "-out=" + str(directory / "approved.tfplan"), "-no-color"], env, log)
        with (directory / "review.txt").open("w") as output:
            subprocess.run(cli + ["show", "-no-color", str(directory / "approved.tfplan")], env=env, stdout=output, stderr=subprocess.PIPE, check=True)  # nosec B603: fixed Terraform show arguments.
        with (directory / "private.plan.json").open("w") as output:
            subprocess.run(cli + ["show", "-json", str(directory / "approved.tfplan")], env=env, stdout=output, stderr=subprocess.PIPE, check=True)  # nosec B603: fixed Terraform show arguments.
        scanner = directory / "checkov.yaml"
        scanner.write_text("{}\n")
        if execute(["checkov", "--file", str(directory / "private.plan.json"), "--config-file", str(scanner), "--framework", "terraform_plan", "--skip-download", "--skip-results-upload", "--output", "json"], env, log) != 0:
            raise RuntimeError("Plan scan failed.")
        manifest = {"commit": os.environ["GITHUB_SHA"], "root": root, "terraform": "1.14.3", "backend": "s3", "plan_sha256": hashlib.sha256((directory / "approved.tfplan").read_bytes()).hexdigest(), "changes": result == 2, "retention_days": 1}
        (directory / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
        print("Scanned plan is ready for restricted review; no changes applied.")
        return 0
    except Exception:
        print("Plan creation or scanning failed. Private logs will be cleaned by the job.", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
