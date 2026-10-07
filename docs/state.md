# State storage

## Module roots and state scopes

Reusable modules have no backends. Each root owns its state. The Phase 5 runtime
below belongs only to `terraform/provider` and must not be reused for identity,
platform, tenant or workload state. Select a distinct private local directory
for each root, approved project/administrator scope and region.

The later roots declare the native local development backend and ignore `.state`.
On this shared checkout, use private host paths instead of the source-relative
defaults. The operator supplies a stable local `STATE_SCOPE` label that identifies
the reviewed ownership boundary; changing inputs does not authorize reusing an
unrelated scope's state.

```sh
umask 077
: "${ROOT:?Select identity, platform, tenant or workload}"
: "${STATE_SCOPE:?Select the approved local state scope}"
export OPENSTACK_STATE_DIR="$HOME/.local/state/openstack-cloud-foundation/$ROOT/$STATE_SCOPE"
mkdir -p "$OPENSTACK_STATE_DIR"
export TF_DATA_DIR="$OPENSTACK_STATE_DIR/.terraform"
unset TF_LOG TF_LOG_CORE TF_LOG_PROVIDER TF_LOG_PATH OS_DEBUG
terraform -chdir="terraform/$ROOT" init -input=false -lockfile=readonly \
  -backend-config="path=$OPENSTACK_STATE_DIR/terraform.tfstate" \
  -backend-config="workspace_dir=$OPENSTACK_STATE_DIR/workspaces"
```

Use an approved CLI configuration that disables checkpoint telemetry, sets the
required installation source and contains no credentials. Clear inherited
`TF_CLI_ARGS*` or unrelated credentials before execution. Verify ownership and
owner-only directory/file access; an existing directory may have older modes.
Use the same paths for every command on that scope. Do not disable locking,
migrate state or create a fabricated empty snapshot to make initialization pass.

Production backend selection is a separate reviewed step. The
[manual CI plan procedure](cicd.md) uses an explicitly verified HTTPS S3-compatible
service in a new isolated source copy. It does not migrate development state or
select an unverified OpenStack storage endpoint.

Local state was selected for development after approval to keep state locally
or use OpenStack storage. `terraform/provider/backend.tf` declares Terraform's
native local backend. Production remote state remains a separate prerequisite.
No OpenStack resource has been provisioned, and no existing state was migrated.

## Paths for this checkout

The source configuration uses `.state/terraform.tfstate` for the default workspace
and `.state/workspaces` for non-default workspaces. These paths are relative to
the Terraform root. Each future ownership scope needs its own state path;
workspaces do not establish tenant or credential isolation.

The shared project volume rejected Terraform's native file locking during
initialization, including locking of `.terraform` backend metadata. Keeping only
the resource state elsewhere would not fix that failure. This checkout therefore
uses a private directory on the local filesystem for both state and working data:

| File or directory | Location relative to the operator's home |
| --- | --- |
| Active default state | `.local/state/openstack-cloud-foundation/provider/terraform.tfstate` |
| Previous state snapshot | `.local/state/openstack-cloud-foundation/provider/terraform.tfstate.backup` |
| Non-default workspace states | `.local/state/openstack-cloud-foundation/provider/workspaces/` |
| Initialization metadata and provider package | `.local/state/openstack-cloud-foundation/provider/.terraform/` |
| Nonsecret absolute path settings | `.local/state/openstack-cloud-foundation/provider/backend.hcl` |
| Registry installation settings | `.local/state/openstack-cloud-foundation/provider/terraform.tfrc` |

