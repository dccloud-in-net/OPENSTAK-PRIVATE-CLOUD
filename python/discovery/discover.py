#!/usr/bin/env python3
"""Read-only OpenStack inventory with bounded requests and allowlisted output."""

import argparse
from datetime import datetime, timezone
from functools import partial
from itertools import islice
import json
import logging
from pathlib import Path
import shlex
import stat
import sys
from urllib.parse import urlsplit, urlunsplit
import warnings


UNKNOWN = "UNKNOWN / REQUIRES INPUT"
SERVICES = {
    "identity": "identity",
    "compute": "compute",
    "network": "network",
    "image": "image",
    "block-storage": "block_storage",
    "load-balancer": "load_balancer",
    "key-manager": "key_manager",
    "dns": "dns",
    "container-infrastructure-management": "container_infrastructure_management",
}
ALIASES = {
    "volume": "block-storage", "volumev2": "block-storage", "volumev3": "block-storage",
    "container-infra": "container-infrastructure-management",
    "container-infrastructure": "container-infrastructure-management",
}
MANUAL_FACTS = (
    "openstack_release", "deployment_architecture", "neutron_backend",
    "storage_backends", "approved_address_ranges", "identity_standards",
    "image_sources_and_approval", "backup_and_retention_policies",
    "logging_platform", "monitoring_platform", "telemetry_integration",
    "security_requirements", "remote_state", "failure_domains", "rpo_rto",
)


def endpoint_status(url, allow_http=False):
    """Validate an endpoint without echoing its contents or parse errors."""
    try:
        parsed = urlsplit(url)
        if not parsed.hostname or (not parsed.port and parsed.netloc.endswith(":")):
            return "INVALID_ENDPOINT"
        if parsed.username or parsed.password or parsed.query or parsed.fragment:
            return "INVALID_ENDPOINT"
        if parsed.scheme == "https":
            return "OK"
        if parsed.scheme == "http":
            return "OK" if allow_http else "HTTP_REQUIRES_APPROVAL"
    except (TypeError, ValueError):
        pass
    return "INVALID_ENDPOINT"


def safe_url(url):
    """Remove credentials, query strings and fragments from reported URLs."""
    try:
        parsed = urlsplit(url)
        host = parsed.hostname
        if not host or parsed.scheme not in ("http", "https"):
            return UNKNOWN
        host = f"[{host}]" if ":" in host else host
        netloc = f"{host}:{parsed.port}" if parsed.port else host
        return urlunsplit((parsed.scheme, netloc, parsed.path, "", ""))
    except (TypeError, ValueError):
        return UNKNOWN


def pick(resource, fields):
    """Select explicit scalar fields, including explicitly named nested fields."""
    result = {}
    for field in fields.split():
        value = resource
        for part in field.split("."):
            value = value.get(part) if isinstance(value, dict) else getattr(value, part, None)
        if isinstance(value, (str, int, float, bool)) or value is None:
            result[field] = value
        elif isinstance(value, (list, tuple)) and all(
            isinstance(item, (str, int, float, bool)) or item is None for item in value
        ):
            result[field] = list(value)
        else:
            result[field] = None
    return result


def failure_status(error):
    """Return fixed categories. Exception messages and responses stay private."""
    status = getattr(error, "status_code", None) or getattr(error, "http_status", None)
    if getattr(error, "discovery_policy_blocked", False):
        return "TRANSPORT_POLICY_BLOCKED"
    if getattr(error, "discovery_pagination_unsupported", False):
        return "UNSUPPORTED_PAGINATION"
    if status == 401 or type(error).__name__ in ("Unauthorized", "AuthorizationFailure"):
        return "AUTHENTICATION_FAILED"
    if status == 403:
        return "ACCESS_DENIED"
    if status == 404:
        return "NOT_FOUND"
    if type(error).__name__ == "ServiceDisabledException":
        return "DISABLED_BY_CONFIG"
    if "Timeout" in type(error).__name__:
        return "REQUEST_TIMEOUT"
    return "REQUEST_FAILED"


