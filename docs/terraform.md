# Provider setup

The implemented roots compose reusable modules under `terraform/modules`.
Provider configuration, authentication, backend selection and state ownership
remain in each root. Modules contain resource definitions and their input/resource
constraints; they have no backend or credential configuration. See
[identity](identity.md), [platform catalogs](platform.md) and
[tenant/workload onboarding](onboarding.md) for the implemented interfaces.
The provider root below remains the original bootstrap reference.

`terraform/provider` is a small root configuration for installing and checking
the OpenStack provider. It contains required tool versions, provider settings,
two inputs and the provider lockfile. Phase 5 adds an explicitly approved local
development backend. There are no resources, data sources, modules or outputs.

This root establishes a tested toolchain before resource ownership and
provisioning. It does not establish cloud compatibility or provision a tenant.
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
| `backend.tf` | Native local development state paths |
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

Local development state is explicitly configured. This shared checkout requires
the private local state paths and `TF_DATA_DIR` in [the state guide](state.md)
because the shared volume rejected native file locks. Production remote state,
encryption and independent recovery remain prerequisites for production work.
Do not run plan, apply, import, state changes or destroy against this validation
root; resource work belongs to a separately approved implementation phase.

## Configuration checks

From a working copy of `terraform/provider`, run:

```sh
umask 077
export OPENSTACK_STATE_DIR="$HOME/.local/state/openstack-cloud-foundation/provider"
export TF_DATA_DIR="$OPENSTACK_STATE_DIR/.terraform"
export TF_CLI_CONFIG_FILE="$OPENSTACK_STATE_DIR/terraform.tfrc"
unset OS_DEBUG TF_LOG TF_LOG_CORE TF_LOG_PROVIDER TF_LOG_PATH
terraform fmt -check -diff
terraform init -input=false -lockfile=readonly -backend-config="$OPENSTACK_STATE_DIR/backend.hcl"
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
Backend initialization uses the configured local filesystem paths. For a separate
configuration-only check, `-backend=false` avoids backend initialization; it does
not make provider downloads offline. `validate` checks installed provider schemas and
does not validate remote services. See
[Terraform validation](https://developer.hashicorp.com/terraform/cli/commands/validate).

Run checks in a dedicated temporary copy of all six maintained provider files
when the downloaded package and `.terraform` directory are not being retained.
Include the lockfile and lint configuration in that copy. Give that check its
own temporary `TF_DATA_DIR` and initialize with `-backend=false`. Do not inherit
the active home-directory `TF_DATA_DIR` or pass the active `backend.hcl` to a
disposable check. Persistence tests instead need their own isolated test-only
backend paths, as described in the state guide. Remove the temporary copy and
its downloads on success and failure, and verify removal. Keep maintained source
and the lockfile. No credential copies, saved plans, active state or inventory
reports are needed for configuration-only checks.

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
resources to scan, so this is limited source coverage. Those Phase 4 checks
performed no connected provider authentication, resource operation, backend
operation, plan, apply or cloud compatibility test.

The downloaded package, initialization metadata, temporary CLI configuration and
scanner configuration were removed after the checks. Only the generated provider
lockfile is retained with the maintained source. Architecture and security review
found no actionable issue in the configuration; connected execution remains
subject to the prerequisites above. Phase 5 local initialization and isolated
state behavior checks are recorded separately in [the state guide](state.md).
