#!/usr/bin/env python3
"""Check maintained source in isolated directories without cloud credentials."""

import argparse
import ast
import json
import os
from pathlib import Path
import re
import shutil
import subprocess  # nosec B404: native tools run as fixed argument lists, without a shell.
import sys
import tempfile


REPOSITORY = Path(__file__).resolve().parents[1]
ROOTS = ("provider", "identity", "platform", "tenant", "workload")


def clean_environment():
    allowed = ("PATH", "HOME", "TMPDIR", "LANG", "LC_ALL", "LC_CTYPE")
    env = {key: os.environ[key] for key in allowed if key in os.environ}
    env.update(PYTHONDONTWRITEBYTECODE="1", CHECKPOINT_DISABLE="1", TF_IN_AUTOMATION="1")
    return env


def source_copy(source, destination):
    """Copy public configuration and tests, excluding local settings and state."""
    destination.mkdir()
    for path in source.rglob("*"):
        relative = path.relative_to(source)
        if any(part.startswith(".") for part in relative.parts[:-1]):
            continue
        if path.name.startswith("._") or not path.is_file() or path.is_symlink():
            continue
        if path.name == "override.tf" or path.name.endswith("_override.tf"):
            continue
        if relative.as_posix() == "tests/fixtures/image.txt" or path.suffix == ".tf" or path.name.endswith(".tftest.hcl") or path.name in (
            ".terraform.lock.hcl", ".tflint.hcl",
        ):
            target = destination / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)


def check_mock_tests(directory):
    for path in directory.rglob("*.tftest.hcl"):
        text = path.read_text()
        if not re.search(r'mock_provider\s+"openstack"', text):
            raise ValueError("Every test file must mock the OpenStack provider.")
        runs = len(re.findall(r'\brun\s+"', text))
        plans = len(re.findall(r'\bcommand\s*=\s*plan\b', text))
        if not runs or runs != plans or re.search(r'\bcommand\s*=\s*apply\b', text):
            raise ValueError("Only explicit mock plan tests are allowed in offline checks.")
        if re.search(r'(?m)^\s*provider\s+"openstack"', text):
            raise ValueError("Real provider test configurations are not allowed.")
        if re.search(r'\balias\s*=', text):
            raise ValueError("Offline tests must mock the default provider without aliases.")


def run(command, env, cwd=None):
    result = subprocess.run(command, cwd=cwd, env=env, capture_output=True, text=True)  # nosec B603: commands are built from fixed tools and validated root choices.
    if result.returncode:
        # Only maintained public source and synthetic tests enter this directory.
        print(result.stdout[-12000:], file=sys.stderr)
        print(result.stderr[-12000:], file=sys.stderr)
        raise RuntimeError("Check failed: " + command[0])
    return result.stdout


