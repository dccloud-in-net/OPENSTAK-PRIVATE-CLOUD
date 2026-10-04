# Implementation phases

Work proceeds one phase at a time. Each phase needs explicit approval before it
starts. Approval of the roadmap does not authorize provisioning or all remaining
phases. A high-risk infrastructure action needs approval for the concrete change.

Phases 1–5 are complete for the approved development scope. Read-only discovery,
architecture, provider setup and local state have been reviewed. Production
remote state and unresolved operator facts remain implementation gates. All later
phases await approval and their prerequisites. No infrastructure has been provisioned.

## Roadmap

| Block | Phase | Purpose | Status |
| --- | --- | --- | --- |
| Repository foundation | 1 | Repository inspection and working rules | Complete; next phase approved |
| Discovery and architecture | 2 | OpenStack environment discovery | Complete; operator decisions recorded |
| Discovery and architecture | 3 | Architecture and design | Complete; design reviewed, operator decisions open |
| Infrastructure and state | 4 | Terraform/OpenTofu provider setup | Complete; configuration checks passed, cloud operations untested |
| Infrastructure and state | 5 | Remote state and bootstrap | Complete for approved local development; production remote state deferred |
| Identity and tenants | 6 | Keystone identity foundation | Not started |
| Identity and tenants | 7 | Domains and projects | Not started |
| Identity and tenants | 8 | RBAC and access governance | Not started |
| Quotas | 9 | Quota profiles | Not started |
| Networking and isolation | 10 | Network architecture | Not started |
| Networking and isolation | 11 | Tenant network factory | Not started |
| Networking and isolation | 12 | Security groups and tenant isolation | Not started |
| Compute, storage and secrets | 13 | Compute and flavor governance | Not started |
| Compute, storage and secrets | 14 | Image governance | Not started |
| Compute, storage and secrets | 15 | Storage governance | Not started |
| Compute, storage and secrets | 16 | Encryption and secrets | Not started |
| Load balancing and DNS | 17 | Load balancing | Not started |
| Load balancing and DNS | 18 | DNS | Not started |
| Observability and showback | 19 | Logging and monitoring integration | Not started |
| Observability and showback | 20 | Security monitoring | Not started |
| Observability and showback | 21 | Showback and FinOps | Not started |
| Availability and recovery | 22 | High availability | Not started |
| Availability and recovery | 23 | Disaster recovery | Not started |
| Workloads and operations | 24 | Workload onboarding and factory | Not started |
| Workloads and operations | 25 | Python operational utilities | Not started |
| Verification and handover | 26 | Validation and testing | Not started |
| Verification and handover | 27 | Security scanning | Not started |
| Verification and handover | 28 | CI/CD | Not started |
| Verification and handover | 29 | Drift detection and operational checks | Not started |
| Verification and handover | 30 | Production readiness and handover | Not started |

## Phase 1 record

The objective is to establish a small repository with clear working rules and an
implementation sequence. This phase requires documentation and repository
configuration rather than Terraform or Python runtime code.

Inspection found an empty directory, no Git repository, no inherited working
rules, and no existing resources, modules, utilities or documentation to reuse.
Git, Python, Terraform, the OpenStack CLI, TFLint and Checkov were available on
the local PATH. OpenTofu was not available on the PATH. Compatibility and cloud
access remain unverified.

The maintained files are `AGENTS.md`, `README.md`, `.gitignore` and this phase
register. Local Git is initialized on `main`, without a remote or commit. Git
metadata is part of the repository foundation; it is not a temporary artifact.
No credential file or infrastructure resource was created.

The following checks passed:

- In-memory document checks: four maintained files, three valid local links,
  all 30 phases in order, plain language, final newlines and balanced code fences.
- `git diff --no-index --check`: no whitespace errors in any maintained file.
- `git check-ignore --no-index --stdin`: 35 credential, state, plan, cache and
  scratch paths ignored; 12 source, lockfile and sanitized example paths retained.
- A read-only engineering review checked working-rule coverage, approval gates,
  security requirements and the roadmap. Missing ignore patterns were corrected.

