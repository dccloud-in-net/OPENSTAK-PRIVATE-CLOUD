# Backup, availability and recovery

Terraform recreates reviewed resource definitions and references. It does not
restore application data, encryption keys, identity-provider accounts or the
OpenStack control plane. Recovery depends on the platform and on independent
copies of the data and credentials needed to operate it.

## Availability gates

In the 25 November 2026 lab verification (`192.168.88.14` /
`dccloud-Precision-7820`), `nova-compute` is enabled, `magnum-external`
(`172.29.100.0/24`) is active, and `capi-management` (`172.29.100.136`) +
`k8s-apps` (`v1.33.12`) are running, but only a single compute host and single
Cinder `lvm-1` storage zone exist. A router HA flag is not evidence of resilient
routing. Platform operators must verify control-plane quorum, network gateway
redundancy, storage replication, multi-host compute capacity, and independent
failure domains before making an availability claim.

Workload zone selections must refer to the approved, tested catalog. When an
application requires redundant instances, verify placement across independent
hosts/zones, load-balancer provider behavior, health checks and the application's
own replication. A server-group policy, zone name or resource count alone does
not establish physical separation. Record the application's degraded behavior
and exercise a controlled failure before accepting its availability target.

## Recovery responsibilities

| Scope | Recovery owner and evidence |
| --- | --- |
| Configuration | Infrastructure owner restores the approved commit, reviewed inputs, tool/provider versions and ownership register. |
| State | Backend owner restores restricted history, writer control and access; lineage/serial and actual cloud ownership are reconciled before planning. |
| Identity | Identity owner restores external accounts, credential custody and policy. Terraform can recreate owned projects/groups/grants with reviewed new identifiers. |
| Network | Network owner restores uplinks and services; Terraform can recreate owned private networks and groups. Existing address allocations and connectivity need reconciliation. |
| Workload data | Application/storage owners restore independently tested volume backups, databases, objects and associated keys. |
| OpenStack platform | Platform operators restore service databases, control plane, compute, network and storage infrastructure outside this repository. |

RPO, RTO, retention, backup destinations and named owners are
`UNKNOWN / REQUIRES INPUT`. Local state and its native backup share a device;
neither provides independent disaster recovery. The [state guide](state.md)
records the development checks and limits.

## State backup and restore procedure

Use the correct root, approved backend configuration and restricted execution
environment. Arrange an exclusive maintenance window and stop other writers.
Pull a snapshot into an approved private backup location with `umask 077`. Do
not echo state, send it to an unrestricted terminal log or store it in Git.

```sh
umask 077
: "${ROOT:?Select the approved root}"
: "${BACKUP_FILE:?Select an approved private backup path}"
terraform -chdir="terraform/$ROOT" state pull > "$BACKUP_FILE"
```

The destination, encryption mechanism, custody and retention must be approved
before this command. Verify the backup file and restrict access, then record the
commit, backend scope, lineage/serial and creation time in the private recovery
register. Inspect those attributes without printing the full state. Apply the
organization's encryption and independent-storage procedure; none has been
selected here.

Test restoration first into a separate empty, restricted backend with no cloud
changes. Use the native `terraform state push` safeguards and compare lineage,
serial and expected resource addresses. A stale or different lineage requires
investigation; do not add `-force` to bypass it. Do not push a fixture or an old
snapshot over live state as a test. See the
[native state-push safeguards](https://developer.hashicorp.com/terraform/cli/commands/state/push).

Restoring live state requires a reviewed recovery decision and explicit approval.
Reconcile resources created or changed since the snapshot, then review a fresh
plan. Import or replacement also needs ownership and a concrete plan. Do not
run apply, destroy, migration or production remediation during validation.

## Workload data recovery

Select a Cinder backup destination and retention supported by the actual backend.
Verify encryption/key recovery, quota and restore permissions. Snapshots that
share the source backend do not provide independent disaster recovery. Coordinate
application consistency: quiesce writers or use the database's supported backup
procedure before capturing data.

Test a backup restore to a separately named test volume or project under an
approved change. Validate checksums, application startup and data consistency;
measure restore time and recoverable age against agreed RPO/RTO. Remove only
the explicitly owned test resources after a reviewed cleanup decision. Do not
delete or overwrite the source volume. Record backup ID, key custody, recovery
result and responsible owner in the private recovery system.

Provider 3.4.0 does not expose volume-type encryption configuration. A storage
operator must configure it through the supported Cinder mechanism, then verify
the actual type and volume. The audit utility checks those attributes; it does
not issue keys, restore backups or replace application consistency tests.

## Deployment failure and rollback

An apply is not transactional. On failure, retain the approved plan and logs
only within their permitted lifetime, confirm which resources actually changed,
and take a state/backend snapshot through the approved procedure. Review a new
plan against the actual state. Fix the input or service issue and obtain approval
for the correction. Reverting a Git commit does not reverse cloud changes.

Persistent domains, projects, shared catalogs and data volumes have destruction
guards where implemented. Removing a guard or resource declaration is a
consequential change requiring a reviewed plan. Data rollback uses tested backups
and key custody rather than Terraform destroy. Platform and application recovery
tests remain outstanding until approved live evidence is recorded.
