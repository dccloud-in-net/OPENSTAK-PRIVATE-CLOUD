# OpenStack environment discovery

Discovery establishes what the configured account can see before infrastructure
is designed or provisioned. The utility reads OpenStack APIs and writes a JSON
report to standard output. It does not create project resources, change access,
or request stronger credentials when access is denied.

## Live host & Magnum CAPI refresh — 25 November 2026

Direct read-only and operator-approved recovery checks on the Ubuntu host
`dccloud-Precision-7820` (`192.168.88.14`) verified the live OpenStack
all-in-one Kolla-Ansible deployment and restored Container Infra (`Magnum`):

| Check | Verified Fact |
| --- | --- |
| Host hardware | `dccloud-Precision-7820` (`192.168.88.14`), 40 vCPUs, 61 GiB RAM, `/dev/sda2` 153 GiB / 916 GiB used. |
| Control plane | Kolla-Ansible containers (`nova_*`, `neutron_*`, `ovn_*`, `cinder_*`, `heat_*`, `magnum_*`, `octavia_*`, `horizon`, `haproxy`) running; Keystone internal endpoint `http://192.168.88.250:5000`. |
| Compute | `nova-compute` re-enabled (`enabled` / `up`); QEMU hypervisor `dccloud-Precision-7820` active. |
| Networking | Neutron/OVN (`neutron-ovn-metadata-agent`, `ovn-controller`) `UP`; networks `magnum-external` (`172.29.100.0/24`), `magnum-test-net` (`10.20.30.0/24`), `demo-net`; router `magnum-egress-test` (`172.29.100.100`). |
| Storage | `cinder-scheduler`, `cinder-volume` (`dccloud-Precision-7820@lvm-1`), and `cinder-backup` `enabled` / `up`; `cinder-csi` default `StorageClass` active in `k8s-apps`. |
| Magnum & CAPI | Management VM `capi-management` (`Ubuntu-24.04-LTS`, `m1.large`, Floating IP `172.29.100.136`) running `k3s` `v1.37.2+k3s1`, `CAPI` `v1.14.4`, `CAPO` `v0.15.2`, and `ORC`; `[nova_client] api_version = 2.15` configured in Magnum. |
| Workload cluster | `k8s-apps` (`v1.33.12`, 1 control plane + 2 `m1.medium` workers) `CREATE_COMPLETE` / `HEALTHY`, hosting `freshmart`, `edutrack`, `cloudops`, `microservices`, `dc-system`, `dc-data`, and `dc-ai`. |
| Host AI & k3s | Pre-existing host `k3s` (`v1.37.2+k3s1`) and `Ollama` (`11434`, `llama3.2:3b`, `qwen2.5-coder:1.5b`) running on `192.168.88.14`. |
| Open gaps | Single-node hypervisor (no HA), plain HTTP endpoints in lab, CAPO security-group reconciliation overwriting manual rules, and production prerequisites (`HTTPS`, remote state, backup/DR) still `UNKNOWN / REQUIRES INPUT`. |

## Read-only refresh — 7 October 2026

The operator selected the OpenStack private cloud for the proposed observability
stack and requested an access check. Authentication and bounded inventory reads
succeeded in `RegionOne` using the existing local connection configuration. The
earlier HTTP exception was reused for read-only discovery. Both configured
connection sources still require that exception; verified HTTPS remains required
before provisioning.

| Check | Result |
| --- | --- |
| Core APIs | Keystone, Nova, Neutron, Glance and Cinder reads succeeded. |
| Magnum | API discovery and cluster/template list reads succeeded. No visible clusters or cluster templates were returned; neither list was truncated. |
| Compute | One visible QEMU host reports `up` and `disabled`. The single visible compute availability zone reports unavailable. |
| Compute service | The visible `nova-compute` service reports `up`, `disabled` and not forced down. Its disabling cause remains an operator diagnosis. |
| Magnum service | The visible `magnum-conductor` reports `up`. This does not verify the configured driver or successful provisioning. |
| Networking | No external networks or floating IPs are visible to this account. Approved connectivity to registries, telemetry sources and incident destinations remains unresolved. |
| Storage | The visible Cinder volume type has no populated encryption provider. Storage encryption, backup and object-storage support remain unverified. |
| Optional services | Octavia, Barbican and Designate remain unadvertised to this caller. |
| Quotas | Current-project limits remain 10 instances, 20 cores, 51,200 MiB RAM, 10 volumes and 1,000 GiB volume capacity. These limits are not approved cluster sizing or evidence of free capacity. |
| Current usage | Nova reports one instance using eight cores and 16,384 MiB RAM, with no reported reservations for those fields. Cinder reports zero volumes/GiB used or reserved. |
| Catalog fit | The five visible flavors have nonzero local disk; no zero-local-disk flavor was returned for the workload module's encrypted-volume policy. The two visible active images are public, with approval and bootstrap compatibility unverified. |

