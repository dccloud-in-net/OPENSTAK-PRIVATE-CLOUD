# Repository working rules

## Purpose and scope

This repository will provide an OpenStack cloud foundation for governed tenant
and workload provisioning. It primarily manages resources consumed from an
existing cloud. Deploying and operating the OpenStack control plane is a separate
responsibility unless the verified deployment architecture calls for it here.

Use OpenStack-native capabilities. The directory name does not establish a
hub-and-spoke topology. Design networking from the actual platform and approved
requirements, rather than from another cloud's architecture.

The repository must remain understandable and operable by infrastructure
engineers using standard tools. Keep dependencies and automation to what the
work requires.

## Inspect before changing

Read the existing files, applicable working rules, documentation, configuration,
and Git status before making changes. Search for existing Terraform resources,
modules, and Python utilities before creating new ones. Reuse working code where
it fits. Do not overwrite user changes, rename files, or refactor working code
merely for style.

Create a directory only when it contains necessary project files. Do not create
empty directories, placeholder modules, duplicate rules files, or scaffolding
for features that have not been approved.

## Approved implementation scope

The operator approved completing Phases 6–30 together on 4 October 2026. For
this batch, proceed through the remaining code, checks and documentation without
stopping for another phase approval. Record the result and limitations for each
phase in docs/phases.md and provide one short handover. This approval does not
authorize cloud changes, resolve unknown inputs or establish production readiness.

The usual rule below applies to work outside this explicitly approved batch.

## Work one phase at a time

Follow the phase sequence in [docs/phases.md](docs/phases.md). Approval to start
one phase does not authorize later phases. Complete the approved work, report
the results, and stop. Obtain explicit human approval before starting the next
phase.

For each implementation task, identify Terraform, Python, or Terraform + Python
and briefly explain the choice. For a documentation-only task, say that no
runtime code is required rather than adding code to satisfy a label.

Before closing a phase, inspect dependencies and existing implementation,
implement the smallest suitable change, validate it, review architecture and
security, update documentation, remove temporary artifacts, verify cleanup, and
review Git status. Report the following fields:

- PHASE and OBJECTIVE
- DISCOVERY
- IMPLEMENTATION and WHY
- FILES CREATED and FILES MODIFIED
- TEMPORARY FILES/FOLDERS CREATED and TEMPORARY FILES/FOLDERS CLEANED
- CLEANUP VERIFICATION: PASS or FAIL
- GIT STATUS
- KEY CHANGES and VALIDATION
- SECURITY REVIEW and RISKS
- HUMAN ACTION REQUIRED and NEXT PHASE

## Establish facts before provisioning

Before implementing infrastructure, verify the cloud version, deployment
architecture, endpoints, authentication method, services available to the caller,
regions, availability zones, compute hosts, host aggregates, and existing
operational standards.

Discovery must also cover identity domains, projects, groups, roles and quotas;
Neutron backend and routing; provider, external and tenant networks; approved
address ranges; VLAN, VXLAN or Geneve where relevant; floating IPs; DNS and load
balancing; images, visibility and flavors; storage backends, types, availability
zones and encryption; and logging, monitoring, telemetry and security requirements.

Check service availability before designing around Keystone, Nova, Neutron,
Glance, Cinder, Octavia, Barbican, Designate, Swift, Manila, Ironic, Magnum,
Placement, Horizon, Ceilometer, Gnocchi or Aodh. An unavailable service must not
silently become a prerequisite.

Record unavailable information as `UNKNOWN / REQUIRES INPUT`. Never invent
endpoints, credentials, identifiers, CIDRs, regions, availability zones or
platform capabilities. Use approved, verified endpoints and read-only access for
discovery. Do not silently request broader privileges when an API denies access.

## Terraform and OpenTofu

Use Terraform/OpenTofu for infrastructure that the provider can manage cleanly
and reliably. Confirm provider support against the discovered platform before
adding resources. Select supported tool and provider versions, constrain them
explicitly, and commit root configuration provider lockfiles when introduced.

Prefer direct resource definitions, clear variables, useful outputs and input
validation. Keep locals and dynamic blocks limited to cases that improve
readability. Use secure defaults and explicit configuration for consequential
choices. Do not default quotas to unlimited capacity.

The operator explicitly requires module-based Terraform for the approved batch.
Place cohesive resource definitions and reusable security constraints in small
modules. Roots own provider credentials, backends, approved catalogs and module
composition. Modules must not configure authentication or a state backend.

Create a module when it provides a clear benefit: reuse, a resource boundary,
less duplication, a stable interface or simpler maintenance. Keep its interface
small. Avoid generic frameworks, nested wrappers, and generated configuration.

Choose secure remote state before production provisioning. Verify encryption,
restricted access, locking where supported, versioning where supported, and
backup and recovery. Keep state boundaries aligned with ownership and change
scope. Never commit state or expose it publicly. Backend credentials must come
from an approved credential mechanism, not source or committed backend settings.

State, saved plans and plan JSON can contain secrets even when outputs are marked
sensitive. Restrict access, avoid printing sensitive values, and apply controlled
retention to any intentionally retained review artifact.

## Python

Use Python for discovery, validation, focused operational procedures, or API
operations that Terraform cannot reasonably implement. Do not implement the same
capability in both languages without documenting why both are needed.

