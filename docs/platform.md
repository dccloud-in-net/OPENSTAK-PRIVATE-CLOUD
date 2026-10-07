# Shared compute, image and storage catalogs

The [platform root](../terraform/platform/main.tf) calls the
[catalog module](../terraform/modules/catalog/flavors.tf) to manage newly approved
private flavors, private image registration, private volume type definitions and
explicit project access. The module forms one shared-catalog ownership boundary;
its resource files separate compute, images and storage without nested wrappers.
The root owns credentials, region, backend and lockfile. The module has no backend
or authentication configuration and preserves the same input controls for direct
callers. Terraform is suitable because the selected provider manages these
resources directly. The default declarations are empty. Existing catalog objects
remain references and are not imported, adopted, replaced or removed.

Provider support was checked against the installed OpenStack provider 3.4.0
schema. This root does not create compute hosts, host aggregates, failure domains,
storage backends, encryption keys, secret payloads or application credentials.
Those boundaries need verified operator ownership and separate changes.

## Inputs and ownership

| Input | Required evidence |
| --- | --- |
| `cloud_name`, `region_name` | Approved credential profile, trusted HTTPS catalog endpoints and verified region. |
| `execution_evidence` | Approval reference and operator attestations for HTTPS, execution scope and, for production, verified remote state. Flags record a decision; they do not perform the checks. |
| `ownership` | Approved project, owner, environment, department, application and cost center for any nonempty declaration. |
| `capabilities` | Verified API availability, policy permission and metadata compatibility for each selected catalog. No capability defaults to available. |
| `flavors` | Approved finite CPU/RAM/disk values and a nonempty set of verified project IDs. Extra scheduling specifications require separate verification. |
| `images` | Approved immutable staged bytes, independent SHA-256, credential-free HTTPS provenance, raw/qcow2 format, minimum resources, scan/patch/approval references and expiry. |
| `volume_types` | New approved private type name, description, verified backend and explicitly approved additional specifications. No project grant is made during creation. |
| `volume_type_access` | Independently verified existing private encrypted type and project IDs, backend, encryption provider, cipher, key size, control location and evidence reference. |

Ownership and the execution approval reference are stored as `foundation:`
metadata where the catalog API supports it.
These keys are maintained by this root and cannot be overwritten by additional
specifications. They record accountability and do not enforce authorization.
Confirm that deployment policy accepts this namespace before enabling a catalog.
Do not place credentials, keys, tokens, sensitive report contents or other secrets
in names, metadata, references or variable files.

## Flavor governance and capacity

