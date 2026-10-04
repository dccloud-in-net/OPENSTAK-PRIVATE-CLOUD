# Provider setup

`terraform/provider` is a small root configuration for installing and checking
the OpenStack provider. It contains required tool versions, provider settings,
two inputs and the provider lockfile. There are no resources, data sources,
modules, outputs or backend settings.

This root establishes a tested toolchain before state and resource ownership are
implemented. It does not establish cloud compatibility or provision a tenant.
The ownership boundaries in [the architecture](architecture.md) still determine
where future resource configurations belong.

## Versions and files

| Component | Tested version | Selection |
| --- | --- | --- |
| Terraform | 1.14.3, darwin_arm64 | `~> 1.14.3`: at least 1.14.3, below 1.15.0 |
| OpenStack provider | 3.4.0 | Exact version, `= 3.4.0` |
| TFLint | 0.61.0 | Bundled Terraform rules, recommended preset |
| Checkov | 3.2.500 | Terraform source scanning, external downloads and uploads disabled |

Terraform 1.14.3 was already installed and was used for these checks. The
constraint permits later patches in that minor series; changing the executable
still requires repeating validation. OpenTofu was unavailable and has not been
tested. Linux and other platforms have not been tested.

The [provider release](https://github.com/terraform-provider-openstack/terraform-provider-openstack/releases/tag/v3.4.0)
and its [versioned configuration schema](https://github.com/terraform-provider-openstack/terraform-provider-openstack/blob/v3.4.0/openstack/provider.go)
were reviewed before installation. Terraform downloaded the published package,
verified its developer signature and generated `.terraform.lock.hcl`. Retain
the generated lockfile in Git. Review version and checksum changes together;
do not hand-edit checksums or use `init -upgrade` during routine validation.
See [Terraform's dependency lockfile documentation](https://developer.hashicorp.com/terraform/language/files/dependency-lock).

| File | Purpose |
| --- | --- |
| `versions.tf` | Terraform constraint and exact provider requirement |
| `providers.tf` | Explicit provider behavior |
| `variables.tf` | Required cloud profile and region inputs |
| `.terraform.lock.hcl` | Provider selection and package checksums |
| `.tflint.hcl` | Local lint rules without additional plugins |

## Inputs and credentials

`cloud_name` must name an explicitly approved `clouds.yaml` profile.
`region_name` must name an API-verified region available to that profile.
Neither variable has a default. Validation rejects null, blank and surrounding
whitespace values. It does not check whether the profile exists, whether the
region is accessible or whether permissions are appropriate.

Keep the profile and its authentication fields outside Git, with owner-only
access through the approved credential mechanism. Pass only the profile name
and region through local variable settings when connected execution is approved.
Do not copy passwords, tokens or application credential secrets into HCL or
variable files.

The discovery utility's custom `OPENSTACK_*` entries in `.env` are read by that
Python utility. Terraform does not load that file or translate those names into
provider authentication settings. No credential file was changed for this phase.

## Provider behavior and connection gates

The provider selects the public endpoint interface and requires an explicit
profile and region. `insecure = false` enables HTTPS certificate verification;
`enable_logging = false` disables the provider's configured HTTP logging.
`delayed_auth = true` postpones authentication until it is needed.

Certificate verification does not reject an HTTP URL, and delayed authentication
does not restrict subsequent API operations. These settings do not reproduce
the discovery utility's request guard. The cloud's observed HTTP endpoints were
approved for Phase 2 discovery only. Provider connections still require verified
HTTPS authentication and selected service endpoints, approved certificate trust,
an approved automation identity and appropriate permissions.

Unset `OS_DEBUG`, `TF_LOG`, `TF_LOG_CORE`, `TF_LOG_PROVIDER` and `TF_LOG_PATH`
before routine checks. Nonempty `OS_DEBUG` values, including `false` and `0`,
can enable HTTP logging. Terraform DEBUG or TRACE logging can override the
provider's logging setting. See the
[provider authentication implementation](https://github.com/terraform-provider-openstack/utils/blob/6ca14d74255d/auth/config.go).
Keep diagnostic output free of authentication data.

There is no remote backend yet. A future plan or apply could use local state if
run without the required backend work. Do not run plan, apply, import, state
commands or destroy against this root. Phase 5 must establish approved state
storage before resource plans or provisioning. Backend location, ownership,
access, encryption, concurrency control and recovery remain
`UNKNOWN / REQUIRES INPUT`.

## Configuration checks

From a working copy of `terraform/provider`, run:

```sh
unset OS_DEBUG TF_LOG TF_LOG_CORE TF_LOG_PROVIDER TF_LOG_PATH
terraform fmt -check -diff
terraform init -backend=false -input=false -lockfile=readonly
terraform validate
tflint --config=.tflint.hcl
checkov --directory . --framework terraform --skip-download --skip-results-upload --download-external-modules false
```

Use a local Checkov configuration without integration credentials or external
checks. Review inherited CLI configuration and environment before running these
commands. The recorded checks used an explicit empty Checkov configuration and
a Terraform CLI configuration that allowed direct public-registry installation.
The child environment omitted authentication, logging and injected CLI arguments.
No cloud input values or credentials were supplied.

Initialization needs the public provider registry or an approved package mirror.
`-backend=false` avoids backend initialization; it does not make provider downloads
offline. `validate` checks configuration against installed provider schemas and
does not validate remote services. See
[Terraform validation](https://developer.hashicorp.com/terraform/cli/commands/validate).

Run checks in a dedicated temporary copy of all five maintained provider files
when the downloaded package and `.terraform` directory are not being retained.
Include the lockfile and lint configuration in that copy. Remove the temporary
copy and its downloads on success and failure, and verify removal. Keep the
maintained source and lockfile. No credential copies, saved plans, state or
inventory reports are needed for these checks.

If initialization fails, check registry access, the tool version and the locked
provider version. A checksum failure requires investigation of the download and
approved source; do not discard the lockfile to bypass it. Correct configuration
or lint findings and rerun the affected check. Inspect the scanner's parsing
errors as well as its exit code. Scanner success only covers checks that actually
ran and does not replace review of future resources or policies.

## Recorded validation

Provider installation and read-only lockfile initialization succeeded.
`terraform fmt -check -diff` passed. `terraform validate -json` returned
`valid: true`, zero errors and zero warnings. The installed schema contains all
six configured arguments. TFLint reported zero issues and zero errors.

Checkov reported one passed check (`CKV_OPENSTACK_1`, no hardcoded provider
password, token or application credential secret), zero failures, zero skips
and zero parsing errors. A separate scan of a complete temporary source copy
confirmed those results without an installed provider. There are no managed
resources to scan, so this is limited source coverage. No connected provider
authentication, resource operation, backend
operation, plan, apply or cloud compatibility test was performed.

The downloaded package, initialization metadata, temporary CLI configuration and
scanner configuration were removed after the checks. Only the generated provider
lockfile is retained with the maintained source. Architecture and security review
found no actionable issue in the configuration; connected execution remains
subject to the prerequisites above.