def session_constructor(auth_url, allow_http):
    """Guard every outgoing request, including discovered URLs and pagination."""
    from keystoneauth1.session import Session
    import requests

    def origin(url):
        parsed = urlsplit(url)
        return parsed.scheme, parsed.hostname, parsed.port or (443 if parsed.scheme == "https" else 80)

    auth_origin = origin(auth_url)

    class GuardedTransport(requests.Session):
        def __init__(self):
            super().__init__()
            self.trust_env = False
            self.allowed_origins = {auth_origin}

        def allow_endpoint(self, url):
            if endpoint_status(url, allow_http) != "OK":
                raise ValueError("Invalid endpoint transport.")
            self.allowed_origins.add(origin(url))

        def send(self, request, **kwargs):
            parsed = urlsplit(request.url)
            permitted = (
                origin(request.url) in self.allowed_origins
                and (parsed.scheme == "https" or allow_http and parsed.scheme == "http")
                and not parsed.username and not parsed.password
                and bool(kwargs.get("verify", True))
            )
            read_request = request.method in ("GET", "HEAD")
            token_request = (
                request.method == "POST" and origin(request.url) == auth_origin
                and parsed.path.rstrip("/").endswith(("/auth/tokens", "/v2.0/tokens"))
            )
            if not permitted or not (read_request or token_request):
                error = RuntimeError("Discovery request blocked by transport policy.")
                error.discovery_policy_blocked = True
                raise error
            kwargs["allow_redirects"] = False
            response = super().send(request, **kwargs)
            # SDK 4.9 ignores dictionary-form next links. Refuse a false
            # complete result rather than silently dropping subsequent pages.
            if (isinstance(response, requests.Response) and request.method == "GET"
                    and response.status_code == 200
                    and "json" in response.headers.get("Content-Type", "").lower()):
                try:
                    data = response.json()
                except ValueError:
                    data = None
                links = data.get("links") if isinstance(data, dict) else None
                if isinstance(links, dict) and links.get("next"):
                    error = RuntimeError("Discovery pagination format is not supported.")
                    error.discovery_pagination_unsupported = True
                    raise error
            return response

    class DiscoverySession(Session):
        def request(self, url, method, **kwargs):
            kwargs["redirect"] = False
            kwargs["allow_reauth"] = False
            return super().request(url, method, **kwargs)

    return partial(DiscoverySession, session=GuardedTransport(), redirect=False)


def collect(callback, fields, max_items, single=False):
    """Catch errors during both the initial request and paginated iteration."""
    items = []
    result = {"status": "OK", "items": items, "truncated": False}
    try:
        resources = [callback()] if single else islice(callback(), max_items + 1)
        for resource in resources:
            if resource is None:
                result["status"] = "NOT_FOUND"
                break
            if len(items) == max_items:
                result["truncated"] = True
                break
            items.append(pick(resource, fields))
    except Exception as error:
        result["status"] = failure_status(error)
    result["count"] = len(items)
    return result


def env_auth(path):
    """Read explicit local connection fields without executing shell content."""
    file = Path(path)
    if stat.S_IMODE(file.stat().st_mode) & 0o077:
        raise ValueError("Environment file permissions must be restricted.")
    values = {}
    for line in file.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("export "):
            line = line[7:].lstrip()
        key, separator, value = line.partition("=")
        if not separator:
            raise ValueError("Invalid environment assignment.")
        value = value.strip()
        if value.startswith(("'", '"')):
            parts = shlex.split(value, comments=False)
            if len(parts) != 1:
                raise ValueError("Invalid quoted environment value.")
            value = parts[0]
        if key.strip() in values:
            raise ValueError("Duplicate environment assignment.")
        values[key.strip()] = value
    fields = {
        "auth_url": "OPENSTACK_AUTH_URL",
        "username": "OPENSTACK_USERNAME",
        "password": "OPENSTACK_PASSWORD",  # nosec B105: environment field name, not a password value.
        "project_name": "OPENSTACK_PROJECT_NAME",
        "user_domain_name": "OPENSTACK_USER_DOMAIN_NAME",
        "project_domain_name": "OPENSTACK_PROJECT_DOMAIN_NAME",
    }
    if any(not values.get(key) for key in fields.values()):
        raise ValueError("Required OpenStack connection fields are missing.")
    return {name: values[key] for name, key in fields.items()}