The checks run through standard input and do not create test files or Python
bytecode. The shared volume generated 32 macOS metadata sidecars during file and
repository creation. These development artifacts were removed. Cleanup
verification passed: the complete repository, including Git metadata, has no
remaining sidecars, temporary files, credentials, plans or state.

Terraform/provider, Python utility and live infrastructure validation do not
apply yet. No cloud access, provisioning, security-group change or state operation
was performed during Phase 1. Approval to start Phase 2 followed its handover.

## Phase 2 record

PHASE: 2 — OpenStack environment discovery. Complete, with operator decisions
recorded.

OBJECTIVE: Establish the available services and current account's inventory before
designing infrastructure.

DISCOVERY: Authentication through the existing `.env` succeeded after explicit
HTTP approval. `RegionOne`, Keystone, Nova, Neutron, Glance and Cinder were
verified. All 27 attempted inventory sections completed without truncation.
The only visible compute host is disabled, no external network is visible and
volume encryption is unverified. See [the discovery guide](discovery.md) for API
versions, counts, quota observations and outstanding operator decisions.

IMPLEMENTATION: Python.

WHY: Discovery is a read-only procedural task. It does not need Terraform state
or managed resources. The installed OpenStack SDK provides the necessary APIs.

FILES CREATED:

- [Discovery utility](../python/discovery/discover.py).
- [Dependency declaration](../python/requirements.txt).
- [Offline tests](../tests/test_discovery.py).
- [Discovery guide](discovery.md).

FILES MODIFIED: `README.md`, `.gitignore` and this phase register. The pre-existing
ignored `.env` entries were preserved; owner-only access was requested and
verified as reported by the shared volume.

TEMPORARY FILES/FOLDERS CREATED: Synthetic environment-file fixtures in automatic
temporary directories and macOS metadata sidecars generated by the shared volume.
No credential copies, saved reports, plans, state, downloads or debug files were
created. Live inventory and diagnostic results stayed in memory.

TEMPORARY FILES/FOLDERS CLEANED: Test fixture directories were removed by their
context managers. Generated metadata sidecars were removed before handover.

CLEANUP VERIFICATION: PASS. No temporary reports, fixtures, bytecode, plans,
state or sidecars remain. The permanent local `.env` is intentionally retained,
ignored by Git and restricted to its owner.

GIT STATUS: Local `main`, no commit or remote. Eight maintained project files
are untracked. `.env` is ignored. Review and stage maintained files when preparing
the first commit; the credential file must remain outside version control.

KEY CHANGES: Explicit connection-source selection, safe environment-file parsing,
bounded inventory, allowlisted output and fixed error categories. The request
boundary blocks writes, redirects, unapproved origins and disabled TLS
verification. Unsupported server pagination is reported as incomplete. SDK
pagination faults found during live discovery were corrected without broader
privileges or cloud changes.

VALIDATION: Twenty-five offline tests passed, including actual-SDK pagination
regressions and the dictionary-next-link safety check. The documented live command
completed with exit code `0`, five reachable services and all 27 inventory
sections `OK`; Octavia, Barbican and Designate returned `NOT_ADVERTISED`. Syntax,
document links, terminology, whitespace and repository hygiene checks passed.

SECURITY REVIEW: Read-only review findings were addressed. Credential contents,
tokens, raw responses and exception messages were not displayed or saved.
The existing account carries an administrator role in its current project; the
utility's request guard still permits only token issuance and inventory reads.
No infrastructure or identity changes were made.

RISKS: HTTP traffic is unencrypted despite approval for this phase. Compute
capacity, external connectivity, encrypted storage, image governance, service
ownership, remote state, observability and recovery remain unresolved. Catalog
and quota observations do not establish production readiness.

HUMAN ACTION REQUIRED: Review the findings, provide the outstanding operator
facts and explicitly approve Phase 3. No credential values belong in the review.

NEXT PHASE: 3 — Architecture and design. Approved after Phase 2 handover.

## Phase 3 record

PHASE: 3 — Architecture and design. Complete; the design and engineering review
are available for human review. Deployment decisions remain open.

