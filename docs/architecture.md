# OpenStack foundation architecture

This design uses the services verified during [environment discovery](discovery.md)
to establish governed tenant provisioning in the existing cloud. It describes
the proposed resource boundaries, controls and implementation order. No
infrastructure is deployed by this document.

The design is ready for review. Deployment settings that have not been supplied
remain `UNKNOWN / REQUIRES INPUT`. Approval of the design does not approve cloud
changes or resolve the missing operational evidence.

## Basis and scope

Discovery on 4 October 2026 verified `RegionOne` and read access to Keystone,
Nova, Neutron, Glance and Cinder. The visible network uses Geneve; OVN gateway
and metadata agents report alive. These findings support designing project
networks, subject to confirmation of the complete backend and approved topology.

On 25 November 2026, `nova-compute` on `dccloud-Precision-7820` (`192.168.88.14`)
was re-enabled, `magnum-external` (`172.29.100.0/24`) and `Octavia` were
verified running, and `Magnum` (`CAPI/CAPO v0.15.2 + ORC`) provisioned
`k8s-apps` (`v1.33.12`). Single-host capacity, encrypted volumes, secret custody,
platform HA, and recovery remain unverified for production. HTTP was used for
lab discovery; future cloud-connected Terraform provisioning requires verified
HTTPS endpoints and an approved automation identity. API version numbers do not
identify the OpenStack release.

This repository will manage approved cloud resources through service APIs.
Platform operators remain responsible for control-plane installation, upgrades,
service policies, compute host maintenance, physical networks, OVN configuration
and storage backends. Enabling the compute host or installing a missing service
requires a separate operator change. The directory name does not prescribe a
hub-and-spoke topology.

Existing projects, networks, images, flavors and volume types remain externally
owned references. Adoption requires verified identifiers, an ownership agreement,
a reviewed import plan and confirmation that the resulting plan preserves them.
An existing resource must have one managing state, if it is adopted at all.

## Provisioning approach

Terraform/OpenTofu will manage resources supported cleanly by the selected
OpenStack provider. The existing Python utility continues to perform read-only
discovery. Later Python work must address a specific validation or operational
need that Terraform cannot reasonably satisfy.

The Terraform roots now compose reusable modules for the approved resource
boundaries. The dashed cloud paths below remain unexecuted. Python discovery
is implemented and was used for read-only inventory. The remote state service
has not been selected.

```mermaid
flowchart LR
    review["Reviewed tenant request"] -.-> tf["Terraform / OpenTofu"]
    credentials["Approved credential mechanism"] -.-> tf
    tf -.-> state["Restricted remote state: decision open"]
    tf -.-> cloud["Existing Keystone, Nova, Neutron, Glance and Cinder"]
    discovery["Python discovery"] -->|Read APIs| cloud
```

The operator requested a module-based implementation. Identity, quotas, private
catalogs, tenant networks, security groups, workloads, load balancing and DNS
have small reusable modules. Roots own providers, backends and approved input
catalogs; modules have no credentials or state backend. Profiles remain plain
reviewed values rather than a separate configuration language or provisioning
service. Exact tool/provider versions come from validated configuration, not
inferred cloud API versions.

The change workflow is formatting, validation, linting, security checks, relevant
tests, plan review, human approval and then apply. CI jobs use the identity and
backend permissions of the intended state scope. Plans remain restricted review
artifacts and are removed when their approved retention ends. Source-check and
gated manual-plan workflows implement those checks. Connected execution remains
disabled until protected settings and backend controls are verified. Apply uses
the native saved-plan command after concrete approval; no workflow automatically
changes resources.

## Ownership and state

Split state by administrator, access scope and resource lifecycle. The following
are ownership categories, not a requirement to create four roots immediately.
Further separation is justified only when access or lifecycle requires it.