def connect_cloud(args):
    from openstack.config import OpenStackConfig
    from openstack.config.cloud_region import CloudRegion
    from openstack.connection import Connection

    options = {
        "api_timeout": args.timeout,
        "connect_retries": 0,
        "status_code_retries": 0,
    }
    for service in SERVICES:
        prefix = service.replace("-", "_")
        options[f"{prefix}_connect_retries"] = 0
        options[f"{prefix}_status_code_retries"] = 0
    if args.region:
        options["region_name"] = args.region
    env_file = getattr(args, "env_file", None)
    if env_file:
        try:
            options["auth"] = env_auth(env_file)
        except (OSError, ValueError, UnicodeError):
            return None, "INVALID_ENV_FILE"
        options["auth_type"] = "password"
    loader = OpenStackConfig(load_envvars=False, load_yaml_config=not bool(env_file))
    if loader.cloud_config.get("cache", {}).get("auth"):
        return None, "PERSISTENT_AUTH_CACHE_NOT_SUPPORTED"
    loaded = loader.get_one(args.cloud, **options)
    if loaded.config.get("vendor_hook"):
        return None, "VENDOR_HOOK_NOT_SUPPORTED"
    if loaded.config.get("insecure") or not loaded.config.get("verify", True):
        return None, "TLS_VERIFICATION_REQUIRED"
    status = endpoint_status(loaded.config.get("auth", {}).get("auth_url"), args.allow_http)
    if status != "OK":
        return None, status
    for service in SERVICES:
        override = loaded.get_endpoint(service)
        if override and endpoint_status(override, args.allow_http) != "OK":
            return None, "INVALID_SERVICE_TRANSPORT"
    # A fresh region keeps authentication and resource caches in memory only.
    cloud = CloudRegion(
        name=loaded.name, region_name=loaded.region_name,
        config=loaded.config, auth_plugin=loaded.get_auth(),
        cache_class="dogpile.cache.null", cache_auth=False,
        session_constructor=session_constructor(loaded.config["auth"]["auth_url"], args.allow_http),
    )
    return Connection(config=cloud), "OK"


