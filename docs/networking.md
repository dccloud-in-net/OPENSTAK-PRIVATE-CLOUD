# Tenant networking and isolation

The [tenant root](../terraform/tenant/main.tf) composes the
[network module](../terraform/modules/tenant_network/main.tf) and
[security group module](../terraform/modules/security_groups/main.tf).
It creates private resources for one approved project in one verified region.
Provider configuration and state remain in the root. The modules do not manage
shared provider networks, physical uplinks or the OpenStack network control plane.

## Required decisions

The network owner supplies reserved address ranges, subnet names, DHCP behavior,
gateway addresses, allocation pools, resolver addresses and the actual supported
MTU. The observed Geneve MTU is a discovery fact, not a default for every new
network. Actual approved values remain `UNKNOWN / REQUIRES INPUT`.

The request also supplies ownership, approved network/security/routing/logging/
monitoring profile references and evidence for quotas, reservations, MTU and
project isolation. These Boolean attestations do not independently verify the
platform. Use a project-scoped automation identity, trusted HTTPS endpoints and
the state scope described in [state handling](state.md). Production requires the
approved restricted remote backend.

The provider selects the explicit project. Authentication scope must also match
that project before resource operations; a project field in configuration does
not rescope a credential fixed to another project. Verify actual service policy
with the identity owner. Neither an administrator role name nor a mocked plan
proves tenant isolation.

## Network contract

`networks` is a map of reviewed requests. Each entry contains `name`,
`subnet_name`, `cidr`, `mtu`, `enable_dhcp`, optional `gateway_ip`,
`dns_nameservers` and explicit `allocation_pools` with `start`/`end`.
The current module supports canonical IPv4 /8–/29 ranges. IPv6 deployment needs
a separately reviewed addressing and routing contract.

Networks are nonshared, nonexternal and have port security enabled. Subnets
reject overlapping requested ranges, overlapping or reversed pools, network and
broadcast allocations, and gateways outside the subnet or inside a pool.
Omitting `gateway_ip` explicitly creates a subnet without a gateway. These checks
cover the request; the network owner must still check conflicts with existing
allocations and provider reservations.

`router` is absent by default. Enabling it requires an approved name, verified
existing `external_network_id`, explicit `enable_snat`, selected `subnet_keys`
and verified external connectivity. The module creates the router and interfaces;
it does not create or change the external network. Discovery found no visible
external network, so external connectivity remains unresolved. There is no
automatic floating-IP allocation or broad shared-network access.

Every router-attached subnet must have an approved gateway address. Neutron
requires a gateway when adding an interface by subnet; see the
[router interface implementation](https://github.com/openstack/neutron/blob/master/neutron/db/l3_db.py).

## Traffic contract

`security_groups` contains approved names and descriptions. Their Neutron default
rules are removed. `security_rules` is an explicit allowlist and can be empty.
Each rule selects a `group_key`, description, ingress or egress direction, TCP,
UDP or ICMP, explicit ports or ICMP type/code, and a canonical IPv4
`remote_ip_prefix` of /8 or narrower. Unrestricted prefixes and any-protocol
rules are rejected.

Agree the necessary flows before planning: application ingress, backend traffic,
DNS, time synchronization, approved package sources, monitoring, logs and backups.
An empty allowlist can prevent those services from working. Stateful replies
and Neutron service traffic depend on the actual backend and policy; verify them.
Security groups are additive, so an extra attached group can broaden access.
The workload module attaches only selected approved groups and enables port
security on its explicit ports.

A CIDR accepted by validation is not automatically authorized. Review the actual
address range, protocol, destination and purpose. Changes to routing, interfaces,
groups or rules require a concrete plan and the relevant owner's approval.

## Validation and handover

Run [the source checks](cicd.md) before a connected plan. Mock plans exercise
request guardrails without cloud calls. After an approved deployment, hand over
`network_ids`, `subnet_ids`, `security_group_ids` and the reviewed CIDRs explicitly
to the workload owner. Do not grant access to privileged state to retrieve them.
Inspect actual ownership, nonshared visibility, port security and effective rules.

Use independently known objects and approved identities to test permitted and
denied reads. Mutation tests require separately approved disposable objects or
a test environment and an owned cleanup procedure for an unexpectedly successful
operation. The [read-only audit](operations.md) verifies selected
API properties and expected 403 reads; it does not test packet flows or denied
mutations. A 404 alone does not prove authorization.

Run approved packet tests for each allowed flow and representative denied flows:
another tenant, an unapproved source, an unapproved destination and an unapproved
port. Verify ingress and egress separately, effective additive groups, DHCP,
resolver reachability, the real MTU and routing behavior. Record the identity,
network boundary, expected result and observed result in the private acceptance
record. Obtain separate approval before creating or removing test resources.

Persistent networks, subnets, routers, interfaces and groups have destruction
guards. A failed request is not a reason to remove those guards. On partial
failure, retain state, inspect the affected resources and review reconciliation.
Reverting source does not reverse network changes. Follow [recovery](recovery.md)
for restoration and separately approved decommissioning.