| Scope | Proposed owner | Resources and boundary |
| --- | --- | --- |
| Identity and governance | Platform identity owner | Approved domains, projects, group assignments and quota administration. Privileged changes stay separate from tenant credentials. Keystone objects have one owner across regions; regional quotas target explicitly approved regions. |
| Shared platform resources | Relevant network, compute, image or storage owner | Only resources explicitly assigned to this repository. Different administrators may need separate state. Provider uplinks and shared resources are excluded from tenant state. |
| Tenant foundation | Foundation operator for one approved project and region | Tenant networks, subnets, required routers and governed security groups. State and credentials are restricted to that project boundary. |
| Application workload | Application owner | Workload ports, instances and volumes, plus explicitly requested optional services. Workload removal does not remove the tenant foundation. |

Each environment has explicit configuration, credentials and backend access.
Terraform CLI workspaces are not the access boundary between tenants or between
production and other environments. This follows the
[Terraform workspace guidance](https://developer.hashicorp.com/terraform/language/state/workspaces).

Pass a small set of approved identifiers between scopes, using explicit inputs
or provider data sources that the consuming identity can read. Do not grant
application teams privileged state access to obtain a network ID.
`terraform_remote_state` requires access to the full state snapshot even when
only outputs are used, as described in the
[remote-state data source documentation](https://developer.hashicorp.com/terraform/language/state/remote-state-data).

Phase 5 implements local development state under explicit approval. The shared
checkout requires private local state and working-data paths because the shared
volume rejected native locking; see [the state guide](state.md). This exception
allows development to continue and does not satisfy production state controls.

Before production, verify remote state encryption, restricted access, writer
locking, versioning or equivalent recoverable history, backups and restoration.
The production backend, storage location and recovery owner remain
`UNKNOWN / REQUIRES INPUT`.
Do not infer Swift availability from other OpenStack services. A backend without
locking requires an approved exclusive-writer control before adoption. Production
state must never be kept in Git or on an unmanaged workstation.

The state service and its recovery credentials must remain accessible during a
cloud outage. Backend bootstrap must not depend on the tenant infrastructure it
will manage. Backend credentials are separate from cloud credentials and do not
belong in committed backend settings, variable files or command arguments.
Saved plans and state receive the same restricted handling and retention controls.
Marking a value `sensitive` hides normal display but does not remove it from
state or saved plans. Verify the selected tool/provider behavior before accepting
any resource that handles secrets; do not assume write-only or ephemeral support.
See [Terraform sensitive-data guidance](https://developer.hashicorp.com/terraform/language/manage-sensitive-data).

## Identity and access

Propose one project per approved application and environment boundary, inside an
approved existing domain where organizational policy allows it. A new domain is
justified by an identity or delegation boundary, not by the number of teams.
Actual domains, project names, group names and naming standards are
`UNKNOWN / REQUIRES INPUT`.

| Responsibility | Proposed access boundary |
| --- | --- |
| Platform administration | Separately approved system/domain privileges for platform changes; unavailable to tenant automation. |
| Identity administration | Approved domain/project administration and controlled group grants. |
| Network administration | Approved shared/provider connectivity and tenant network governance. |
| Security administration | Reviews access, isolation, encryption and exceptions; resource changes use the relevant owner's scope. |
| Application and developer teams | Approved workload operations in assigned projects, without authority to bypass governed controls. |
| Operators and readers | Required operational actions or inventory reads in assigned scopes; no automatic administrator grant. |
| Automation | A distinct identity for its state scope, required APIs and approved resource lifecycle. |

Map these responsibilities to existing roles only after verifying the cloud's
service policies, token scopes and role implications. Role names alone do not
establish permissions. The current discovery account's project `admin` role does
not prove domain or system authority. The scope distinction is described in
[Keystone API protection guidance](https://docs.openstack.org/keystone/latest/admin/service-api-protection.html).

Prefer group-based human grants where the identity system supports them. Keep
tenant workload automation separate from identities that create projects,
administer quotas or manage shared resources. Test both allowed actions and
denied cross-project or administrative actions before onboarding users.

For project automation, evaluate restricted application credentials with explicit
role subsets, expiry and rotation. They delegate project access and remain tied
to their owning user; they do not replace every domain/system administrative
credential. API access rules require service support and verification.
[Keystone application-credential guidance](https://docs.openstack.org/keystone/latest/user/application_credentials.html)
describes these constraints.

The credential owner must define issuance, restricted custody, rotation,
revocation and recovery of execution access. Keep application credentials
restricted by default; credential-management privileges need a separately
reviewed requirement. Test rotation before retiring the old credential.

Issue and rotate credentials through an approved mechanism outside Terraform
state. The provider's application-credential resource stores its secret in raw
state, including a server-generated secret; it is unsuitable as the foundation's
secret-custody mechanism.
[Provider resource documentation](https://github.com/terraform-provider-openstack/terraform-provider-openstack/blob/main/docs/resources/identity_application_credential_v3.md)
documents this exposure.

Provider authentication must use an explicitly selected approved cloud profile
or supported `OS_*` variables supplied through the approved credential mechanism.
The local `OPENSTACK_*` `.env` is understood by the Python reader only; Terraform
does not automatically parse or translate it. The
[provider configuration reference](https://github.com/terraform-provider-openstack/terraform-provider-openstack/blob/main/docs/index.md)
documents `cloud`/`OS_CLOUD` and standard authentication variables. Keep TLS
verification enabled and HTTP debug logging disabled during normal operation.

## Tenant requests and governance

Tenant onboarding will accept a small reviewed request. It will reference approved
profiles rather than exposing every provider argument to the requester.

| Input | Required decision |
| --- | --- |
| Project and domain | Approved existing references or an approved creation request, with stable identifiers. |
| Region and environment | Verified region and approved environment boundary; `RegionOne` is currently verified. |
| Ownership | Named owner, application, department and cost center; metadata written where supported. |
| Quota profile | Approved finite compute, storage and network limits; optional service quotas only when supported. |
| Network profile | Approved address allocation, segments, connectivity, DNS and MTU requirements. |
| Security profile | Reviewed attached security groups, ingress, egress and administrative access. |
| Operational profiles | Named logging, monitoring, backup, retention and recovery requirements. |
| Workload selections | Approved image, flavor and volume type references when workloads are requested. |
| Optional capabilities | Explicit requirement and verified service, access, provider support and owner. |

Current quotas and public resources are observations, not approved profiles.
Profile values are `UNKNOWN / REQUIRES INPUT`. Reject unlimited defaults,
unapproved CIDRs, arbitrary administrative roles and unrestricted traffic.
Validate ownership, quota headroom and capability requirements before planning.
Quotas limit allocation; they do not establish schedulable capacity.

Terraform records the reviewed baseline. It does not by itself prevent a user
with API permissions from changing it. The enforcement point must be explicit:

| Control | Enforcement and evidence needed |
| --- | --- |
| Project separation | Service authorization and token scope; negative RBAC tests across projects. |
| Resource ceilings | Verified service quota APIs and finite approved profiles. |
| Network and security policy | Neutron policy, port configuration and traffic tests; permission tests for changing groups, shares and port security. |
| Image/flavor/storage approval | Controlled visibility/access where supported, approved selections and checks for bypass permissions. |
| Change ownership | State/backend access controls, reviewed plans, deployment approvals and drift checks. |
| Exceptions | Named approving owner, exact scope, expiry and reviewed remediation. |

If the available service policy cannot enforce a required restriction, record the
gap and obtain an operator solution or approved operating restriction. Do not
describe configuration checks as a platform-enforced security boundary.

## Networking and isolation

Propose private project networks for approved security segments. Create a router
only when the approved profile needs inter-subnet or external connectivity.
External gateways, floating IPs, SNAT and administrative entry points remain
unselected until an approved external network and routing arrangement are verified.
No working Internet path is assumed.

Shared services require approved endpoints and an explicit traffic contract.
Do not make networks globally shared or attach every tenant to a common transit
network. Any selected cross-project sharing mechanism needs verified service
support, scoped grants and isolation tests. Tenants must not manage provider
uplinks, physical-network mappings or overlay segmentation assignments.

The observed MTU 1442 is evidence about one existing network. The approved
network profile must confirm the actual path and guest MTU; do not apply the
observation to every future network. IPv4/IPv6 allocations, routes, DNS servers
and uplink identifiers remain `UNKNOWN / REQUIRES INPUT`.

Keep port security enabled and attach governed security groups explicitly.
Security groups allow matching traffic at ports; multiple groups add permissions.
A restrictive group cannot cancel permissions from an open group attached to
the same port. Govern every attached group and verify the effective behavior.
See [Neutron networking guidance](https://docs.openstack.org/neutron/latest/admin/intro-os-networking.html#security-groups).

New managed groups must handle automatically created egress rules explicitly.
The provider documents `delete_default_rules`, which defaults to false; verify
the selected version's behavior before defining the managed baseline.
[Security-group resource documentation](https://github.com/terraform-provider-openstack/terraform-provider-openstack/blob/main/docs/resources/networking_secgroup_v2.md)
describes this setting. Existing unrestricted egress requires its own reviewed
change and must not be removed silently during onboarding.

Define required flows before restricting egress:

| Flow | Proposed constraint |
| --- | --- |
| DNS and time | Approved resolvers and time services, with explicit protocols and destinations. |
| Metadata and address configuration | Verified metadata access and required DHCP/IPv6 behavior; test guest initialization. |
| Updates and package access | Approved mirrors or egress service, with explicit destinations. |
| Administration | Approved access path, operators, source and protocol; no public catch-all ingress. |
| Application and shared services | Reviewed source/destination, protocol and port contract. |
| Monitoring and logging | Approved collection direction, destination, transport and identity. |

Default to no approved inbound or outbound application flows until this contract
exists. Verify required service traffic and return traffic rather than relying on
an assumed firewall behavior. Later validation must cover same-project segments,
cross-project traffic, shared services, north-south routing and both IP versions
where used. Security groups alone do not prove routing isolation.

## Compute, images, storage and optional services

Workload provisioning is gated on verified schedulable capacity. The platform
owner must explain the disabled host, establish usable capacity and approve any
remediation. Select flavors from an approved catalog; the five visible public
flavors do not establish suitable performance or availability. Host aggregates
and multiple failure domains are not presumed.

Image approval requires a responsible owner, supported operating system,
provenance, patching, vulnerability checks, visibility and expiry policy. The two
visible public images do not meet that requirement by their existence. Terraform
references approved images; image building/scanning is an existing organizational
process unless separately added to scope.

Storage profiles must identify an approved backend/type, capacity, performance,
encryption, key custody, backup and retention. The visible `__DEFAULT__` type
has no verified encryption configuration and is not selected as an encrypted
production class. Snapshots and backup quota are insufficient recovery evidence.
Encryption keys and restores need verified ownership and operating procedures.

Octavia, Designate and Barbican were not advertised to the discovery account.
Treat load balancing, managed DNS and secret-store integration as independently
gated capabilities. A workload that requires an unavailable capability remains
blocked until it is verified or an existing alternative is explicitly approved.
Do not build a replacement service to satisfy an unresolved dependency.
Heat, Placement and Magnum advertisement does not authorize their deployment or
use; Swift, Manila, Ironic and telemetry also require separate verification.

## Operations and recovery

Integrate with existing organizational logging and monitoring systems. Platform
operators own control-plane audit/API/authentication logs; application owners own
workload logs and metrics. Agree collection, access, alerts, retention and an
incident owner before production onboarding. Central collection, security-event
handling and credential redaction must be verified rather than inferred from
service presence. No monitoring or billing platform is selected in this phase.

Use ownership metadata and available approved usage reports for showback. Verify
telemetry capabilities and the cost policy before calculating charges. The
presence of quotas does not establish usage, pricing or billing accuracy.

| Recovery item | Proposed responsibility and limit |
| --- | --- |
| Configuration and managed resource definitions | Terraform restores approved definitions after state and APIs are recovered; it does not restore application data. |
| State and execution access | Backend owner restores the correct state version, locking and credentials before a reviewed reconciliation plan. |
| Application data and encryption keys | Storage/application/security owners restore tested backups and key access under agreed RPO/RTO. |
| Control plane, network and storage services | Platform operators recover the service infrastructure outside this repository's scope. |
| Procedural recovery gaps | A small Python procedure only if a verified API gap requires it; no recovery utility is implemented now. |

RPO, RTO, failure domains and off-cloud recovery arrangements remain
`UNKNOWN / REQUIRES INPUT`. The observed router HA flag and single storage zone
do not prove resilient infrastructure. Recovery tests and named owners are
required before production readiness can be accepted.

## Decisions and implementation gates

Proposed responsibilities below identify who should supply evidence. Actual
named owners and the outstanding values remain `UNKNOWN / REQUIRES INPUT`.

| Decision | Proposed responsible party | Evidence required before dependent work |
| --- | --- | --- |
| Cloud release, deployment and API policy | Platform owner | Supported deployment details and verified scopes/permissions before cloud-connected implementation. |
| HTTPS and credential mechanism | Platform/security owners | Trusted endpoints/CA and explicit execution identity before cloud-connected plans or changes. |
| Tool/provider compatibility | Infrastructure owner | Tested versions, constraints, lockfile and service catalog compatibility in Phase 4, including Cinder's advertised `block-storage` type. |
| State | Backend/security owners | Approved local development setup in Phase 5; verified remote access, encryption, writer control and independent restoration before production provisioning. |
| Domain/project/naming standards | Identity owner | Approved organization boundaries and grants before Phases 6–8 resource plans. |
| Finite quota profiles | Capacity/application owners | Approved limits and capacity assessment before Phase 9 resource plans. |
| Addressing, routing and security | Network/security owners | Allocations, connectivity and traffic contracts before Phases 10–12 resource plans. |
| Compute and image approval | Compute/image owners | Schedulable capacity and approved catalog before workload validation or deployment. |
| Storage, encryption and secrets | Storage/security owners | Verified storage class, encryption/key custody and recoverable backup before dependent workloads. |
| Optional services | Service/application owners | Availability, permissions and operating agreement before dependent resource plans. |
| Observability, HA and recovery | Operations/platform owners | Integrations, tested failure domains and agreed RPO/RTO before production onboarding. |

Phase 4 introduced provider configuration, version constraints and the lockfile
without resources, an apply or backend bootstrap. Phase 5 adds the explicitly
approved local development state setup. The next phase is Keystone identity
foundation, now included in the operator's approval to implement Phases 6–30
together. Cloud-connected plans remain subject to the applicable decisions above.

Subsequent approved phases establish identity, quotas and networking before
workload onboarding. Each resource change needs a reviewed plan, exact
ownership, known inputs and approval. High-risk identity, routing, deletion,
shared-network, encryption or state changes require approval for that concrete
change even when the implementation phase is authorized.

Validation expands with the implementation: configuration checks first, then
permission and quota checks, effective network/isolation checks, workload
behavior and restore exercises. Design review is not infrastructure validation.
Rollback uses the appropriate reviewed resource change; it does not imply that
an apply is transactional or that deleted data can be recreated from state.

Phase 3 originally introduced this design without runtime code or cloud changes.
The approved batch implements the resource modules and operational procedures;
the outstanding platform facts and live acceptance tests remain explicit gates.