OBJECTIVE: Define a maintainable foundation from the verified cloud services,
with explicit ownership, security boundaries and implementation prerequisites.

DISCOVERY: Phase 2 evidence was reused. No further cloud or credential-content
reads were needed. The existing repository has a working discovery utility and
tests, but no Terraform roots or modules. Disabled visible compute, missing
external connectivity and unverified encryption/recovery constrain the design.
Existing naming, address allocations and state standards have not been supplied.

IMPLEMENTATION: Documentation only; no runtime code is required in this phase.

WHY: Architecture establishes resource ownership and operational decisions before
provider or resource configuration is introduced. Terraform remains the primary
planned infrastructure tool; the existing Python discovery utility is retained.

FILES CREATED: [Architecture design](architecture.md).

FILES MODIFIED: `README.md` and this phase register.

TEMPORARY FILES/FOLDERS CREATED: macOS metadata sidecars generated by document
edits and repository metadata. No scratch files, reports, credential copies,
plans, state, test fixtures or downloaded artifacts were created.

TEMPORARY FILES/FOLDERS CLEANED: Generated filesystem metadata sidecars removed.
Document checks ran in memory without bytecode or saved test output.

CLEANUP VERIFICATION: PASS. Only nine maintained project files, the intentionally
retained ignored `.env` and permanent Git metadata remain. No unnecessary
temporary artifacts or sidecars remain.

GIT STATUS: Local `main`, no commit or remote. Nine maintained files are
untracked; `.env` remains ignored. The three files changed in this phase are
listed above. Existing runtime code and local connection entries were preserved.

KEY CHANGES: Proposed state boundaries for identity/governance, shared platform
resources, tenant foundations and workloads. Project-scoped automation, explicit
security enforcement, controlled onboarding inputs, optional-service gates and
separate infrastructure/data/platform recovery responsibilities are documented.
No actual CIDRs, resource IDs, naming standards or backend settings were invented.

VALIDATION: Document links, all 30 roadmap phases, final newlines, terminology,
code fences, table structure and whitespace checks passed. Architecture and
security review and a separate provider/state integration review passed.
Technical claims were checked against official OpenStack, provider and Terraform
documentation. Runtime tests and infrastructure validation were not rerun for
this documentation-only change.

SECURITY REVIEW: No remaining actionable design findings. State and plan
sensitivity, credential custody, additive security groups, default egress,
service-policy enforcement and concrete-change approvals are explicit. The
document makes no claim that these controls have been deployed or validated.

RISKS: Unknown platform deployment/policies, HTTPS endpoints, approved identities,
state service, tenant standards, addressing, schedulable capacity, encrypted
storage, observability and recovery still block their dependent cloud work.
Completing the design does not satisfy those implementation gates.

HUMAN ACTION REQUIRED: Review [the architecture](architecture.md), supply any
existing standards and approve Phase 4. Values that are still undecided can
remain open for offline provider setup, but must be resolved before their
dependent resource plans or changes.

NEXT PHASE: 4 — Terraform/OpenTofu provider setup. Approved after Phase 3 handover.

## Phase 4 record

PHASE: 4 — Terraform/OpenTofu provider setup. Complete; connected execution
remains gated by the architecture prerequisites.

OBJECTIVE: Establish the minimum provider configuration, tested tool versions
and generated dependency lockfile before introducing state or managed resources.

DISCOVERY: Terraform 1.14.3, TFLint 0.61.0 and Checkov 3.2.500 were already
available. The published OpenStack provider 3.4.0 supports the configured
arguments. No earlier Terraform implementation existed to reuse. OpenTofu was
unavailable. Cloud compatibility, backend decisions and automation identity
approval remain unverified; no further cloud reads were required.

IMPLEMENTATION: Terraform.

WHY: Native provider requirements and configuration express this work directly.
No new Python utility, module, wrapper or runtime dependency is required.

FILES CREATED: `terraform/provider/versions.tf`, `providers.tf`, `variables.tf`,
`.terraform.lock.hcl`, `.tflint.hcl` and [the provider guide](terraform.md).

FILES MODIFIED: `README.md` and this phase register.