An empty Magnum list establishes that no clusters are visible through that API
and credential scope. It does not rule out Kubernetes installed outside Magnum.
The location and access method for any independently managed cluster remain
`UNKNOWN / REQUIRES INPUT`. Successful Magnum reads do not verify a usable
provisioning driver, approved template, supported Kubernetes version or lifecycle
operations.

The discovery utility now checks Magnum when its advertised endpoint matches the
selected region and interface. It accepts the `container-infra` and
`container-infrastructure` catalog aliases. Cluster and template list reads use
the existing bounds, guarded transport and explicit output fields. Proxy values,
arbitrary labels, status reasons, certificates and kubeconfig are excluded.
No certificate API is called.

Cluster preparation also reads Nova compute-service and Magnum service status.
Free-text disabled reasons are excluded because they can contain operator-entered
sensitive information. Detailed Nova/Cinder quotas retain the scalar limits and
report only named usage/reservation fields. Flavor fields identify disabled,
ephemeral and swap settings; image fields include selected size and digest
metadata. None of these fields establishes an approved catalog or root cause.

At this observation, unused compute quota is nine instances, twelve cores and
34,816 MiB RAM. This is quota headroom, not schedulable physical capacity. The
disabled service and unavailable zone remain unresolved. Approved flavors,
images and encrypted storage are needed before the existing workload module
can be used for a VM-based cluster.

Live reports were processed in memory. Only the nonsecret findings above were
retained. No cluster, template, host, network, volume, permission or state was
changed. No additional credentials are needed for these inventory reads.

Before a cluster plan, platform operators need to establish schedulable compute,
approved connectivity, secure API access, approved images, storage and secret
custody. Any correction to the disabled host or shared network is a separate
reviewed platform change. The cluster method, service owners, object storage,
failure domains and recovery targets remain `UNKNOWN / REQUIRES INPUT`.

## Initial discovery — 4 October 2026

Read-only discovery authenticated successfully using the existing local `.env`
after approval to use HTTP. The service catalog and identity API verified
`RegionOne`. The account has an `admin` role in its current project along with
`manager`, `member`, `reader` and `heat_stack_owner`; the utility still restricts
requests to inventory reads and token issuance. These role assignments do not
establish system-wide administration rights.

The existing configuration is outside the repository at
`~/.config/openstack/clouds.yaml`, with file permissions `0600`. Its contents
were not displayed or copied. No `OS_*` environment variables were present.

The OpenStack CLI uses Python 3.13 and has `openstacksdk 4.9.0` and
`python-openstackclient 8.3.0` installed. The default Python 3.14 environment
does not have the SDK. No dependencies have been installed for this phase.

Both local connection sources use HTTP. HTTP was explicitly approved for this
read-only phase. All advertised catalog endpoints also use HTTP. This approval
does not establish secure transport for future provisioning; a verified HTTPS
endpoint remains an operator requirement.

A local `.env` already contains connection fields supplied outside version
control. Its entries were preserved and can be used through `--env-file .env`.
No values from the file have been copied into documentation or reports. Live
results were held in memory, and only the findings below were retained.

### Verified API findings

The inventory below was collected on 4 October 2026 in the workstation's local
timezone. Counts describe the configured account's view and may change.

| Service | Discovery result |
| --- | --- |
| Keystone | Reachable; advertised API version 3.14; one region, three domains, two projects, no groups and seven roles. Five effective role assignments were returned for the current user and project. |
| Nova | Reachable; API 2.1, advertised microversions 2.1–2.103. One zone, one visible compute host, no host aggregates and five public flavors. |
| Neutron | Reachable; API 2.0. Seventy-five extensions, two live agents, one network, one subnet and one current-project router. No network availability zones or floating IPs were returned. |
| Glance | Reachable; advertised API version 2.17. Two active public QCOW2 images, neither protected. Image approval and patching remain unverified. |
| Cinder | Reachable; API 3.0, advertised microversions 3.0–3.71. One available storage zone and one public volume type, `__DEFAULT__`. No populated encryption settings were returned for that type. |
| Octavia, Barbican and Designate | Not advertised to this caller. Availability or usability is not established. |
| Heat, Placement, CloudFormation and Magnum | Advertised as `orchestration`, `placement`, `cloudformation` and `container-infra`. Their APIs were not probed by this utility. |
| Swift, Manila, Ironic, Ceilometer, Gnocchi and Aodh | Not advertised to this caller. Operator confirmation is needed before relying on them. |
| Horizon | A local reference URL exists; the dashboard was not probed. |