Keep scripts small, independently executable and focused on one purpose. Prefer
functions, the standard library, argparse, and the OpenStack SDK where needed.
Do not add classes, frameworks, services or API wrappers without a concrete
benefit. Every dependency must solve a documented problem.

Validate inputs before API calls. Use clear errors, useful exit codes and
structured logging without secrets. Use bounded requests where supported and
handle denied access without privilege escalation. Keep discovery and validation
read-only. Any utility that changes resources must make those actions explicit.

## Naming and environments

Use descriptive snake_case names for Terraform resource labels, variables and
Python functions. Use simple, descriptive filenames. Use actual approved names
and identifiers for existing cloud resources.

Confirm resource naming and environment standards during discovery. Do not
invent an environment, region or naming convention and then provision against it.
Keep each approved environment's configuration and state clearly scoped. Do not
reuse production credentials for development or testing.

Record ownership where supported: project, owner, environment, department,
application and cost center. Onboarding inputs should reference approved domain,
region, quota, network, security, logging and monitoring profiles rather than
arbitrary resource settings.

## Security and governance

Use least privilege. Separate platform, security, network and project
administration from application, developer, operator, reader and automation
access. Tenant users must not receive unnecessary cloud-wide permissions.

Tenant networks must prevent unrestricted cross-tenant access. Define ingress,
egress, routing and shared-service access explicitly. Unrestricted inbound or
outbound traffic and broad tenant access require an explicit requirement and
human approval. Shared provider networks remain controlled platform resources.

Govern flavors, images and storage using verified capabilities. Define approved
image ownership, visibility, patching, scanning and expiry, and storage types,
encryption, backup, snapshot and retention policies. Arbitrary public images in
production require explicit approval.

Use Barbican or another approved secret-management mechanism when available.
Prefer secret references. Never put credentials, tokens, private keys or secret
values in source, Git, documentation, plaintext configuration, command output or
CI logs. Ignore rules do not replace a review for sensitive files.

Integrate with existing logging, monitoring and telemetry systems. Agree owners
and retention requirements for audit, authentication, API and security events.
Do not build a monitoring or billing platform without an explicit requirement.

## Approval and destructive operations

Every production-impacting change must have a reviewable plan and approval before
execution. Stop before a high-risk action and obtain explicit human approval for
the concrete change, even when its implementation phase has been approved.

This includes deleting projects, networks, volumes, images or production
resources; changing identity boundaries, administrator permissions or tenant
isolation; modifying production routing or shared provider networks; broadly
changing security groups; destroying encryption resources; replacing state;
running destroy; and large-scale deletion.

Do not hide deletion or other destructive actions inside scripts. Do not run
apply, destroy, state migration or production remediation as part of validation.

## Validation and review

Run checks appropriate to the change. Once Terraform exists, use fmt, validate,
lint, security scanning and reviewed plans. Once Python exists, check syntax,
validate inputs, and use unit tests where they provide useful confidence. Add
API, RBAC, quota, routing, security and tenant-isolation checks when the relevant
features exist and access is approved.

Do not add a testing framework or tests that merely repeat implementation. Report
commands, results and limitations. A missing tool or unavailable cloud does not
count as a successful check. Document-only work needs document and repository
checks, not a claimed infrastructure validation.

Keep focused reviewers read-only. Review findings must state STATUS
(PASS/WARN/FAIL), SEVERITY (LOW/MEDIUM/HIGH/CRITICAL), EVIDENCE, ISSUE and
RECOMMENDATION. Reviewers must not apply production changes.

When CI is introduced, keep the flow straightforward: formatting, validation,
lint, security scans, tests, plan, review, human approval, then apply. Protect
credentials and plans, and clean job artifacts unless approved retention applies.

## Temporary artifacts

The person or process that creates a temporary artifact owns its cleanup. Do not
leave cleanup work for someone else. Prefer not to create an artifact at all
when an in-memory operation is sufficient.

Use a dedicated temporary directory when files are needed. Prefer Python
tempfile context managers or shell cleanup traps. Cleanup must run on success
and failure. Do not scatter scratch files in the repository or state directories.

Avoid secret-bearing temporary files. If unavoidable, restrict permissions,
minimize their lifetime, never print or commit their contents, remove them
immediately after use, and verify removal. Do not copy their secrets into
permanent files.

Before completing each phase, check tracked, untracked and ignored files,
temporary directories, plans, state copies, generated configuration, test
artifacts, downloads, patches, scripts, reports, logs and debug output. Remove
anything that is no longer needed and verify that it is gone. Do not delete
unrelated user files.

An intentionally retained artifact needs a clear name, purpose, location, access
policy and retention period. Do not commit secrets or sensitive infrastructure
reports. Commit only artifacts that belong in the maintained project.

## Documentation and handover

Write natural, direct language for infrastructure engineers and operators.
Explain the purpose, prerequisites, inputs, commands, expected results, failure
handling and recovery. Document a capability when it is implemented rather than
creating empty runbooks in advance.

Separate verified facts from proposed choices and unresolved questions. Cover
deployment, rollback, onboarding, operations and temporary artifact handling as
the relevant phases arrive. Recovery documentation must distinguish what
Terraform restores, what Python procedures restore, and what needs an operator,
including agreed RPO and RTO.

Do not call the foundation production-ready until the architecture, services,
identity, isolation, quotas, images, storage, encryption, logging, monitoring,
backups, recovery, code checks, reviewed plans, CI controls and repository hygiene
have been verified and handed over with named owners.