TEMPORARY FILES/FOLDERS CREATED: Dedicated temporary directories for source
copies, provider download and initialization metadata, a Terraform CLI
configuration and an empty Checkov configuration. Focused source-scan copies
were also temporary. The shared volume generated macOS metadata sidecars.
No credential copies, state, plans, saved reports or debug logs were created.

TEMPORARY FILES/FOLDERS CLEANED: Context managers removed the temporary
directories and all their downloads/configuration on success and failure.
Generated metadata sidecars were removed. The generated provider lockfile is
maintained project configuration and is intentionally retained.

CLEANUP VERIFICATION: PASS. No temporary directories, provider cache, reports,
state, plans, bytecode or sidecars remain. Fifteen maintained project files,
the intentionally retained ignored `.env` and permanent Git metadata remain.

GIT STATUS: Local `main`; the maintained project and generated provider lockfile
form the initial versioned baseline. `.env` remains ignored. No remote is
configured. Only the six added provider/documentation files and two modified
documents belong to this phase.

KEY CHANGES: Exact OpenStack provider selection, a constrained Terraform minor
series, required cloud profile and region, certificate verification, configured
HTTP logging disabled, delayed authentication and local lint rules. No backend,
resource, data source or output was added. No cloud settings were guessed.

VALIDATION: `terraform init -backend=false -input=false` installed and verified
the published provider; read-only lockfile initialization succeeded.
`terraform fmt -check -diff` passed. `terraform validate -json` reported valid
configuration, zero errors and zero warnings. Installed-schema inspection
confirmed all six provider arguments. TFLint reported zero issues/errors.
Checkov passed its one applicable no-hardcoded-provider-secret check with zero
failures, skips or parsing errors. A complete source-copy scan confirmed that
result without installed plugins. Documentation, whitespace, ignore rules and
repository hygiene checks passed. Existing Python code was unchanged; its tests
were not repeated for this provider-only change.

SECURITY REVIEW: Read-only configuration and provider integration reviews found
no actionable issue. Validation used a controlled environment without cloud
credentials, debug settings or injected CLI arguments. Documentation explains
that certificate verification does not prohibit HTTP, delayed authentication is
not a request guard, and environment settings can enable sensitive logging.
The one scanner check does not establish resource security or production readiness.

RISKS: OpenTofu, other operating systems and connected provider operations are
untested. Remote state is absent. HTTPS endpoints, approved automation access,
backend controls and the earlier cloud design decisions remain prerequisites
for their dependent work. No plan, apply, backend operation or resource change
was performed.

HUMAN ACTION REQUIRED: Review [the provider guide](terraform.md), approve Phase 5
and supply existing remote-state standards: backend service, owner, location,
access/credential mechanism, encryption, writer control, retention and recovery.
Do not supply credential values in review messages or committed files.

NEXT PHASE: 5 — Remote state and bootstrap. Approved after Phase 4 handover;
local development state subsequently selected.

## Phase 5 record

PHASE: 5 — State and bootstrap. Complete for the explicitly approved local
development setup. Production remote state remains deferred.

OBJECTIVE: Establish a usable development state backend without inventing an
OpenStack storage endpoint or relying on unsupported filesystem locking.

DISCOVERY: No managed state existed to migrate. Swift was not advertised to
the discovery identity; Terraform 1.14.3 has no native Swift backend. The shared
project volume rejected native locking during initialization. The local home
directory and the successful fixture location use the same filesystem device.

IMPLEMENTATION: Terraform.

WHY: The native local backend implements the selected behavior. Standard
TF_DATA_DIR and backend configuration select private local paths; no wrapper,
additional provider or Python runtime utility is needed.

FILES CREATED: `terraform/provider/backend.tf`, [the state guide](state.md),
and nonsecret `backend.hcl` / `terraform.tfrc` under the operator's private
`.local/state/openstack-cloud-foundation/provider` directory.

FILES MODIFIED: `.gitignore`, `README.md`, `docs/architecture.md`,
`docs/terraform.md` and this phase register.