API versions identify API capabilities; they do not establish the deployed
OpenStack release. Catalog advertisement alone is not a successful API check.

### Findings that affect the design

- The only visible compute host reports `up` and `disabled`, with hypervisor
  type `QEMU`. The `nova` compute zone reports unavailable. An operator must
  confirm schedulable capacity before a workload can be planned or deployed.
- The observed network is an active, private, non-external Geneve network with
  port security enabled and MTU 1442. Its IPv4 subnet has DHCP enabled. OVN
  controller gateway and OVN metadata agents report alive. These are direct API
  observations; the complete Neutron deployment and backend configuration still
  require operator confirmation.
- No external network is visible. Provider-network support is advertised
  as an extension, but no approved uplink, VLAN allocation or external address
  pool has been established. The active router reports HA enabled; that setting
  alone does not verify a resilient deployment or working external routing.
- One current-project security group contains eleven rules. Two rules allow
  unrestricted traffic out for IPv4 and IPv6. No unrestricted all-protocol
  ingress rule was observed. Tenant isolation and permitted egress need design
  and later validation.
- Cinder returned no populated provider, cipher, key size or control location
  for the default type. Encrypted storage and key custody are unverified.
  Barbican is not advertised. Backup quota does not prove a working backup
  service or recovery procedure.
- A single visible compute host and storage zone do not establish high
  availability, independent failure domains or disaster recovery.

Existing quota values are observations, not approved provisioning profiles:

| Area | Current-project values |
| --- | --- |
| Compute | 10 instances, 20 cores, 51,200 MiB RAM, 100 key pairs, 10 server groups, 10 members per group. |
| Network | 100 networks, 100 subnets, 500 ports, 10 routers, 50 floating IPs, 10 security groups, 100 security-group rules. |
| Storage | 10 volumes, 1,000 GiB total volume capacity, 10 snapshots, 10 backups, 1,000 GiB backup capacity. Per-volume size is reported as `-1`; no finite limit was returned. |

The five public flavors range from one vCPU, 1,024 MiB RAM and 10 GiB disk to
eight vCPUs, 16,384 MiB RAM and 40 GiB disk. Their presence does not prove that
the disabled compute host can schedule them.

### Operator decisions still required

The following facts remain `UNKNOWN / REQUIRES INPUT`: deployed OpenStack
release and deployment method; complete network and storage backends; approved
address ranges and external connectivity; identity and naming standards; approved
image sources; encryption and secret management; backup and retention policies;
logging, monitoring and telemetry integrations; remote state and its access
controls; failure domains, RPO and RTO; platform owners and security requirements.

The discovery phase records these gaps without selecting replacement services
or provisioning around them. Architecture decisions must address them explicitly.

## Prerequisites

Use Python 3.10 or later with the dependency in
[python/requirements.txt](../python/requirements.txt). Keep authentication in an
approved configuration or credential mechanism outside Git. The account should
have read-only access to the required inventory. Some platform-wide facts may
need an operator with the appropriate read permissions.

