# Governed identity and project onboarding

The [identity root](../terraform/identity/main.tf) manages approved new projects,
optional new domains, human-access groups, memberships of existing users,
project-scoped grants of existing roles, finite Nova, Neutron and Cinder quotas,
and optional finite Octavia and Designate quotas. Terraform uses two focused
modules because identity objects and regional
quota administration have different ownership and reuse boundaries. Provider
3.4.0 supports their lifecycle. No additional Python identity writer is required.

The root belongs to the platform identity owner. Tenant and application
automation must not receive its credentials or state. It creates no resources
until approved request maps are supplied. Existing projects, domains, users and
roles remain externally owned references; the root does not import or adopt
them. User creation, password management and application-credential issuance
remain with the approved identity system. Their secrets must not enter state.

## Before a cloud-connected plan

The current discovery identity has project roles; domain or system authority
has not been verified. Role names do not establish service permissions. The
identity owner must verify the execution token scope, service policies, role
implications, existing IDs, quota API support and tag support. Use approved
HTTPS endpoints with trusted certificate verification. Discovery's HTTP
exception does not authorize identity administration.

The root requires `execution_evidence`: a concrete approval reference, verified
HTTPS, verified automation scope, whether this is production, and whether
production state controls have been verified. These are operator attestations.
They are input checks, not an approval system or an independent check of the
cloud or backend. Production must use the approved restricted remote backend
with encryption, writer control and tested independent recovery. See
[state handling](state.md).

Keystone objects have one owner across regions. Select one verified region and
one state scope for this identity root. Its service quotas target that region.
Do not create the same projects, domains or groups again in another regional
state. Changing a resource's region can force replacement in the provider.
Additional regional quota ownership requires a separately reviewed root that
uses the quota module with existing approved project IDs and its own backend;
it must not instantiate the identity module again for those objects.

## Module boundaries

The [identity module](../terraform/modules/identity/main.tf) owns domains,
projects, groups, memberships and project-scoped group grants. Its small set of
request and approved-catalog inputs carries the same domain, profile and role
checks as the root, so direct callers cannot omit those controls. Its outputs
provide explicit IDs and restricted plan-review mappings. Do not grant another
team access to the full identity state to obtain these values.

The [quota module](../terraform/modules/quotas/main.tf) accepts approved project
IDs, selected profile aliases, finite profile values, region and execution
evidence. The identity root passes the newly managed project IDs directly to
it. The module can also be reused by a separately approved regional quota owner
without creating or adopting identity objects. It checks finite values and
rejects duplicate project IDs within its regional request.

Both modules declare provider and tool requirements. They contain no provider
configuration, credentials, backend or lockfile. The root supplies the provider
and owns initialization, state, approved configuration and its committed
lockfile. Reusing a module does not approve its cloud changes or establish
permission to manage an existing resource.

## Reviewed request inputs

Supply approved values through a restricted variable file outside Git. Variable
files contain identity IDs and ownership details and should be handled as
restricted operational configuration even though this root accepts no secrets.
The test file contains synthetic fixtures, not a deployment example or approved
cloud profile. No cloud IDs, quotas or naming standards have been inferred from
those fixtures.

| Input | Required content |
| --- | --- |
| `cloud_name`, `region_name` | Explicit approved cloud profile and verified region |
| `execution_evidence` | Concrete request approval and the verified execution prerequisites |
| `approved_domains` | Verified existing domain IDs, keyed by stable snake_case aliases |
| `domains` | Only separately approved new domain names, descriptions and approval references |
| `approved_profiles` | Approved environment, network, security, logging, monitoring and backup references |
| `quota_profiles` | Approved finite compute, network and storage limits with their review reference |
| `quota_capabilities` | Verified optional quota APIs, permission and service availability, with their evidence reference |
| `projects` | Approved name, description, domain and quota references, ownership and operational profiles |
| `approved_users` | Verified existing user IDs, domains and membership approval references |
| `groups` | Approved new groups and explicitly selected users from the same domain |
| `approved_roles` | Existing project-only non-admin roles with service-policy review evidence |
| `group_grants` | Approved project/group/role combinations and their approval references |