def discover(conn, args):
    access = conn.session.auth.get_access(conn.session)
    catalog = access.service_catalog.catalog
    project_id, user_id = access.project_id, access.user_id
    report = {
        "collected_at": datetime.now(timezone.utc).isoformat(),
        "cloud": args.cloud or "local-env",
        "region": conn.config.region_name or UNKNOWN,
        "auth_type": conn.config.config.get("auth_type", UNKNOWN),
        "http_exception": args.allow_http,
        "scope": {"project_id": project_id, "user_id": user_id},
        "catalog": [], "services": {}, "inventory": {},
        "requires_operator_input": {field: UNKNOWN for field in MANUAL_FACTS},
    }
    for entry in catalog:
        report["catalog"].append({
            "type": entry.get("type"), "name": entry.get("name"),
            "endpoints": [
                {"interface": ep.get("interface"), "region": ep.get("region_id") or ep.get("region"),
                 "url": safe_url(ep.get("url"))}
                for ep in entry.get("endpoints", [])
            ],
        })
    proxies = {}
    stopped = False
    for service, attribute in SERVICES.items():
        configured_type = conn.config.get_service_type(service)
        configured_name = conn.config.get_service_name(service)
        entries = [entry for entry in catalog
                   if (ALIASES.get(entry.get("type"), entry.get("type")) == service
                       or entry.get("type") == configured_type)
                   and (not configured_name or entry.get("name") == configured_name)]
        region = conn.config.get_region_name(service)
        interface = conn.config.get_interface(service)
        interfaces = [interface] if isinstance(interface, str) else interface
        selected = [ep for entry in entries for ep in entry.get("endpoints", [])
                    if (not interfaces or ep.get("interface") in interfaces)
                    and (not region or (ep.get("region_id") or ep.get("region")) == region)]
        if interfaces and selected:
            preferred = next(value for value in interfaces if any(ep.get("interface") == value for ep in selected))
            selected = [ep for ep in selected if ep.get("interface") == preferred]
        override = conn.config.get_endpoint(service)
        status = "NOT_CHECKED" if stopped else "NOT_ADVERTISED"
        if not stopped and (entries or override):
            status = "NO_SELECTED_ENDPOINT"
            if selected or override:
                urls = [override] if override else [ep.get("url") for ep in selected]
                status = next((endpoint_status(url, args.allow_http) for url in urls
                               if endpoint_status(url, args.allow_http) != "OK"), "OK")
                if status == "OK":
                    try:
                        for url in urls:
                            conn.session.session.allow_endpoint(url)
                        proxy = getattr(conn, attribute)
                        result = collect(proxy.get_endpoint_data,
                                         "api_version min_microversion max_microversion interface region_name", 1, single=True)
                        status = result["status"]
                        report["services"][service] = result
                        if status == "OK":
                            proxies[service] = proxy
                    except Exception as error:
                        status = failure_status(error)
        report["services"].setdefault(service, {"status": status})
        stopped = stopped or status == "AUTHENTICATION_FAILED"

    specs = []
    n = args.max_items + 1
    if "identity" in proxies:
        p = proxies["identity"]
        specs.extend([
            ("identity", "regions", p.regions, "id parent_region_id", False),
            ("identity", "domains", lambda p=p: p.domains(max_items=n), "id name is_enabled", False),
            ("identity", "projects", lambda p=p: p.projects(max_items=n), "id name domain_id is_enabled", False),
            ("identity", "groups", lambda p=p: p.groups(max_items=n), "id name domain_id", False),
            ("identity", "roles", p.roles, "id name", False),
            ("identity", "current_project", lambda p=p: p.get_project(project_id), "id name domain_id is_enabled", True),
            ("identity", "current_role_assignments", lambda p=p: p.role_assignments(user_id=user_id, scope_project_id=project_id, effective=True), "role.id user.id group.id scope.project.id scope.domain.id", False),
        ])
    if "compute" in proxies:
        p = proxies["compute"]
        specs.extend([
            ("compute", "compute_availability_zones", p.availability_zones, "name state.available", False),
            ("compute", "compute_hosts", lambda p=p: p.hypervisors(details=True, max_items=n), "id name hypervisor_type state status", False),
            ("compute", "compute_services", lambda p=p: p.services(binary="nova-compute"), "id binary host availability_zone state status is_forced_down updated_at", False),
            ("compute", "host_aggregates", lambda p=p: p.aggregates(max_items=n), "id name availability_zone hosts", False),
            ("compute", "flavors", lambda p=p: p.flavors(details=True, get_extra_specs=False, max_items=n), "id name vcpus ram disk is_public is_disabled ephemeral swap", False),
            ("compute", "compute_quotas", lambda p=p: p.get_quota_set(project_id, usage=True), "instances cores ram key_pairs server_groups server_group_members usage.instances usage.cores usage.ram usage.server_groups usage.server_group_members reservation.instances reservation.cores reservation.ram reservation.server_groups reservation.server_group_members", True),
        ])
    if "network" in proxies:
        p = proxies["network"]
        specs.extend([
            ("network", "network_extensions", p.extensions, "alias name", False),
            ("network", "network_availability_zones", p.availability_zones, "name resource state", False),
            ("network", "network_agents", p.agents, "id agent_type binary host is_alive", False),
            ("network", "networks", lambda p=p: p.networks(max_items=n), "id name project_id status is_shared is_router_external is_port_security_enabled provider_network_type provider_physical_network provider_segmentation_id mtu subnet_ids availability_zones", False),
            ("network", "subnets", lambda p=p: p.subnets(max_items=n), "id name project_id network_id cidr gateway_ip ip_version is_dhcp_enabled dns_nameservers ipv6_address_mode ipv6_ra_mode", False),
            ("network", "routers", lambda p=p: p.routers(project_id=project_id, max_items=n), "id name project_id status is_distributed is_ha availability_zones external_gateway_info.network_id external_gateway_info.enable_snat", False),
            ("network", "floating_ips", lambda p=p: p.ips(project_id=project_id, max_items=n), "id project_id floating_network_id floating_ip_address fixed_ip_address port_id status", False),
            ("network", "security_groups", lambda p=p: p.security_groups(project_id=project_id, max_items=n), "id name project_id", False),
            ("network", "security_group_rules", lambda p=p: p.security_group_rules(project_id=project_id, max_items=n), "id project_id security_group_id direction ether_type protocol port_range_min port_range_max remote_ip_prefix remote_group_id", False),
            ("network", "network_quotas", lambda p=p: p.get_quota(project_id), "networks subnets ports routers floating_ips security_groups security_group_rules", True),
        ])
    if "image" in proxies:
        p = proxies["image"]
        specs.append(("image", "images", lambda p=p: p.images(max_items=n), "id name owner_id status visibility is_protected disk_format container_format min_disk min_ram os_distro os_version architecture size virtual_size hash_algo hash_value", False))
    if "block-storage" in proxies:
        p = proxies["block-storage"]
        specs.extend([
            ("block-storage", "storage_availability_zones", p.availability_zones, "name state.available", False),
            ("block-storage", "volume_types", lambda p=p: p.types(max_items=n), "id name is_public", False),
            ("block-storage", "storage_quotas", lambda p=p: p.get_quota_set(project_id, usage=True), "volumes gigabytes snapshots backups backup_gigabytes per_volume_gigabytes usage.volumes usage.gigabytes usage.snapshots usage.backups usage.backup_gigabytes reservation.volumes reservation.gigabytes reservation.snapshots reservation.backups reservation.backup_gigabytes", True),
        ])
    if "load-balancer" in proxies:
        p = proxies["load-balancer"]
        specs.extend([
            ("load-balancer", "load_balancer_providers", lambda p=p: p.providers(max_items=n), "name", False),
            ("load-balancer", "load_balancer_quotas", lambda p=p: p.get_quota(project_id), "load_balancers listeners pools members health_monitors", True),
        ])
    if "dns" in proxies:
        p = proxies["dns"]
        specs.append(("dns", "dns_zones", lambda p=p: p.zones(max_items=n), "id name project_id type ttl status", False))
    if "container-infrastructure-management" in proxies:
        p = proxies["container-infrastructure-management"]
        specs.extend([
            ("container-infrastructure-management", "container_services", p.services, "id binary host state updated_at", False),
            ("container-infrastructure-management", "container_clusters", lambda p=p: p.clusters(max_items=n), "uuid name cluster_template_id status coe_version master_count node_count created_at updated_at", False),
            ("container-infrastructure-management", "container_cluster_templates", lambda p=p: p.cluster_templates(max_items=n), "uuid name coe cluster_distro server_type network_driver volume_driver is_public is_hidden is_tls_disabled is_floating_ip_enabled is_master_lb_enabled", False),
        ])
    project_sections = {
        "current_project", "current_role_assignments", "compute_quotas", "network_quotas",
        "storage_quotas", "load_balancer_quotas", "routers", "floating_ips",
        "security_groups", "security_group_rules",
    }
    for service, name, callback, fields, single in specs:
        if stopped:
            result = {"status": "NOT_CHECKED"}
        elif name in project_sections and (not project_id or name == "current_role_assignments" and not user_id):
            result = {"status": "NO_PROJECT_SCOPE"}
        else:
            result = collect(callback, fields, args.max_items, single)
        report["inventory"][name] = result
        stopped = stopped or result["status"] == "AUTHENTICATION_FAILED"
    types = report["inventory"].get("volume_types", {}).get("items", [])
    if "block-storage" in proxies and not stopped:
        p = proxies["block-storage"]
        encryption = {"status": "OK", "items": [], "count": 0,
                      "truncated": report["inventory"].get("volume_types", {}).get("truncated", False)}
        for volume_type in types:
            result = collect(lambda: p.get_type_encryption(volume_type["id"]), "volume_type_id provider cipher key_size control_location", 1, True)
            encryption["items"].append({"volume_type_id": volume_type["id"], **result})
            encryption["count"] += 1
            if result["status"] != "OK":
                encryption["status"] = result["status"]
            if result["status"] == "AUTHENTICATION_FAILED":
                break
        if report["inventory"].get("volume_types", {}).get("status") != "OK":
            encryption["status"] = "PARTIAL"
        report["inventory"]["volume_encryption"] = encryption
    if args.summary:
        report.pop("scope")
        report["catalog"] = [{"type": entry["type"]} for entry in report["catalog"]]
        for group in ("services", "inventory"):
            for result in report[group].values():
                result.pop("items", None)
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, exit_on_error=False)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--cloud", help="Explicit clouds.yaml profile; credentials are not CLI arguments.")
    source.add_argument("--env-file", help="Local .env with OPENSTACK_* connection fields; requires restricted file permissions.")
    parser.add_argument("--region", help="Verified region override; otherwise use the selected profile.")
    parser.add_argument("--timeout", type=int, default=10, help="Per-request timeout in seconds (1–60).")
    parser.add_argument("--max-items", type=int, default=100, help="Maximum records per inventory section (1–1000).")
    parser.add_argument("--summary", action="store_true", help="Report counts and statuses without resource details or endpoints.")
    parser.add_argument("--allow-http", action="store_true", help="Use HTTP only after explicit approval for this discovery run.")
    try:
        args, unknown_args = parser.parse_known_args(argv)
    except argparse.ArgumentError:
        print(json.dumps({"status": "INVALID_ARGUMENTS"}))
        return 2
    if unknown_args:
        print(json.dumps({"status": "INVALID_ARGUMENTS"}))
        return 2
    if not 1 <= args.timeout <= 60 or not 1 <= args.max_items <= 1000:
        parser.error("timeout must be 1–60 and max-items must be 1–1000")
    logging.disable(logging.CRITICAL)
    conn = None
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            conn, status = connect_cloud(args)
            if status != "OK":
                print(json.dumps({"status": status, "cloud": args.cloud or "local-env"}))
                return 1
            report = discover(conn, args)
        print(json.dumps(report, indent=2, sort_keys=True))
        results = list(report["services"].values()) + list(report["inventory"].values())
        return 3 if any(result["status"] not in ("OK", "NOT_ADVERTISED") or result.get("truncated") for result in results) else 0
    except ImportError:
        print(json.dumps({"status": "SDK_NOT_INSTALLED"}))
        return 2
    except Exception as error:
        print(json.dumps({"status": failure_status(error)}))
        return 1
    finally:
        if conn is not None:
            try:
                try:
                    conn.session.session.close()
                finally:
                    conn.close()
            except Exception:
                print("Connection cleanup failed.", file=sys.stderr)


if __name__ == "__main__":
    sys.exit(main())
