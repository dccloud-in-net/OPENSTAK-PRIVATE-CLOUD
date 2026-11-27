# OpenStack Cloud Foundation

This repository manages approved tenant resources in an existing OpenStack
cloud. Terraform modules provide the infrastructure definitions. Small Python
utilities perform read-only discovery and operational checks.

## Current status

The operator approved implementing the remaining phases together on
4 October 2026. Identity, quotas, private catalogs, tenant networking, security
groups, workloads and optional service definitions are implemented as reusable
modules. Roots keep provider configuration, state boundaries and reviewed input
catalogs separate. Checks, plan review and recovery procedures accompany the code.

Production acceptance remains open. On 25 November 2026, the lab host
`dccloud-Precision-7820` (`192.168.88.14`) was verified with `nova-compute`
re-enabled, `magnum-external` (`172.29.100.0/24`) and tenant networks active,
`Octavia` running, `Magnum` (`CAPI/CAPO v0.15.2 + ORC`) restored, and `k8s-apps`
(`v1.33.12`) healthy. However, single-node hypervisor capacity, storage
encryption, verified HTTPS provisioning endpoints, remote Terraform state, and
HA/DR evidence remain `UNKNOWN / REQUIRES INPUT` for production. Designate and
Barbican remain unadvertised to the discovery account.

See [discovery](docs/discovery.md), [architecture](docs/architecture.md),
[OpenStack build](docs/openstack-build.md), [lifecycle](docs/lifecycle.md),
[phase status](docs/phases.md) and [production readiness](docs/readiness.md).

## Terraform structure

| Root | Reusable modules | Scope |
| --- | --- | --- |
| terraform/identity | identity, quotas | Approved domains, projects, groups, memberships, project grants and finite service quotas. |
| terraform/platform | catalog | Private flavors, approved private image registration and storage-type governance/access. |
| terraform/tenant | tenant_network, security_groups | One approved project's private networks, explicit routing and traffic contracts. |
| terraform/workload | workload, load_balancer, dns | Approved encrypted-volume-backed workloads and explicitly enabled optional services. |
| terraform/provider | Provider bootstrap reference | Tool/provider requirements and the tested local development setup; no resources. |

Modules live under [terraform/modules](terraform/modules). They declare provider
requirements and enforce resource-level constraints. Providers and backends
remain in roots. Root inputs select approved profiles and carry explicit
execution evidence. No environment, identifier, address allocation, quota
standard, shared uplink or optional capability is fabricated.

Identity and shared catalogs require privileged, separately approved execution
scopes. Tenant and workload roots use one approved project and region each.
Pass reviewed identifiers through explicit inputs; application teams do not
need privileged remote-state access. Each state scope has one owner and a
distinct backend location. New resources are optional until their real inputs
are supplied; existing resources remain externally owned references.

## Run and review

Read [the Terraform guide](docs/terraform.md) for tools and authentication,
[identity](docs/identity.md) for project requests, [platform](docs/platform.md)
for catalogs, and [onboarding](docs/onboarding.md) for tenant/workload inputs.
[Networking](docs/networking.md) explains traffic and isolation checks.

Local development state uses private host storage because the shared project
drive rejected native locking. Use a distinct state and working-data path for
each root/project/region scope, as described in [state handling](docs/state.md).
Production requires verified restricted remote state, encryption, locking and
independent recovery. Terraform does not load the local `OPENSTACK_*` `.env`;
it uses an approved cloud profile through the existing credential mechanism.

The verified tools are Terraform 1.14.3, OpenStack provider 3.4.0, Python 3.13
with OpenStack SDK 4.9.0, TFLint 0.61.0, Checkov 3.2.500 and Helm 4.1.1. Development-only
Python dependencies, including Bandit, are declared in
[requirements-dev.txt](python/requirements-dev.txt). OpenTofu and hosted Linux
execution require separate validation.

```sh
python3 -B scripts/check.py
bandit -r python scripts -f json
```

On this workstation use
`/Library/Frameworks/Python.framework/Versions/3.13/bin/python3`.
The check runner copies public configuration and modules into temporary
directories, removes inherited cloud/debug settings, verifies the lockfiles and
runs explicit mock plans. It cleans those copies on success and failure.
It also lints and renders the OpenTelemetry gateway with reserved test inputs
and scans its Kubernetes manifests. See the [gateway guide](kubernetes/observability/otel_gateway/README.md)
for optional non-running Collector configuration validation and deployment inputs.

The [CI guide](docs/cicd.md) covers source checks, a gated manual connected plan,
restricted one-day review artifacts and human-approved native apply. Code approval
does not authorize concrete cloud changes. No pipeline automatically applies,
destroys or fixes drift.

## Operations and recovery

The [operations guide](docs/operations.md) covers logging, monitoring, security
events, ownership/showback and read-only postdeployment checks.
The [observability configuration plan](docs/observability.md) records the
OpenStack and Kubernetes inputs needed for the proposed telemetry stack.
The [OpenTelemetry gateway chart](kubernetes/observability/otel_gateway) implements
private mTLS collection with explicit client/destination policies and external
Secret references. The Kubernetes cluster and observability backends still need
the approved platform, storage, version and policy inputs in that plan.
[Recovery](docs/recovery.md) separates state, configuration, platform and
application-data restoration and lists the actual HA/DR evidence still needed.
Terraform does not restore application data or encryption keys.

[Discovery](python/discovery/discover.py) reads inventory with explicit bounded
requests. [The audit utility](python/operations/audit.py) checks approved
project resources and expected denied reads over verified HTTPS. Neither utility
changes cloud resources or prints credentials.

## Repository custody

Read [the working rules](AGENTS.md) before changing files. Keep cloud profiles,
credentials, state, plans, private requests and reports outside Git. The existing
ignored owner-only `.env` is preserved. Retain root provider lockfiles; do not
create separate backend configuration or provider blocks inside reusable modules.

Remove temporary copies, reports, downloaded tools, plans and filesystem
sidecars when their purpose ends. Intentionally retained private runtime data
and review artifacts need documented owners, access and retention. The phase
register records validation and cleanup evidence.