TEMPORARY FILES/FOLDERS CREATED: Automatic temporary directories for isolated
resource-free state fixtures, backup/restore and lock tests, and empty scanner
configuration. The initial filesystem probe used a temporary shared-volume
directory and failed safely. Metadata sidecars were generated by source edits.
No credentials, live state, saved plans or raw reports were copied or retained.

TEMPORARY FILES/FOLDERS CLEANED: Fixture and scanner directories removed on
success and failure; every console process terminated/reaped. Generated metadata
sidecars removed. The private backend configuration, initialization metadata and
installed provider are intentionally retained for this checkout's active lifetime.

CLEANUP VERIFICATION: PASS. No test fixtures, saved reports, plans, state copies
or sidecars remain. Seventeen maintained project files, the ignored local `.env`
and permanent Git metadata remain. Private runtime data stays outside Git with
owner-only access and documented custody/retention.

GIT STATUS: Local `main`. The reviewed state configuration and documents belong
to the maintained baseline; state, local settings and `.env` remain outside
version control. The provider lockfile is unchanged. No remote is configured.

KEY CHANGES: Native local backend, ignored state directory and local backend
settings, actual private local state/working-data paths, explicit development
scope and production remote-state prerequisites. No resource or live state was
created, changed or migrated.

VALIDATION: Actual local initialization with the unchanged read-only provider
lockfile succeeded. Formatting passed; validate returned zero errors/warnings;
TFLint reported zero findings. Checkov passed its one provider-secret check with
zero failures/skips/parsing errors after removal of a generated metadata sidecar.
Initialized paths and actual directory/configuration permissions were verified.
Native fixture tests passed persistence, competing-writer rejection without state
changes, normal unlock/retry, prior-snapshot backup and isolated restoration of
lineage, serial and fixture content. Files/directories were owner-only. No plan,
apply, cloud provider operation, disabled locking or force flag was used.

SECURITY REVIEW: Architecture/state and provider integration reviews cover the
development exception, correct filesystem selection, plaintext state, advisory
locking, access modes, backups, isolated recovery and production requirements.
The local tests do not establish disk encryption or production state controls.

RISKS: Local state and its immediate backup share a device. Encryption,
independent backups, retention, RPO/RTO and production remote state remain
`UNKNOWN / REQUIRES INPUT`. Cross-machine coordination and OpenStack resource
recovery are untested. Earlier cloud execution and governance gates remain open.

HUMAN ACTION REQUIRED: Review [the state guide](state.md) and approve Phase 6.
Supply HTTPS endpoints and approved identity scope before connected identity
work. Production state controls remain required before production provisioning.

NEXT PHASE: 6 — Keystone identity foundation. Not started; separate approval
and relevant implementation facts are required.

## Operator input needed for design

The following facts remain `UNKNOWN / REQUIRES INPUT`:

- Cloud release, deployment method, platform ownership and operational standards.
- Verified HTTPS endpoints, automation identity and least-privilege access standards.
- Schedulable compute capacity and independently verified failure domains.
- Approved domain/project structure, naming, role boundaries and quota profiles.
- Complete Neutron configuration, approved address ranges, provider uplinks,
  external routing and tenant-isolation requirements.
- Load-balancing and DNS requirements, available services, image approval and lifecycle policies.
- Storage backends, encryption, secret management, backup services and retention.
- Logging, monitoring, telemetry, retention, ownership and cost allocation standards.
- Remote state, recovery arrangements, failure domains, RPO, RTO and security requirements.

Discovery used read-only access. An API denial or missing service must be
reported as a discovery limitation rather than bypassed or filled with a guess.
Facts that tenant APIs cannot reveal will require platform operator input.

## Closing a phase

Report the objective, discovered facts, implementation choice and reason, changed
files, validation results, security findings and remaining risks. Check tracked,
untracked and ignored files, remove unnecessary temporary artifacts, verify
cleanup, and report any required human action.

Keep permanent evidence free of secrets and sensitive infrastructure details.
Update this register with the reviewed status, then stop for approval before
starting the next phase. Production readiness is determined in Phase 30 from
verified controls and operational evidence, not from the existence of code alone.
