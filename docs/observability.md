# Kubernetes observability on OpenStack

The hosting target is the existing OpenStack private cloud. The operator selected
Kubernetes for the observability services. This document records the configuration
work and required inputs; it does not create a cluster or approve cloud changes.

## Verified starting point

[Read-only discovery on 7 October 2026](discovery.md) confirmed working access to
`RegionOne`, the core resource APIs and Magnum. No Magnum clusters or cluster
templates were visible. Kubernetes installed independently of Magnum remains
unverified.

The only visible compute host is disabled and its availability zone is
unavailable. No external network is visible. The available volume type has no
populated encryption provider. The configured API transport is HTTP; it was
used only under the existing read-only exception. Octavia, Barbican, Designate
and Swift are not advertised to this caller.

The environment, project boundary, cluster method and size remain
`UNKNOWN / REQUIRES INPUT`. Inventory visibility does not establish physical
capacity, approved use or support for a production cluster.

The operator approved continuing preparation on 7 October 2026. That approval
allows the remaining discovery, configuration review and repository checks.
It does not select an environment/project or supply the unresolved platform
inputs. The concrete deployment plan still follows the repository change rules.

## Block 1: Establish usable hosting capacity

The compute operator must confirm why the host is disabled, then review enabling
it or supplying suitable capacity. Record usable CPU, RAM and storage, current
usage, quotas, approved images and flavors. Public images or available flavors
are not automatically approved selections.

For a proof of concept, choose a layout within verified capacity and document
its failure limits. For production, place redundant components across verified
independent hosts or failure domains. Several Kubernetes nodes on one physical
host do not provide host failure protection. Node counts and resource sizes
must follow telemetry demand and the agreed availability target.

Completion evidence: approved catalogs and capacity, successful scheduling in
the selected zones, and named infrastructure and cluster owners. Host changes
are a separately reviewed platform operation.

## Block 2: Define the project and network boundary

Choose an existing approved project or review creation of a dedicated one.
Record its domain, region, ownership and finite quotas. Automation must use
the required project permissions; inventory access does not establish permission
to administer hosts or create a working cluster.

The network owner supplies the approved node network, subnet, Pod CIDR and
Service CIDR. They must not overlap each other or connected networks. Confirm
DNS, NTP, MTU, routing and the permitted API access path. Kubernetes endpoints
remain private unless another access requirement is explicitly approved.

Specify permitted traffic for cluster communication, image/package retrieval,
telemetry sources, storage and incident delivery. An external network is one
possible connection path; approved private routing, mirrors or proxies may
provide the required connectivity instead. Do not add unrestricted egress to
make installation work.

Choose the API endpoint and, where redundancy requires it, a supported load
balancing path. Octavia and Designate must be verified before they become
dependencies. Record a trusted certificate authority and verified HTTPS cloud
endpoints without changing a URL's scheme or disabling certificate verification.

Completion evidence: reviewed address allocations and traffic rules, working
DNS/time and approved connectivity, trusted TLS, and effective isolation tests.

## Block 3: Choose the cluster lifecycle and persistent storage