Select a cloud profile or an environment file explicitly. The utility does not
merge `OS_*` authentication variables into either source. Named profiles use the
SDK's default configuration locations; `OS_CLIENT_CONFIG_FILE` is ignored because
environment-based SDK configuration is disabled. The SDK's general configuration
lookup is described in the
[OpenStack SDK configuration guide](https://docs.openstack.org/openstacksdk/latest/user/config/configuration.html).

HTTPS certificate verification must remain enabled. Configure the approved CA
bundle for a private certificate authority. The utility rejects disabled TLS
verification, persistent authentication caching and vendor hooks. Its own
session keeps token and resource data in memory and does not write a token cache.
It also ignores `.netrc` credentials and environment proxy/CA settings. Set an
approved CA bundle in the selected cloud configuration; this utility does not
support connections that require an environment proxy.

## Local environment file

Use `--env-file .env` to read these required fields:

```text
OPENSTACK_AUTH_URL
OPENSTACK_USERNAME
OPENSTACK_PASSWORD
OPENSTACK_PROJECT_NAME
OPENSTACK_USER_DOMAIN_NAME
OPENSTACK_PROJECT_DOMAIN_NAME
```

`OPENSTACK_HORIZON_URL` may remain in the file for reference. It is not used as an
API endpoint. Unknown fields do not enter the authentication configuration.
Supply a verified region through `--region` when needed.

The reader accepts `NAME=value` assignments, an optional `export` prefix,
whole-line comments and single- or double-quoted values. It does not execute
commands, expand variables or read shell startup files. Unquoted `#`, `$`, `=`
and backslashes are literal; inline comments are not supported. Quoted values
follow standard shell quoting rules without variable expansion. Missing,
duplicate or malformed assignments fail with `INVALID_ENV_FILE` without
printing the affected values.

Keep the file ignored by Git and restrict it to the owner. Request permissions
`0600` with `chmod 600 .env`. The inspected shared volume reports `0700` even
after that request; group and other access are still denied. The utility rejects
any file with group or other permission bits. Use approved storage controls for
credentials beyond this local file.

The file is read directly into memory; it does not need to be sourced into a
shell. It is a retained local configuration file, not a temporary artifact, and
must be removed when the connection is no longer needed.

## Run discovery

Run these commands from the repository root using an environment with the SDK:

```sh
python3 -B python/discovery/discover.py --help
python3 -B python/discovery/discover.py --cloud dccloud --summary
```

On the inspected workstation, use the existing CLI interpreter:

```sh
/Library/Frameworks/Python.framework/Versions/3.13/bin/python3 -B \
  python/discovery/discover.py --cloud dccloud --summary
```

To use the local connection fields instead:

```sh
/Library/Frameworks/Python.framework/Versions/3.13/bin/python3 -B \
  python/discovery/discover.py --env-file .env --summary
```

`--cloud` and `--env-file` cannot be combined. The environment-file mode disables
clouds.yaml loading and uses the standard password authentication plugin with
only the supplied fields. No credentials from a named profile are merged into it.

Without `--allow-http`, the current sources stop before authentication. Prefer a
verified HTTPS endpoint. When HTTP is explicitly approved for the run, that flag
permits unencrypted authentication and API traffic. It must not be added merely
to make a failed check pass. The validated command for this phase was:

```sh
/Library/Frameworks/Python.framework/Versions/3.13/bin/python3 -B \
  python/discovery/discover.py --env-file .env --region RegionOne \
  --allow-http --summary --timeout 5 --max-items 1000
```

Use `--region` only for a verified region. The default request timeout is ten
seconds; `--timeout` accepts 1–60 seconds. The utility disables connection and
status retries, automatic retries after an authentication failure, and redirects.
An unexpected destination introduced by version discovery or pagination is
blocked unless its origin was approved from the selected configuration/catalog.

`--max-items` limits records per inventory section to 100 by default and accepts
1–1000. The utility checks one extra record to identify truncation. A truncated
section is incomplete and needs a deliberate rerun or operator input.

Regions, roles, role assignments, network extensions, agents and compute/Magnum
service lists use the outer record bound without sending a server `limit`. The inspected SDK otherwise adds
unsupported limits or synthesizes repeated marker requests on these APIs.
Response byte size is not bounded; an API may return a complete collection in
one response. Supported server next links remain enabled. SDK 4.9 ignores
dictionary-form `links.next` pagination, so a non-null link in that form stops
the section with `UNSUPPORTED_PAGINATION`. Earlier sections and pages remain
available; the triggering page is not added. A larger inventory on such an API
requires a separately validated collection method.

## Read the report

Summary output includes service types, inventory counts, statuses and unresolved
operator questions. It excludes resource records, identifiers and endpoint URLs.

Omit `--summary` only when resource details are needed. Detailed output includes
allowlisted IDs, names, CIDRs, sanitized advertised catalog URLs, security rules, quotas,
flavors, image attributes and volume encryption metadata. Treat it as private
infrastructure information. Do not send it to shared logs or commit it to Git.

The utility never reports credentials, tokens, private keys, server userdata,
image locations, arbitrary properties or descriptions, secret payloads, raw
responses, exception messages or tracebacks. URLs in detailed output have
userinfo, query strings and fragments removed.

| Status | Meaning |
| --- | --- |
| `OK` | The request completed. An empty list means no records were returned within this account's view. |
| `NOT_ADVERTISED` | The service was not advertised to this caller. This does not prove it is absent from the platform. |
| `NO_SELECTED_ENDPOINT` | No endpoint matched the configured region and interface. |
| `ACCESS_DENIED` | The API refused the read. Its facts remain unknown. |
| `AUTHENTICATION_FAILED` | Authentication failed; following requests stop. |
| `NOT_FOUND` | The endpoint or resource was not found. This is not proof that a capability is disabled. |
| `NO_PROJECT_SCOPE` | A project-specific request could not run without a verified project scope. |
| `NOT_CHECKED` | A preceding authentication failure prevented the request. |
| `DISABLED_BY_CONFIG` | Local configuration disabled the service. |
| `REQUEST_TIMEOUT` / `REQUEST_FAILED` | The request could not establish the facts. |
| `TRANSPORT_POLICY_BLOCKED` | A request attempted an unapproved destination, transport or write operation. |
| `UNSUPPORTED_PAGINATION` | A server next-link format cannot be followed safely by the inspected SDK; the section is incomplete. |
| `PARTIAL` | Some dependent inventory could not be collected. |

Preflight failures include `HTTP_REQUIRES_APPROVAL`, `TLS_VERIFICATION_REQUIRED`,
`INVALID_ENDPOINT`, `INVALID_SERVICE_TRANSPORT`,
`PERSISTENT_AUTH_CACHE_NOT_SUPPORTED`, `VENDOR_HOOK_NOT_SUPPORTED`,
`SDK_NOT_INSTALLED`, `INVALID_ARGUMENTS` and `INVALID_ENV_FILE`.

Exit code `0` means all attempted supported sections completed without
truncation. It does not establish every platform capability or production
readiness. Exit code `1` indicates a connection/preflight failure, `2` indicates
an input or dependency problem, and `3` indicates incomplete or truncated
inventory. Facts already collected remain in a partial report where possible.

Authentication requires issuing a token. All other outgoing requests are limited
to GET or HEAD. The request boundary rejects write operations and unexpected
origins, and the underlying HTTP session is closed after the run.

## Coverage and limits

The utility collects advertised services and selected API versions; identity
regions, domains, projects, groups and roles; the current project and its role
assignments; compute zones, visible hosts, aggregates, flavors and quotas;
network extensions, zones, visible networks and subnets; current-project routers,
floating IPs, security groups, rules and quotas; visible image attributes;
storage zones, types, quotas and encryption metadata; and available load-balancer
provider/quotas and DNS zones; and visible Magnum services, clusters and cluster
templates. Nova compute-service state and current project compute/storage quota
usage supplement the capacity checks.

Magnum list fields omit certificate data, kubeconfig, proxy settings, arbitrary
labels and status reasons. A cluster's API status does not verify Kubernetes
health. Successful empty lists do not establish the absence of externally
managed clusters. No all-projects option or certificate operation is used.

Identity lists and shared resource lists follow the account's existing visibility.
An administrator may see several projects. The utility does not change scope to
another project or enable an all-projects query to overcome a denial.

The service catalog and API versions do not establish the OpenStack release,
control-plane deployment method, OVN versus OVS, storage backend or HA topology.
A list of images does not establish their approval, patching or scan status.
Catalog advertisement of Barbican does not verify encryption key custody or
permission to use secrets. Horizon and operational platforms may not appear in
the catalog.

Operators must confirm these facts, approved network ranges, identity standards,
image sources, backup and retention policies, logging and monitoring integrations,
remote state, failure domains, security requirements, RPO and RTO. Record missing
facts as `UNKNOWN / REQUIRES INPUT`; do not fill them with assumptions.

## Validate and clean up

The offline tests need the same SDK environment and do not contact the cloud:

```sh
python3 -B -m unittest discover -s tests -p 'test_*.py' -v
```

The tests cover output filtering, URL sanitization, record limits, partial
failures, scope, summary privacy, interface preferences, argument errors, TLS
checks, authentication caching, redirects and the request guard. They also cover
local environment-file parsing, source separation and cleanup of temporary
fixtures, supported next links and detection of unsupported pagination. All 25
tests passed on the inspected SDK environment. The final live run completed with
exit code `0`: all five attempted services and all 27 inventory sections returned
`OK`, with no truncation at the 1,000-record bound. The three optional service
probes returned `NOT_ADVERTISED`. This verifies discovery reads, not production
readiness or the unresolved operator facts.

The utility creates no files, plans or saved reports. Keep any deliberately
retained detailed report in approved restricted storage with an owner and a
retention period. Remove temporary reports immediately after use. The `-B` option
prevents Python bytecode files. Inspect untracked and ignored repository files
before closing the phase, including filesystem metadata sidecars on shared volumes.