Every managed flavor has `is_public = false`. The access resources grant only the
explicit project set. Disk size zero is allowed for an approved boot-from-volume
profile; CPU and RAM must be positive integers. Ephemeral disk and swap default
to zero. Additional specifications have no invented NUMA, CPU, aggregate or
availability settings. The provider supports private flavors and project access;
see its [flavor reference](https://raw.githubusercontent.com/terraform-provider-openstack/terraform-provider-openstack/v3.4.0/docs/resources/compute_flavor_v2.md).

Private visibility is a catalog access control. It is not an admission control
for arbitrary flavors a privileged user may create. Verify service policy and
negative access tests with the actual automation and tenant identities.

The discovered disabled compute host and unavailable compute zone remain blockers
for workload deployment. A flavor does not prove schedulable capacity, host
availability, workload placement or independent failure domains. The compute
owner must verify capacity and approved placement before a cloud-connected plan.

## Image pipeline and registration

The existing image pipeline owns download, signature/provenance verification,
patching and vulnerability review. Stage its approved immutable artifact outside
Git with restricted access and an agreed retention period. Supply the independently
approved SHA-256 and clean HTTPS provenance URL. Signed query strings, embedded
credentials and source authentication fields are deliberately unsupported.

Terraform checks the staged file's SHA-256 before upload and rejects expired
approval. It uploads those bytes through `local_file_path` with upload checksum
verification enabled. No provider download cache, decompression or server-side
web download is used. The image is private, protected and hidden. Metadata records
the approval, scan, patch, provenance, checksum, expiry and accountable owner.
See the provider's [image reference](https://raw.githubusercontent.com/terraform-provider-openstack/terraform-provider-openstack/v3.4.0/docs/resources/images_image_v2.md).

Keep the staged artifact immutable between plan review and execution; compare its
digest again before an approved apply. The checksum check proves byte identity,
not authenticity, absence of vulnerabilities or that the guest boots correctly.
The URL is an evidence reference, not a request made by this configuration.
Expiry prevents new registration; it does not remove an existing image or shut
down workloads. The image owner reviews expiry and proposes any retirement.

An image remains owned by the authenticated project. This root does not share it
with other projects or publish it. Tenant workloads must use an image visible to
their own approved project. A separately reviewed sharing workflow is necessary
when image ownership and consumption belong to different projects.

## Storage creation, encryption and access

New volume types are private and select only a verified backend name. This stage
does not grant project access. The type's additional specifications must come
from the storage owner's tested backend policy. Type creation does not configure
encryption, backups or data replication.

OpenStack provider 3.4.0 has volume type and type-access resources but no type
encryption resource or encryption block. This limitation is visible in the
[versioned provider resource map](https://raw.githubusercontent.com/terraform-provider-openstack/terraform-provider-openstack/v3.4.0/openstack/provider.go).
Do not encode an encryption promise in arbitrary extra specifications or treat
private visibility as encrypted storage.

The storage and security owners perform the approved Cinder encryption setup
outside Terraform. They must supply the supported backend, encryption provider,
cipher, key size, control location and approved key-management integration before
that change. Use the deployed version's documented Cinder interface and change
approval; no cipher or key size is selected by this repository. Cinder's
[encryption API](https://docs.openstack.org/api-ref/block-storage/v3/#volume-type-encryption-types-encryption)
is the relevant operator interface.

After setup, independently read the exact type's private visibility, backend and
encryption definition with approved read-only access. Record that evidence and
the required key-custody/backup/restore tests. Only then add `volume_type_access`
with the verified existing type ID and explicit project ID. This separate stage
manages the grant without adopting or changing the existing type. The input flags
are operator attestations; repeat the actual checks before execution because
the type could change after discovery.

Creating a type without an access grant is a staging boundary, not an absolute
security barrier: privileged users and the creating project's service policy may
still allow use. Do not select the staged type in workload profiles until
encryption and access have been verified.

Confirm that key access, encryption at the chosen layer, snapshot behavior,
off-device backups, retention and a real restore meet the approved RPO and RTO.
A Cinder snapshot or an encryption definition alone proves neither backup nor
recovery. The currently observed default type has no verified encryption policy
and is not automatically approved for workloads.

## Execution and verification

Select a separate private state and working-data directory for this root. The
shared checkout does not support native local locking. Follow the
[state guide](state.md), using a distinct `platform` state location and backend
settings; never reuse the provider, identity, tenant or workload state file.
Local state is approved for development only. Verified production remote state,
credential custody and HTTPS remain prerequisites for production execution.

Initialization uses this root's committed lockfile. Formatting, validation,
TFLint, security checks and provider-mocked tests run in a disposable copy with
an isolated `TF_DATA_DIR` and `init -backend=false`. They must not inherit an
active state directory or runtime backend settings. The test fixture bytes,
names, IDs, regions and evidence references are synthetic and used only by the
mock provider. No test authenticates to a cloud or executes a real apply.

Use approved variable files outside Git and the appropriate reviewed plan
workflow for cloud execution. Inspect the plan for only the selected new catalog
resources and grants, review capacity and policy evidence, and obtain approval
for the exact change before execution. Apply, import, destroy and state migration
are not validation commands. No cloud plan or resource change was executed while
implementing this root.

All managed catalog objects and grants have `prevent_destroy`. Changes that
require replacement or access removal must stop for the relevant owner's review.
This safeguard is configuration-based and does not protect objects if their
resource block is removed from source or if someone changes them directly through
an API. Inspect every destructive plan. For image retirement, Glance protection
also needs its own explicitly approved operator procedure.

Keep state, saved plans, variable files and staged image artifacts restricted.
Remove disposable checks, provider working data and reviewed plans when their
approved retention ends. Retain only the active runtime package/state artifacts
with documented custody. Rollback requires a reviewed corrective plan; Terraform
does not restore image bytes, encrypted data or lost keys from state.

## Present limits

The catalog definitions and local mock checks can be complete while deployment
readiness remains unresolved. Named owners, approved catalog values, active
compute capacity, trusted endpoints, provider/service policy compatibility,
encrypted backend operation, tenant access, restore evidence and production state
are still `UNKNOWN / REQUIRES INPUT` until supplied and verified. Secret issuance
and rotation remain outside state through the approved credential mechanism.
