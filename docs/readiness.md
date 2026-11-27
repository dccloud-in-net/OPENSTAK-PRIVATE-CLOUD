# Production acceptance

Code implementation and operational acceptance are separate. The batch approval
covers reusable modules, tests, workflows and documentation. It does not supply
cloud configuration facts or approve an infrastructure change. No resources
have been provisioned and the foundation is not production-ready.

## Evidence required

| Area | Implemented capability | Outstanding acceptance evidence |
| --- | --- | --- |
| Architecture | Separate identity, platform, tenant and workload roots; reusable modules. | Cloud release/deployment, named owners and service policies. |
| Authentication | Explicit profile/region, verified TLS settings, execution evidence gates. | Trusted HTTPS catalog, approved automation scope, rotation/revocation tests. |
| State | Tested private local development state; restricted remote-plan procedure. | Production service, encryption, access, conditional locking, history and independent restore. |
| Identity | Approved domains/projects/groups/memberships and project-role grants. | Real domain/role/user catalogs; positive and negative permission tests. |
| Quotas | Finite explicit core profiles and gated Octavia/Designate quotas. | Approved limits, supported APIs, headroom and quota enforcement. |
| Networking | Private networks/subnets, explicit routing and approved groups. | Address allocation, actual MTU/DHCP, external connectivity and effective packet isolation. |
| Compute | Private flavor governance and approved workload selections. | `dccloud-Precision-7820` is enabled in the lab, but single-node capacity and HA remain open for production. |
| Images | Private registration with digest/provenance/expiry controls; approved references. | Actual image pipeline, scanning, patching and owner approval. |
| Storage | Private type/access governance and encrypted-volume-backed workloads. | Backend capabilities (`lvm-1` / `cinder-csi` verified in lab), operator encryption setup, actual volume/key/restore tests. |
| Optional services | Gated Octavia and Designate modules; secrets remain outside state. | Octavia verified running on host; Designate/Barbican remain unadvertised; provider/operator agreement required. |
| Observability | Profile references and logging/security-event acceptance procedure. | Real collectors, alert delivery, ownership, retention and redaction. |
| Ownership/showback | Supported project/resource attribution and measurement procedure. | Verified telemetry, approved finance rates and reporting basis. |
| HA | Approved zone/failure-domain inputs and workload placement controls. | Independent hosts/zones and controlled compute/network/storage/service failure tests. |
| Recovery | State/data/platform responsibilities and restore runbooks. | Independent backups, named owners, agreed RPO/RTO and measured restoration. |
| Code and CI | Native validation, mock plans, tests, scanners and guarded manual plan workflow. | Hosted workflow runs, connected scanned plan, explicit deployment approval and postdeployment checks. |
| Custody | Ignore rules, private runtime paths and explicit review-artifact retention. | Production backend/repository access matches each state scope; recovery custody confirmed. |

Actual standards, identifiers, CIDRs, rates, recovery targets and integration
settings remain `UNKNOWN / REQUIRES INPUT`. Current discovered values are
observations, not approved production profiles.

## Handover sequence

The platform owners supply the missing facts and approved catalogs. Run HTTPS
read-only discovery and verify each proposed service/permission before selecting
it. Agree the production backend and prove its access, encryption, writer and
recovery controls independently. Do not change a disabled host or adopt existing
cloud resources as part of these checks.

Bind reviewed root inputs to one state/credential scope. Run source checks and
generate a restricted native plan. Review every proposed identity, quota, route,
catalog and data change; obtain approval for the concrete plan. Apply that saved
plan only with the same approved configuration and backend, then run effective
RBAC, quota, traffic, encryption, observability and recovery acceptance tests.

Record owners, results and exceptions in the organization's private change and
recovery systems. A failing or untested control remains open. A Boolean input,
mock plan, availability-zone name or documentation link does not substitute for
actual evidence. Only after all applicable rows are accepted can the platform
owner declare the deployed foundation production-ready.