Evaluate Magnum's installed version, configured driver, supported Kubernetes
versions, images, templates and operational ownership. Successful list reads
alone do not verify cluster creation. Some provisioning methods require a
separate management cluster; establish that dependency before selecting them.
See the [Magnum user guide](https://docs.openstack.org/magnum/latest/user/).

The current guide deprecates its Heat-driver examples. If the installed driver
is Magnum CAPI Helm, verify its separate management cluster, compatible images
and required Octavia/Barbican services. Its load-balancer requirement cannot be
removed by setting a template flag. Those services are not currently advertised
to this account, so this path needs operator confirmation. See its
[installation prerequisites](https://docs.openstack.org/magnum-capi-helm/latest/install/),
[configuration](https://docs.openstack.org/magnum-capi-helm/latest/configuration/index.html)
and [concepts](https://docs.openstack.org/magnum-capi-helm/latest/user_docs/index.html).

If the operator's supported path uses VMs directly, Terraform can manage the
approved infrastructure and the existing cluster automation can configure
Kubernetes. Select the bootstrap, upgrade and recovery method explicitly.
Do not introduce a second owner for the same infrastructure resources.

Provider 3.4.0 supports Magnum cluster resources but its cluster read can generate
an administrator certificate when no client certificate is in state. It retains
the client private key, certificate and kubeconfig in Terraform state. The
resource has no inspected switch to suppress that generation. No such resource
has been introduced or imported here. See the exact-version
[cluster resource](https://raw.githubusercontent.com/terraform-provider-openstack/terraform-provider-openstack/v3.4.0/openstack/resource_openstack_containerinfra_cluster_v1.go)
and [certificate helper](https://raw.githubusercontent.com/terraform-provider-openstack/terraform-provider-openstack/v3.4.0/openstack/containerinfra_shared_v1.go).

Before choosing Magnum lifecycle tooling, resolve that credential-custody and
certificate-issuance behavior. Discovery continues through the SDK's guarded list
APIs without certificate retrieval or generation. If Magnum owns the cluster,
its driver owns the created nodes and volumes; the workload module must not
also manage them. With a VM bootstrap path, Terraform owns the VM infrastructure
and the selected cluster tooling owns bootstrap and upgrades.

Verify approved encrypted Cinder volume types, key custody, backup support,
attachment behavior and a compatible CSI driver. Define persistent-volume
capacity, access and reclaim policies; confirm the data consequences of deleting
a claim. StorageClasses do not enable encryption on an unencrypted volume type.

Select object storage supported by the chosen Mimir, Tempo and Loki versions.
Verify its endpoint, API compatibility, encryption, separate access scopes,
retention and independent recovery. Swift and an S3-compatible service must not
be inferred from the presence of Cinder. Long-term telemetry storage and
Terraform state have separate ownership and recovery requirements.

Completion evidence: supported cluster lifecycle, trusted authenticated access,
working encrypted storage, recorded upgrade ownership and tested restoration.
The [production state controls](state.md) remain required before production
provisioning.

## Block 4: Configure Kubernetes and the observability services

Record the compatible Kubernetes, CNI, CSI, component and chart versions.
Configure authenticated private API access, RBAC, enforced network policies,
secret custody, API auditing and etcd backup/recovery. Establish namespaces,
resource requests/limits and team access boundaries from the approved environment
matrix. See [Kubernetes production considerations](https://kubernetes.io/docs/setup/production-environment/).

Deploy the selected components with reviewed Helm values and native configuration:

| Path | Configuration work |
| --- | --- |
| Application telemetry | OpenTelemetry SDKs, agent/gateway placement, OTLP transport, stable labels, redaction, sampling and bounded buffering. |
| AWS metrics | YACE with approved read-only AWS roles, selected accounts/regions/services and controlled polling. CloudWatch logs need a separate collection path. |
| Database metrics | Engine-appropriate managed integrations or exporters, scoped database access and reviewed metric selection. |
| Metrics | Prometheus collection and rules, Mimir remote-write, storage, tenant authentication and retention. Avoid duplicate ingestion when collectors are redundant. |
| Traces and logs | Tempo trace ingestion and Loki OTLP log ingestion, object storage, retention and service/environment/trace correlation. |
| Dashboards and incidents | Grafana data sources and access, external Alertmanager routing for Prometheus/Mimir rules, incident ownership and tested PagerDuty/Slack delivery. |

Authenticate TLS ingestion and query access for every backend. Use the approved
gateway to bind tenant identifiers to authenticated identities, rejecting or
overwriting untrusted tenant headers supplied by clients. Verify permitted
operations and denied cross-tenant ingestion and queries separately. Backend
access needs these controls in addition to Kubernetes and Grafana permissions.
See [Tempo authentication](https://grafana.com/docs/tempo/latest/operations/authentication/)
and [Loki authentication](https://grafana.com/docs/loki/latest/operations/authentication/).

Pin deployment modes before sizing: current Mimir ingest-storage and Tempo
microservices introduce Kafka dependencies. Their alternatives have different
availability and scaling limits. Select only the services needed for the chosen
mode. See [Mimir architecture](https://grafana.com/docs/mimir/latest/get-started/about-grafana-mimir-architecture/)
and [Tempo architecture](https://grafana.com/docs/tempo/latest/introduction/architecture/).

Keep credentials, tokens, private keys and webhook secrets in the approved
credential mechanism. Helm values and Terraform variables must contain approved
references rather than secret payloads. The current foundation's monitoring
profile references do not install these services.

Completion evidence: telemetry delivery, correlation, access and redaction tests;
measured retention and capacity; alert delivery; and recovery tests with named
owners. Collector loss, backend loss and the stack's own health need coverage.

## Block 5: Add SLO controls and stage the rollout

Choose one of Sloth or Pyrra. Record each service's owner, indicators, target,
measurement window, traffic assumptions and alert destinations. Generate and
test the rules, then evaluate them in the selected metrics backend.

Remaining budget controls deployment policy; burn rate controls incident urgency.
Configure multi-window burn alerts and an explicit deployment pipeline gate.
Agree exact handling at 50%, 25% and 0%, negative budgets, stale or missing data,
emergency/security fixes and release from a freeze. Dashboards alone do not
enforce a deployment freeze.

Validate Marketplace and Credentialing in test before moving to nonprod and
production. Their rollout status and the reported Atlas, Elasticsearch and RDS
integrations require owner confirmation. The cropped environment policy matrix
cannot establish environment-specific paging, logging or SLO settings. Confirm
Graylog's installed version, forwarding capability and collection path before
configuring a bridge.

Completion evidence: tested rules, notification routing and release gates,
approved environment policies and accepted onboarding results.

## Inputs needed before implementation

Available identifiers and capabilities can be discovered with the current access.
Approval standards, ownership and operating targets require the relevant owners.

| Input | Required decision or evidence |
| --- | --- |
| Environment and ownership | Proof of concept or production; actual environment names; named platform, cluster, observability and incident owners. |
| Project boundary | Approved existing project/domain, or reviewed dedicated project creation; naming, metadata and quota profiles. |
| Capacity and lifecycle | Schedulable hosts, approved images/flavors, cluster driver/bootstrap method, compatible versions and upgrade responsibility. |
| Networking and access | Approved node/Pod/Service ranges, DNS/time, MTU, routes, registry access, API endpoint, TLS and automation scope. |
| Persistent storage and state | Encrypted Cinder types, CSI support, approved object store and secret references, retention, backups, RPO/RTO and production backend controls. |
| Telemetry and operational policy | Sources, metric cardinality, log/trace volumes, sampling, retention, environment matrix, SLO definitions and incident/release policy. |

The next implementation uses the existing small Terraform modules where their
resource boundaries fit. Roots continue to own provider authentication, approved
catalogs and state. Cluster-specific resources need verified provider/platform
support before a new module is introduced. Python remains focused on discovery
and validation; it does not become another provisioning service.

No runtime code is required for this configuration plan. After the inputs are
resolved, prepare a restricted infrastructure plan, review the proposed host,
identity, network and data changes, and obtain approval before execution.
