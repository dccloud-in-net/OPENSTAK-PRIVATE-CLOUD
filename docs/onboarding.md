# Project and workload onboarding

Onboarding starts with an approved request and named owners. The
[identity root](../terraform/identity/main.tf) creates governed projects and
quotas. The [tenant root](../terraform/tenant/main.tf) creates a project network
boundary. The [workload root](../terraform/workload/main.tf) consumes explicitly
handed-over catalogs and composes workload, load-balancing and DNS modules.
Each root has separate credentials and state aligned with its owner.

Terraform manages these resources directly. No additional Python provisioning
service is required. Python supports discovery and read-only operational
verification. Existing projects, networks, images, flavors, volume types, keys
and secret containers remain approved references unless their creating root
explicitly owns them.

## Gather the request

The identity owner approves the actual domain/project structure, existing users
and roles, membership, finite quota profile and automation scope. The network
owner approves reserved addresses, routes and effective traffic rules. The
platform owner approves images, flavors and encrypted storage. Application and
operations owners agree logging, monitoring, backup, retention, RPO, RTO and
recovery responsibilities.

Use [the identity guide](identity.md), [catalog guide](platform.md) and
[network guide](networking.md) for their exact interfaces. Keep requests and
approved variable files outside Git with owner-only access. Do not use synthetic
test IDs, names, quotas, domains or addresses as deployment values. Actual values
remain `UNKNOWN / REQUIRES INPUT` until supplied and verified.

Every operational root requires an approved cloud profile, verified region,
execution evidence and ownership. The execution evidence records an approval
reference, HTTPS and automation-scope verification, production status and
remote-state verification. These are input attestations, not live proof or an
approval system. A project-scoped token must match the requested project.

Use a distinct root/project/region backend scope. The approved local backend is
for development and uses private host storage because the shared drive rejected
locking. Prepare paths through [the state guide](state.md); do not inherit the
provider bootstrap state or another project's working directory. Production
requires verified restricted remote state and tested independent recovery.

## Workload inputs

The workload request selects approved catalog aliases. It does not select
arbitrary infrastructure through an application-facing service.

| Input | Reviewed content |
| --- | --- |
| `project_id`, `region_name`, `cloud_name` | Actual existing project, verified region and approved credential profile. |
| `ownership` | Owner, environment, department, application and cost center. |
| `approved_profiles` | Security/logging/monitoring/backup/recovery references, finite recovery targets and verified capacity, quota, zone mapping, access and recovery ownership. |
| `review_time`, `image_catalog` | Explicit review timestamp; approved private/shared image IDs with patch/scan evidence and expiry after review. |
| `flavor_catalog` | Approved existing flavor IDs, CPU/RAM demand and verified zero `disk_gib`, `ephemeral_gib` and `swap_mb`. |
| `volume_type_catalog` | Existing type IDs with independently verified encryption and backup policy. |
| `network_catalog`, `security_group_catalog` | Actual project network/subnet/group IDs and reviewed CIDRs/rules, handed over by the network owner. |
| `instances` | Names, catalog selections, integer boot sizes, compute/storage zones, failure-domain evidence, existing key pairs and explicit network/security groups. |
| `capacity_limits` | Finite approved remaining instances, vCPUs, RAM, volume count and GiB allocated to this request. |
| `data_volumes` | Optional persistent volumes with explicit size/type/zone and known target instances. |
| `require_high_availability`, `server_group_name` | Optional strict anti-affinity with an approved group name and verified independent zones/failure domains. |
| `optional_service_quotas` | Optional finite privileged quota contracts for the exact project/region, with a review reference, current headroom and DNS reservations. |

Reserved fixed addresses also need approval for gateway, pool and existing-port
conflicts. The module checks that requested fixed addresses are usable, inside
the approved subnet and unique within its request. API capacity limits and zone
names alone do not establish schedulable resources or physical independence.

Boot volumes use approved encrypted Cinder types and images. Instances boot from
those volumes, which are retained on termination. Persistent data volumes,
attachments, ports and instances have destruction guards. The module does not
configure Cinder encryption, issue keys or implement backups. Operators must
verify actual type/volume encryption and prove data/key restoration. Current
discovery has no usable compute host and unverified encryption, so workload
deployment acceptance remains open.

Only existing key-pair references are accepted. Private keys, passwords,
application-credential secrets and guest secret payloads must stay in the
approved external credential mechanism. Deliver application configuration and
collector agents through the organization's existing approved system.

## Optional load balancing and DNS

Optional maps are empty by default. Enable a service only after verifying its
availability, API policy, finite privileged quota contract and remaining
headroom. Pass reviewed quota evidence explicitly from the identity owner;
workload automation must not gain quota-administration privileges.

`load_balancers` requires approved Octavia and Barbican support, an approved
provider/zone, project network/groups, restricted client CIDRs and known workload
members. It uses a TLS listener and HTTPS backend pool with approved existing
secret references. The listener accepts an approved PKCS12 secret reference or
a verified legacy certificate-container reference; the backend CA uses a PEM
CA-bundle secret reference. No secret material is supplied. References must use
HTTPS without embedded credentials, query strings or fragments. The
[Octavia API reference](https://docs.openstack.org/api-ref/load-balancer/v2/index.html)
describes these formats. Verify backend certificate behavior, listener TLS,
health checks and actual permitted flows.

`dns_zones` creates only approved new primary zones. Authority ownership and
Designate service/policy must be verified. `dns_records` manages reviewed A,
AAAA or CNAME records inside those zones with bounded TTLs. Existing zones are
not adopted. No arbitrary TXT secret payload is accepted. Names, addresses and
authority come from the approved request.

Discovery did not advertise these optional services. Provider support does not
establish that they are available or permitted in this cloud.

The optional quota contracts include their privileged `review_reference`, exact
`project_id` and `region`, and finite limits. Load balancing accounts for load
balancers, listeners, pools, members and health monitors in this request. DNS
also reserves recordsets and records created by the service itself through
`reserved_recordsets_per_zone` and `reserved_records_per_zone`. Obtain those
actual reservations and remaining headroom from the DNS and quota owners; do
not infer them from synthetic tests or zero defaults. At least two recordsets
are reserved for SOA and NS. A zero managed-record reserve is accepted only
when the deployed Designate version is verified to exclude those records from
its record quota. Request arithmetic is a guardrail, not a current usage query
or enforcement test.

## Plan, deploy and accept

Run the isolated source checks, then generate a restricted connected plan only
after all selected prerequisites are resolved. Review creations, updates,
replacements and removals with the relevant owners. Keep plan artifacts private
and obtain approval for the concrete saved plan. Follow [the CI and deployment
guide](cicd.md) for the exact commit, backend, provider and plan custody.

After the operator applies the approved plan, verify actual token scope, resource
ownership, effective RBAC, quota enforcement, routing, packet isolation, image
selection, encryption, logging/alerts and backup recovery. The
[operations guide](operations.md) describes the read-only audit and its limits.
The [readiness matrix](readiness.md) remains open until live acceptance evidence
is recorded.

On failure, stop, retain restricted state and inspect the actual partial result.
Review a new reconciliation plan rather than deleting resources or blindly
replaying a plan. Terraform execution is not transactional. Application rollback
and restoration follow [the recovery guide](recovery.md), with separately approved
changes and tested data/key backups.