The local `backend.hcl` overrides the source's relative paths with the actual
home-directory locations. `TF_DATA_DIR` selects the private initialization
directory. Do not override state paths with legacy flags during normal operation.
See [the native local backend](https://developer.hashicorp.com/terraform/language/backend/local).

The provider root currently contains no managed resources. A resource state
snapshot is written when a later approved operation needs it; an empty state
snapshot is not manufactured for this phase. The initialized backend metadata
is configuration, not a managed resource snapshot.

## Run configuration checks

From the repository root, use the configured local bootstrap:

```sh
umask 077
export OPENSTACK_STATE_DIR="$HOME/.local/state/openstack-cloud-foundation/provider"
export TF_DATA_DIR="$OPENSTACK_STATE_DIR/.terraform"
export TF_CLI_CONFIG_FILE="$OPENSTACK_STATE_DIR/terraform.tfrc"
unset OS_DEBUG TF_LOG TF_LOG_CORE TF_LOG_PROVIDER TF_LOG_PATH
terraform -chdir=terraform/provider init -input=false -lockfile=readonly -backend-config="$OPENSTACK_STATE_DIR/backend.hcl"
terraform -chdir=terraform/provider validate
```

Initialization uses the public registry and the committed lockfile. It does not
authenticate to OpenStack. Keep the same backend settings and `TF_DATA_DIR` for
all commands against this state. Running a bare command from another checkout
does not retrieve this local state automatically. A new machine or root needs
its own reviewed bootstrap and state custody agreement.

The private directory is intentionally retained for this checkout's active
lifetime. It belongs to the local operator and requires owner-only access.
The bootstrap creates new files under `umask 077` and checks directory and
configuration permissions. Existing permissive files need correction before
use; umask does not change their permissions. Do not delete the directory to
clear a tool error. Remove unused package/metadata files only after confirming
that state and necessary recovery material are protected.

## State handling and recovery

Local state is plaintext. File permissions do not provide encryption or prevent
the account owner from reading it. Disk encryption, independent backups,
retention, recovery ownership, RPO and RTO remain `UNKNOWN / REQUIRES INPUT`.
This setup is for development and does not satisfy production state controls.

Terraform's local backup is the preceding snapshot. Later writes can replace
it, and losing the device can lose both state and backup. Keep required recovery
copies in approved restricted storage outside that device before accepting
valuable or production workloads.

The local backend uses system file locks. Same-file contention was tested on
the local filesystem; cross-machine coordination was not. Do not run independent
state copies, synchronized-folder writers or concurrent runners as if they shared
one lock. Keep locking enabled. An access error or lock failure must be resolved
before continuing.

For recovery, stop writers and identify the exact root, workspace and initialized
state path. Securely retain the current snapshot and select a verified backup
with matching lineage and the intended resources. Review an isolated restore
first. Replacing active state requires approval for that concrete change; it can
make real infrastructure unmanaged. Do not force-unlock an active writer, hand
edit a live snapshot or use `-force` to bypass lineage/serial checks. See
[Terraform state push safeguards](https://developer.hashicorp.com/terraform/cli/commands/state/push).

Git ignores `.state`, state files, backups, `.terraform`, local backend settings
and saved plans. The active files for this checkout are outside Git as well.
Ignore rules are not an access policy. Never print state or plan JSON in terminal
or CI logs; sensitive values can remain in both. Protect intentionally retained
recovery material and remove temporary copies on success and failure.

## OpenStack storage and production

OpenStack storage has not been selected as a backend. Swift was not advertised
to the discovery identity. Terraform removed its native Swift backend in version
1.3, so it is unavailable in the tested 1.14.3 toolchain. See
[the official removal guidance](https://developer.hashicorp.com/terraform/language/v1.3.x/upgrade-guides#migrating-from-the-swift-backend).

An approved OpenStack-hosted S3-compatible service could be evaluated later.
Its endpoint, access, encryption, conditional-write locking, recoverable history,
protected backups and restoration must be verified. Compatibility must be tested
against the service rather than assumed. Terraform's S3 lockfile support requires
`use_lockfile = true`; see
[the S3 backend documentation](https://developer.hashicorp.com/terraform/language/v1.14.x/backend/s3).

Before production, select an approved remote service and confirm that state,
credentials, DNS/routing, certificates and encryption keys remain accessible
during an OpenStack outage. Record the owner, scope, retention and recovery
targets. Any migration from this local backend requires a reviewed operation
and explicit approval. Existing state must not be silently replaced or copied
to an arbitrary container or bucket.

## Validation scope

The local behavior probe uses a disposable provider-free root and two resource-free,
nonsecret snapshots. Native state push/pull checks persistence and the previous
snapshot backup. A console opened with an explicit synthetic state path holds
the lock while a competing push is rejected; a retry succeeds after normal
release. The backup is restored into a separate empty location and compared
for lineage, serial, outputs and resource content.

The probe uses no plan, apply, cloud provider, disabled lock or force flag.
Its explicit console state flag is confined to the fixture. Raw snapshots and
lock information are not displayed or saved as reports. All test processes are
reaped and fixture directories removed on success and failure.

These tests verify native local behavior on the filesystem used by the chosen
home directory. They do not establish disk encryption, off-device recovery,
production access isolation or recovery of OpenStack resources/application data.