Names are explicit inputs; the root does not generate an environment or naming
standard. Aliases identify request objects in state and must remain stable.
Projects record project, owner, environment, department, application, cost center
and selected profile references as Keystone tags. Tag values are length-limited
and reject surrounding whitespace, commas, slashes and line breaks. The identity
owner must verify the cloud's tag API and policy before planning. Keystone
documents its tag limits in the
[Identity API reference](https://docs.openstack.org/api-ref/identity/v3/).

Profile references describe the approved contract. They do not install logging,
monitoring, backups or a network. Pass the selected references to the relevant
foundation and workload owners, who must validate their implementations and
service integrations.

## Role and membership boundaries

Human access uses managed groups and explicitly selected existing users. Group
membership requires the user and group to belong to the same approved domain.
Grants target managed projects in that domain and approved existing roles.
System, domain, inherited and direct-user grants are not exposed by this root.
Known administrative and manager role names are rejected, as are roles declared
to grant administrative privileges. The identity owner must also inspect role
IDs, implications and service policy: a harmless name does not prove least
privilege. See
[Keystone API protection](https://docs.openstack.org/keystone/latest/admin/service-api-protection.html).

Membership and grant changes remain privileged operations. Inspect the exact
principal, role and project in the restricted plan, including removals, and
obtain approval before execution. This root does not create tenant automation
credentials. Issue and rotate them through the approved credential mechanism,
using the required project scope, a reviewed role subset and defined custody,
expiry and revocation procedures.

## Quota coverage

Every managed project receives all three quota sets in the selected region.
Values must be nonnegative integers; `-1`, null and fractional values are rejected.
There are no default quota profiles or unlimited defaults. A zero limit is an
explicit denial of that allocation, not a missing value.

| Service | Managed fields |
| --- | --- |
| Nova | Instances, cores, RAM in MiB, metadata items, key pairs, server groups and server group members |
| Neutron | Floating IPs, networks, ports, RBAC policies, routers, security groups, security group rules, subnets and subnet pools |
| Cinder | Volumes, snapshots, GiB, backups, backup GiB, per-volume GiB and groups |
| Octavia, when selected | Health monitors, L7 policies/rules, listeners, load balancers, members and pools |
| Designate, when selected | API export size, records per recordset, records/recordsets per zone and zones |

Legacy Nova fixed/floating IP, injected-file and Nova security-group limits are
optional. Select them only after verifying the cloud still supports those quota
fields. Omitted legacy fields remain outside the governed quota contract; no
limit or support is claimed for them. Per-volume-type Cinder quotas and quotas
for other services remain outside this root and need an approved service-specific
contract before workloads depend on them.

Octavia and Designate are absent from a quota profile by default. A non-null
`load_balancing` or `dns` block requires every field to be an explicit finite
integer. It also requires the corresponding `quota_capabilities` service/API
verification flag and a nonblank review reference. Optional quota objects are
created only for projects selecting such a profile; unsupported services never
become prerequisites for core onboarding. Availability and quota policy remain
operator evidence, not an inference from the provider schema. See the
[Octavia quota API](https://docs.openstack.org/api-ref/load-balancer/v2/#quotas)
and [Designate quota administration](https://docs.openstack.org/designate/latest/admin/quotas.html).

Keep optional quota administration in this privileged state. Pass the explicit
finite contract, exact project/region and review reference to the workload owner
using `optional_quota_contracts`, without granting full identity-state access.
Verify actual usage and request headroom before planning optional workloads.
Quota deletion or reset can restore deployment defaults, including unlimited
limits; `prevent_destroy` guards these quota objects as well. A planned reset
requires separate approval and must not be used to resolve a failed deployment.

Quota approvals must consider actual usage, capacity and the ability to lower
limits. Quotas cap allocations; they do not establish schedulable hosts, storage
capacity, encryption, functioning backups or available external networks. The
discovered disabled compute host and unresolved storage controls still block
dependent workload acceptance.

## State and checks

The root contains its own backend declaration and committed provider lockfile.
Its development paths must be separate from the provider, tenant foundation and
workload roots. The shared checkout failed native locking, so initialize this
root only after the state owner has prepared a private local directory and
nonsecret `backend.hcl` with absolute paths. Keep it under an approved location
such as `$HOME/.local/state/openstack-cloud-foundation/identity/<approved_scope>`.
Choose the scope from the approved environment and canonical region. The
operator replaces `<approved_scope>`; it is not an invented cloud value.

With `OPENSTACK_STATE_DIR` set to that prepared owner-only directory and its
`terraform.tfrc` installed as described in the state guide:

```sh
umask 077
: "${OPENSTACK_STATE_DIR:?Set the prepared identity state directory}"
export TF_DATA_DIR="$OPENSTACK_STATE_DIR/.terraform"
export TF_CLI_CONFIG_FILE="$OPENSTACK_STATE_DIR/terraform.tfrc"
unset OS_DEBUG TF_LOG TF_LOG_CORE TF_LOG_PROVIDER TF_LOG_PATH
terraform -chdir=terraform/identity init -input=false -lockfile=readonly -backend-config="$OPENSTACK_STATE_DIR/backend.hcl"
terraform -chdir=terraform/identity fmt -check -diff
terraform -chdir=terraform/identity validate
tflint --chdir=terraform/identity
```

Use the same selected state paths for every subsequent command. Do not inherit
the provider root's working-data directory or backend settings. Offline checks
must use a dedicated temporary source copy, a temporary `TF_DATA_DIR`,
`init -backend=false`, cleared credentials and provider mocks. The
[governance tests](../terraform/identity/tests/governance.tftest.hcl) run plans
only and cover explicit project ownership, finite quotas, group access, an
empty request, optional domains and unsafe input rejection. They make no API
requests and do not prove live RBAC or quota policy. Unsafe-input cases test the
reusable modules directly as well as the root's positive integration. Cases also
check unique user/role ownership and finite optional service quotas with missing
or unsupported values rejected. All seventeen
mocked plan runs passed together with formatting, configuration validation and
lint. Scanning passed its applicable provider-secret check with no parsing
errors; this single check does not establish full identity-policy coverage.

## Review, failure handling and recovery

Create the cloud-connected plan only after the prerequisites above are resolved.
Inspect every creation, update, replacement, membership removal and grant
removal. Use approved review artifact custody and retention; plans can expose
restricted information. Approval to implement the code does not approve those
resource changes.

Domains, projects, groups and quota sets use `prevent_destroy`. An accidental
replacement or removal from the request map fails planning while the resource
block remains present. This guard is not a security boundary and does not
prevent an operator from removing the resource block or changing the lifecycle
rule. Decommissioning requires a concrete reviewed procedure and explicit
approval; never remove the guard merely to make a failed plan succeed.

If authorization or a quota API rejects the request, stop and record the exact
required permission or unsupported field without requesting broader privilege
silently. If an approved operation partially succeeds, retain the state, inspect
the affected APIs under approved read access, and prepare a reconciliation plan.
Terraform execution is not transactional. Do not replay a plan blindly or delete
a partly created project to roll back.

Recover the correct restricted state and execution access before reconciliation.
Terraform can restore approved identity and quota definitions where APIs permit;
it does not recover deleted user credentials, project workloads or application
data. Identity federation, account recovery, cloud services and data restoration
remain with their named owners. RPO, RTO and those named owners remain
`UNKNOWN / REQUIRES INPUT` until agreed and tested.

Provider argument support was checked against the installed 3.4.0 schema. The
maintained provider references describe
[projects and domains](https://github.com/terraform-provider-openstack/terraform-provider-openstack/blob/main/docs/resources/identity_project_v3.md),
[group membership](https://github.com/terraform-provider-openstack/terraform-provider-openstack/blob/main/docs/resources/identity_user_membership_v3.md),
[project role assignments](https://github.com/terraform-provider-openstack/terraform-provider-openstack/blob/main/docs/resources/identity_role_assignment_v3.md),
[Nova quotas](https://github.com/terraform-provider-openstack/terraform-provider-openstack/blob/main/docs/resources/compute_quotaset_v2.md)
and [Cinder quotas](https://github.com/terraform-provider-openstack/terraform-provider-openstack/blob/main/docs/resources/blockstorage_quotaset_v3.md).
