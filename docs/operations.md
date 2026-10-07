# Operating the foundation

The roots manage identity, shared catalogs, one tenant network boundary and one
workload boundary. Operators supply reviewed configuration and use native
Terraform commands. Application teams receive approved resource identifiers,
not access to privileged identity or catalog state.

## Logs, metrics and security events

Use the organization's existing collectors. Control-plane API, Keystone audit,
authentication, Neutron, Nova and Cinder logs belong to platform operators.
Guest logs and application metrics belong to the workload owner. The project
request records logging and monitoring profile references; those references do
not install collectors or prove that events arrive.

Before onboarding, record the collector endpoint, transport and identity,
required event sources, alert destination, incident owner, access groups and
retention. Add only the required collector flows to the approved security
profile. Keep credentials in the existing secret mechanism. Do not place agent
tokens, passwords or private keys in user data or Terraform variables.

Verify an authentication failure, denied administrative request and approved
configuration change reach the correct collection system. Check timestamps,
project attribution, redaction, search access, retention and an alert reaching
the incident owner. Test guest collection and delivery loss separately. These
tests require real organizational systems; their settings and evidence remain
`UNKNOWN / REQUIRES INPUT`.

Security operators investigate unexpected role grants, disabled port security,
additional security groups, shared networks, public images, unencrypted volumes,
quota changes and lost audit delivery. A Terraform baseline does not stop an
identity with sufficient API permissions from changing those settings. Verify
service policy and both permitted and denied operations with separately approved
test identities. Do not grant broader access to make a test pass.

## Ownership and showback

Identity project tags and supported resource metadata record project, owner,
environment, department, application and cost center. Review those fields during
onboarding and keep the corresponding organizational owner register current.
Metadata is an attribution mechanism, not a billing or authorization boundary.

Use existing Ceilometer/Gnocchi or organizational usage records if their
availability, access and retention are verified. No telemetry service was
verified during discovery. For estimates, the finance owner supplies dated unit
rates and the measurement basis: instance/flavor hours, allocated storage
GiB-hours and approved optional service usage. Apply the agreed rates to those
measurements and group results by approved project and cost center. Label
allocated capacity, measured consumption and financial charges separately.
Quotas are ceilings and must not be reported as actual usage or billed spend.

Rates, currency, billing period, idle-capacity allocation and finance approval
remain `UNKNOWN / REQUIRES INPUT`. This repository does not implement a billing
platform or invent prices.

## Read-only resource audit

[The audit utility](../python/operations/audit.py) checks explicitly requested
resources instead of copying the full inventory. It reuses discovery's bounded,
read-only HTTPS transport and redacted error categories. It checks the token's
project, selected region, private networks, port security and exact attached
groups, server image/flavor/zone/status, and volume encryption attributes.
Outputs contain resource kinds, request indices and statuses, without identifiers
or raw API errors. The request is a private regular file with owner-only access.

Create a version-1 request with these fields: `project_id`, `region`, `resources`
and `denied_reads`. The resources object always contains four lists:

| List | Required fields per entry |
| --- | --- |
| networks | id |
| ports | id, network_id, security_group_ids (nonempty approved IDs) |
| servers | id, image_id, flavor_id, availability_zone, boot_volume_id |
| volumes | id, volume_type_id, encryption (provider, cipher, key_size, control_location) |

Use empty lists for unused kinds; at least one check is required. Select actual
identifiers from reviewed outputs or the approved inventory. A denied-read entry
contains `kind` and `id` for a separately approved, independently known object
that this identity must not read. Only HTTP 403 establishes the expected API
denial. HTTP 404 is inconclusive because the object could be absent or hidden.
The utility does not test denied mutations or create traffic probes.

```sh
umask 077
python3 -B python/operations/audit.py --cloud "$OS_CLOUD" \
  --request "$HOME/private-check.request.json"
```

Use the verified Python 3.13 interpreter from [discovery](discovery.md) on the
current workstation. HTTP is rejected for this operational utility. Exit zero
means the requested checks passed; one indicates a resource, access or transport
failure, and two indicates invalid inputs or a missing SDK. Treat truncated or
missing evidence as failure. Remove private requests when their review ends.

These API checks do not prove traffic isolation, security-group rule contents,
quota headroom, image vulnerability status, data recoverability or platform HA.
Verify the effective group rules and packet flows as described in
[networking](networking.md), and follow [recovery](recovery.md) for restore tests.

## Drift and incident handling

Use a refreshed native Terraform plan with `-detailed-exitcode` in the correct
state and credential scope. Exit zero means no planned change, two means changes
need review, and one means the check failed. A plan may authenticate, read cloud
APIs and hold a state lock. Connected drift checks need the same approved HTTPS
and backend controls as other plans.

Do not apply a drift plan automatically. Establish whether the change was an
approved emergency action, an input error or an unauthorized mutation. Review
the proposed correction with the owning identity, network, storage or application
team. Escalate unexpected broad access or data risk to the incident owner before
changing resources. Never force-unlock another active writer.

The manual [plan workflow](cicd.md) can provide a restricted drift review after
its protected settings are configured. No schedule or cloud monitor has been
enabled. Platform-specific incident destinations and ownership remain unresolved.
