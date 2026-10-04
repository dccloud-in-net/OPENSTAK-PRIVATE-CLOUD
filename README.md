# OpenStack Cloud Foundation

This repository will provision and govern tenant resources in an existing
OpenStack cloud. Terraform/OpenTofu is the main infrastructure tool. Small Python
scripts will support discovery, validation and operations where they are needed.

The goal is a secure, reusable foundation that infrastructure engineers can
understand, review and operate with standard tools.

## Current status

Phase 1 established the repository and working rules. Phase 2 completed read-only
cloud discovery using the existing `.env` after explicit HTTP approval. Keystone,
Nova, Neutron, Glance and Cinder are reachable in `RegionOne`. All 27 attempted
inventory sections completed without truncation; 25 offline tests passed.

The only visible compute host is disabled, no external network is visible, and
encrypted storage is unverified. Octavia, Barbican and Designate are not advertised
to this account. Operator decisions remain open for deployment details, approved
network ranges, identity standards, state, observability and recovery. See
[the findings and limitations](docs/discovery.md) before designing infrastructure.
This repository is not ready for production provisioning.

Phase 3 completed the architecture design and engineering review. The
[architecture design](docs/architecture.md) sets out proposed ownership, tenant
boundaries, state access and the decisions required before provisioning.

Phase 4 introduced the minimum OpenStack provider root, explicit version
constraints and a generated provider lockfile. Installation, formatting,
configuration validation and linting passed. Source scanning passed its one
applicable check; no resource security controls exist yet. See
[the provider guide](docs/terraform.md) for commands, credential handling and
the limits of these checks. No Terraform cloud connections or plans were run.

Phase 5 implements the approved local development backend. The shared project
volume rejected native file locks, so state and Terraform working data use a
private directory under the operator's home. See [the state guide](docs/state.md)
for paths, commands and verification. Production remote state and independent
recovery remain required. The provider root still manages no resources.

The directory name does not establish the network architecture. The topology
will follow discovery of the actual OpenStack deployment.

## Repository contents

```text
AGENTS.md           Working rules for changes, reviews and operations
README.md           Purpose, current status and repository guide
.gitignore          Local credentials, state, plans and working artifacts
docs/phases.md      Implementation sequence and phase status
docs/discovery.md   Discovery usage, findings and limits
docs/architecture.md  Proposed architecture, ownership and implementation gates
docs/terraform.md   Provider setup, checks and connection prerequisites
docs/state.md       Local state setup, recovery limits and production requirements
terraform/provider/  Provider root, local backend and generated lockfile
python/discovery/  Read-only environment discovery utility
python/requirements.txt  Required OpenStack SDK version
tests/             Offline checks for the discovery safeguards
```

Additional roots and scripts will be added when an approved phase needs them.
Empty directories and placeholder modules are not required.

Read [the working rules](AGENTS.md) before changing files. Follow
[the phase register](docs/phases.md) for the implementation sequence. Complete
one phase, review its changes and validation, then obtain approval for the next.

## Tools and dependencies

Repository inspection found Git, Python, Terraform, the OpenStack CLI, TFLint
and Checkov on the local PATH. OpenTofu was not on the PATH. Tool availability
does not establish version compatibility, SDK availability or cloud access.

The existing CLI interpreter provides Python 3.13 and OpenStack SDK 4.9.0. The
default Python 3.14 interpreter has no SDK. See
[the discovery guide](docs/discovery.md) for the verified local interpreter and
run commands. Provider checks used the existing Terraform 1.14.3, TFLint 0.61.0
and Checkov 3.2.500. Phase 4 checked OpenStack provider 3.4.0 in a temporary
directory and retained its generated lockfile. Phase 5 retains the installed
package in the private local working-data directory. OpenTofu and connected
provider operations remain untested.

The ignored local `.env` can supply OpenStack connection fields through
`--env-file .env`. Its existing entries are preserved. See the discovery guide
for the required names and file access rules. The utility reads the file directly
and does not execute its contents.

## Handling local files

Do not commit credentials, tokens, private keys, cloud authentication files,
Terraform state or saved plans. Ignore rules are a precaution; review files
before staging or sharing them. Ignoring a file does not make it safe to retain.

Use temporary directories outside the repository for working artifacts and clean
them on success and failure. Check both untracked and ignored files before
closing a phase. Retain root provider lockfiles in Git with their configuration.
Sanitized configuration examples may be committed using names such as
`settings.tfvars.example`; real local variable files remain ignored.

## Next step

Review the local state setup before approving Phase 6 for Keystone identity
foundation. HTTPS endpoints, approved identity scope and permissions remain
required for cloud-connected work. Production state, encryption and independent
recovery standards remain `UNKNOWN / REQUIRES INPUT`. No infrastructure has
been provisioned.