def check_root(name, directory, env, checkov_config, skip_scan=False):
    source = REPOSITORY / "terraform" / name
    if not source.is_dir():
        raise ValueError("Required Terraform root is missing: " + name)
    target = directory / "terraform" / name
    source_copy(source, target)
    check_mock_tests(target)
    local_env = dict(env, TF_DATA_DIR=str(directory / (name + "-data")))
    terraform = ["terraform", "-chdir=" + str(target)]
    run(terraform + ["fmt", "-check", "-diff", "-recursive"], local_env)
    run(terraform + ["init", "-backend=false", "-input=false", "-lockfile=readonly", "-no-color"], local_env)
    validation = json.loads(run(terraform + ["validate", "-json"], local_env))
    if not validation["valid"]:
        raise RuntimeError("Terraform configuration is invalid.")
    lint = json.loads(run(["tflint", "--config=" + str(target / ".tflint.hcl"), "--format=json"], local_env, target))
    if lint.get("issues") or lint.get("errors"):
        raise RuntimeError("Terraform lint findings remain.")
    tests = list(target.rglob("*.tftest.hcl"))
    test_output = run(terraform + ["test", "-no-color"], local_env) if tests else "No tests in provider-only root."
    report = {"root": name, "format": "PASS", "validate": "PASS", "lint": "PASS", "mock_tests": test_output.strip().splitlines()[-1]}
    if not skip_scan:
        output = json.loads(run([
            "checkov", "--directory", str(target), "--config-file", str(checkov_config),
            "--framework", "terraform", "--skip-download", "--skip-results-upload",
            "--download-external-modules", "false", "--output", "json",
        ], local_env))
        reports = output if isinstance(output, list) else [output]
        totals = {key: sum(item.get("summary", {}).get(key, 0) for item in reports) for key in ("passed", "failed", "skipped", "parsing_errors")}
        if totals["failed"] or totals["parsing_errors"]:
            raise RuntimeError("Terraform scanner findings remain.")
        report["security_scan"] = totals
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", action="append", choices=ROOTS, help="Check selected roots; default all.")
    parser.add_argument("--provider-mirror", type=Path, help="Existing standard Terraform filesystem mirror; never copied into the repository.")
    parser.add_argument("--skip-scan", action="store_true", help="Focused configuration checks only; full handover requires scanning.")
    args = parser.parse_args(argv)
    if args.provider_mirror and not args.provider_mirror.is_dir():
        parser.error("provider mirror must be an existing directory")
    os.umask(0o077)
    env = clean_environment()
    try:
        with tempfile.TemporaryDirectory(prefix="openstack-source-check-") as temporary:
            directory = Path(temporary)
            (directory / "terraform").mkdir()
            modules = REPOSITORY / "terraform" / "modules"
            if modules.is_dir():
                source_copy(modules, directory / "terraform" / "modules")
            cli_config = directory / "terraform.tfrc"
            installation = "direct {}"
            if args.provider_mirror:
                mirror = json.dumps(str(args.provider_mirror.resolve()))
                installation = 'filesystem_mirror {\npath = ' + mirror + '\ninclude = ["registry.terraform.io/terraform-provider-openstack/openstack"]\n}\ndirect { exclude = ["registry.terraform.io/terraform-provider-openstack/openstack"] }'
            cli_config.write_text("disable_checkpoint = true\nprovider_installation {\n" + installation + "\n}\n")
            env["TF_CLI_CONFIG_FILE"] = str(cli_config)
            scanner_config = directory / "checkov.yaml"
            scanner_config.write_text("{}\n")
            selected_roots = args.root or ROOTS
            reports = [check_root(name, directory, env, scanner_config, args.skip_scan) for name in selected_roots]
            module_reports = []
            if modules.is_dir():
                copied_modules = directory / "terraform/modules"
                names = {name for root in selected_roots for source in (directory / "terraform" / root).glob("*.tf") for name in re.findall(r'source\s*=\s*"\.\./modules/([a-z_]+)"', source.read_text())}
                for name in sorted(names):
                    module = copied_modules / name
                    run(["terraform", "-chdir=" + str(module), "fmt", "-check", "-diff", "-recursive"], env)
                    lint = json.loads(run(["tflint", "--config=" + str(REPOSITORY / "terraform/provider/.tflint.hcl"), "--format=json"], env, module))
                    if lint.get("issues") or lint.get("errors"):
                        raise RuntimeError("Reusable module lint findings remain: " + module.name)
                    module_reports.append({"module": module.name, "format": "PASS", "lint": "PASS"})
            for path in list((REPOSITORY / "python").rglob("*.py")) + list((REPOSITORY / "scripts").rglob("*.py")) + list((REPOSITORY / "tests").rglob("*.py")):
                if not path.name.startswith("._"):
                    ast.parse(path.read_text(), filename=str(path))
            run([sys.executable, "-B", "-m", "unittest", "discover", "-s", "tests", "-p", "test_*.py"], env, REPOSITORY)
            workflow_report = None
            if not args.root and not args.skip_scan:
                workflow_copy = directory / "workflow-source/.github/workflows"
                workflow_copy.mkdir(parents=True)
                for workflow in (REPOSITORY / ".github/workflows").glob("*.yml"):
                    if not workflow.name.startswith("._") and not workflow.is_symlink():
                        shutil.copyfile(workflow, workflow_copy / workflow.name)
                output = json.loads(run(["checkov", "--directory", str(directory / "workflow-source"), "--config-file", str(scanner_config), "--framework", "github_actions", "--skip-download", "--skip-results-upload", "--output", "json"], env))
                scanned = output if isinstance(output, list) else [output]
                workflow_report = {key: sum(item.get("summary", {}).get(key, 0) for item in scanned) for key in ("passed", "failed", "skipped", "parsing_errors")}
                if workflow_report["failed"] or workflow_report["parsing_errors"]:
                    raise RuntimeError("Workflow scanner findings remain.")
        print(json.dumps({"status": "PASS", "terraform": reports, "modules": module_reports, "workflow_scan": workflow_report, "python_syntax_and_tests": "PASS", "temporary_directory_removed": not directory.exists(), "cloud_calls": False}, indent=2))
        return 0
    except (ValueError, RuntimeError, OSError, json.JSONDecodeError) as error:
        print(json.dumps({"status": "FAIL", "reason": str(error)}))
        return 1


if __name__ == "__main__":
    sys.exit(main())
