"""Offline checks for discovery output, scope, bounds and transport safeguards."""

from contextlib import ExitStack, redirect_stderr, redirect_stdout
import importlib.util
from io import StringIO
import json
import os
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch


MODULE_PATH = Path(__file__).resolve().parents[1] / "python/discovery/discover.py"
SPEC = importlib.util.spec_from_file_location("discovery", MODULE_PATH)
discovery = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(discovery)


class DiscoveryTests(unittest.TestCase):
    def fake_connection(self, service_names, interface="public", project_id="project-id"):
        methods = (
            "regions domains projects groups roles role_assignments availability_zones "
            "hypervisors aggregates flavors types clusters cluster_templates services"
        ).split()
        proxies = {}
        for service in service_names:
            proxy = SimpleNamespace(
                get_endpoint_data=lambda: SimpleNamespace(api_version=(3, 0)),
                get_project=lambda project_id: {"id": project_id},
                get_quota_set=lambda project_id, **kwargs: {"volumes": 5},
                get_type_encryption=lambda type_id: {"volume_type_id": type_id, "cipher": "approved-cipher"},
            )
            for method in methods:
                setattr(proxy, method, lambda **kwargs: iter(()))
            proxies[service] = proxy
        catalog = [
            {"type": service, "name": service, "endpoints": [
                {"interface": name, "region": "verified-region", "url": f"https://{name}.invalid/v3"}
                for name in ("internal", "public")
            ]}
            for service in service_names
        ]
        access = SimpleNamespace(project_id=project_id, user_id="user-id", service_catalog=SimpleNamespace(catalog=catalog))
        allowed = []
        conn = SimpleNamespace(
            session=SimpleNamespace(auth=SimpleNamespace(get_access=lambda session: access), session=SimpleNamespace(allow_endpoint=allowed.append)),
            config=SimpleNamespace(
                region_name="verified-region", config={"auth_type": "password"},
                get_region_name=lambda service: "verified-region", get_interface=lambda service: interface,
                get_endpoint=lambda service: None, get_service_type=lambda service: service,
                get_service_name=lambda service: None,
            ),
        )
        for service, proxy in proxies.items():
            setattr(conn, discovery.SERVICES[service], proxy)
        return conn, proxies, allowed

    def test_transport_rejects_http_without_approval_and_malformed_urls(self):
        self.assertEqual(discovery.endpoint_status("http://cloud.invalid/v3"), "HTTP_REQUIRES_APPROVAL")
        self.assertEqual(discovery.endpoint_status("http://cloud.invalid/v3", True), "OK")
        self.assertEqual(discovery.endpoint_status("https://cloud.invalid/v3"), "OK")
        for endpoint in (
            "https://user:secret@cloud.invalid/v3", "https://cloud.invalid/v3?token=secret",
            "https://cloud.invalid/v3#secret", "https://cloud.invalid:bad/v3",
            "file:///credentials", "https:///v3", None,
        ):
            with self.subTest(endpoint=endpoint):
                self.assertEqual(discovery.endpoint_status(endpoint, True), "INVALID_ENDPOINT")

    def test_reported_endpoint_excludes_credentials_query_and_fragment(self):
        self.assertEqual(
            discovery.safe_url("https://user:secret@cloud.invalid:5000/v3?token=secret#secret"),
            "https://cloud.invalid:5000/v3",
        )
        self.assertEqual(discovery.safe_url("https://[2001:db8::1]:5000/v3"), "https://[2001:db8::1]:5000/v3")
        self.assertEqual(discovery.safe_url("https://cloud.invalid:bad/v3"), discovery.UNKNOWN)

    def test_explicit_fields_exclude_secret_payloads_and_arbitrary_metadata(self):
        resource = {
            "id": "image-id", "name": "approved-image", "visibility": "private",
            "password": "sensitive-value", "properties": {"secret": "sensitive-value"},
            "locations": [{"url": "https://user:sensitive-value@store.invalid"}],
            "scope": {"project": {"id": "project-id"}, "token": "sensitive-value"},
        }
        result = discovery.pick(resource, "id name visibility scope.project.id")
        self.assertEqual(result["scope.project.id"], "project-id")
        self.assertNotIn("sensitive-value", json.dumps(result))
        self.assertEqual(discovery.pick(resource, "locations"), {"locations": None})

    def test_pagination_consumes_only_one_extra_record_and_reports_truncation(self):
        consumed = []

        def records():
            for number in range(1000):
                consumed.append(number)
                yield {"id": number}

        result = discovery.collect(records, "id", max_items=2)
        self.assertEqual(consumed, [0, 1, 2])
        self.assertEqual(result["count"], 2)
        self.assertTrue(result["truncated"])

    def test_failure_during_pagination_preserves_partial_data_without_error_body(self):
        class Denied(Exception):
            status_code = 403

        def records():
            yield {"id": "visible-record"}
            raise Denied("token=sensitive-value; raw server response")

        result = discovery.collect(records, "id", max_items=10)
        self.assertEqual(result["status"], "ACCESS_DENIED")
        self.assertEqual(result["count"], 1)
        self.assertNotIn("sensitive-value", json.dumps(result))

    def test_unpaginated_inventory_avoids_rejected_limits_and_marker_loops(self):
        from keystoneauth1.session import Session
        from openstack.identity.v3._proxy import Proxy as IdentityProxy
        from openstack.network.v2._proxy import Proxy as NetworkProxy
        from requests import Response

        identity = IdentityProxy(session=Session(), endpoint_override="https://identity.invalid/v3")
        network = NetworkProxy(session=Session(), endpoint_override="https://network.invalid/v2.0")
        conn, proxies, _ = self.fake_connection(["identity", "network"])
        for name in ("availability_zones", "networks", "subnets", "routers", "ips", "security_groups", "security_group_rules"):
            setattr(proxies["network"], name, lambda **kwargs: iter(()))
        proxies["network"].get_quota = lambda project_id: {}
        records = {
            "regions": [{"id": "region-one"}],
            "roles": [{"id": "role-one", "name": "reader"}],
            "role_assignments": [{"role": {"id": "role-one"}, "scope": {"project": {"id": "project-id"}}}],
            "extensions": [{"alias": "routing", "name": "Routing"}],
            "agents": [{"id": "agent-one", "agent_type": "test-agent"}],
        }

        def response_for(url, **kwargs):
            key = url.rstrip("/").split("/")[-1]
            self.assertNotIn("limit", kwargs["params"])
            self.assertNotIn("marker", kwargs["params"])
            response = Response()
            response.status_code = 200
            response._content = json.dumps({key: records[key], "links": {"next": None}}).encode()
            return response

        for name in ("regions", "roles", "role_assignments"):
            setattr(proxies["identity"], name, getattr(identity, name))
        for name in ("extensions", "agents"):
            setattr(proxies["network"], name, getattr(network, name))
        args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=True)
        with patch.object(identity, "get", side_effect=response_for) as identity_get, \
                patch.object(network, "get", side_effect=response_for) as network_get:
            report = discovery.discover(conn, args)
        self.assertEqual(identity_get.call_count, 3)
        self.assertEqual(network_get.call_count, 2)
        for name in ("regions", "roles", "current_role_assignments", "network_extensions", "network_agents"):
            self.assertEqual(report["inventory"][name]["status"], "OK")
            self.assertEqual(report["inventory"][name]["count"], 1)

    def test_real_next_links_are_followed_without_synthetic_pagination(self):
        from keystoneauth1.session import Session
        from openstack.identity.v3._proxy import Proxy
        from requests import Response

        proxy = Proxy(session=Session(), endpoint_override="https://identity.invalid/v3")
        responses = []
        for number, next_link in ((1, "https://identity.invalid/v3/roles?marker=role-one"), (2, None)):
            response = Response()
            response.status_code = 200
            response._content = json.dumps({"roles": [{"id": f"role-{number}"}], "links": [
                {"rel": "next", "href": next_link}
            ] if next_link else []}).encode()
            responses.append(response)
        with patch.object(proxy, "get", side_effect=responses) as get:
            result = discovery.collect(proxy.roles, "id", max_items=5)
        self.assertEqual(result["status"], "OK")
        self.assertEqual(result["count"], 2)
        self.assertEqual(get.call_count, 2)

    def test_compute_and_magnum_service_lists_avoid_unsupported_pagination(self):
        from keystoneauth1.session import Session
        from openstack.compute.v2._proxy import Proxy as ComputeProxy
        from openstack.container_infrastructure_management.v1._proxy import Proxy as MagnumProxy
        from requests import Response

        magnum_service = "container-infrastructure-management"
        compute = ComputeProxy(session=Session(), endpoint_override="https://compute.invalid/v2.1", default_microversion="2.1")
        magnum = MagnumProxy(session=Session(), endpoint_override="https://magnum.invalid/v1")
        conn, proxies, _ = self.fake_connection(["compute", magnum_service])
        proxies["compute"].services = compute.services
        proxies[magnum_service].services = magnum.services

        def response_for(url, **kwargs):
            self.assertNotIn("limit", kwargs["params"])
            self.assertNotIn("marker", kwargs["params"])
            is_compute = url == "/os-services"
            self.assertEqual(kwargs["params"], {"binary": "nova-compute"} if is_compute else {})
            records = [{
                "id": number, "binary": "nova-compute" if is_compute else "magnum-conductor",
                "host": f"host-{number}", "state": "up", "status": "enabled",
                "zone": "verified-zone", "forced_down": False,
                "disabled_reason": "sensitive-value",
            } for number in range(3)]
            response = Response()
            response.status_code = 200
            response._content = json.dumps({"services" if is_compute else "mservices": records}).encode()
            return response

        args = SimpleNamespace(cloud="test", allow_http=False, max_items=2, summary=False)
        with patch.object(compute, "get", side_effect=response_for) as compute_get, \
                patch.object(magnum, "get", side_effect=response_for) as magnum_get:
            report = discovery.discover(conn, args)
        compute_get.assert_called_once()
        magnum_get.assert_called_once()
        for name in ("compute_services", "container_services"):
            result = report["inventory"][name]
            self.assertEqual(result["status"], "OK")
            self.assertEqual(result["count"], 2)
            self.assertTrue(result["truncated"])
            self.assertEqual(result["items"][0]["state"], "up")
            self.assertNotIn("disabled_reason", result["items"][0])
        self.assertEqual(report["inventory"]["compute_services"]["items"][0]["availability_zone"], "verified-zone")
        self.assertFalse(report["inventory"]["compute_services"]["items"][0]["is_forced_down"])
        self.assertNotIn("sensitive-value", json.dumps(report))

    def test_sdk_quota_detail_normalization_preserves_limits_usage_and_reservations(self):
        from keystoneauth1.session import Session
        from openstack.compute.v2._proxy import Proxy as ComputeProxy
        from openstack.block_storage.v3._proxy import Proxy as StorageProxy
        from requests import Response

        compute = ComputeProxy(session=Session(), endpoint_override="https://compute.invalid/v2.1", default_microversion="2.1")
        storage = StorageProxy(session=Session(), endpoint_override="https://storage.invalid/v3")
        conn, proxies, _ = self.fake_connection(["compute", "block-storage"])
        proxies["compute"].get_quota_set = compute.get_quota_set
        proxies["block-storage"].get_quota_set = storage.get_quota_set
        quota_fields = {
            "compute_quotas": ("instances", "cores", "ram", "server_groups", "server_group_members"),
            "storage_quotas": ("volumes", "gigabytes", "snapshots", "backups", "backup_gigabytes"),
        }

        def response_for(url, **kwargs):
            section = "compute_quotas" if url.endswith("/detail") else "storage_quotas"
            expected_url = "/os-quota-sets/project-id" + ("/detail" if section == "compute_quotas" else "")
            self.assertEqual(url, expected_url)
            self.assertEqual(kwargs.get("params", {}), {} if section == "compute_quotas" else {"usage": True})
            body = {field: {"limit": number + 10, "in_use": number + 2, "reserved": number}
                    for number, field in enumerate(quota_fields[section])}
            body["unapproved_backend_field"] = {"limit": "sensitive-value", "in_use": "sensitive-value", "reserved": "sensitive-value"}
            body["key_pairs" if section == "compute_quotas" else "per_volume_gigabytes"] = 25
            response = Response()
            response.status_code = 200
            response._content = json.dumps({"quota_set": body}).encode()
            return response

        args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=False)
        with patch.object(compute, "get", side_effect=response_for) as compute_get, \
                patch.object(storage, "get", side_effect=response_for) as storage_get:
            report = discovery.discover(conn, args)
        compute_get.assert_called_once()
        storage_get.assert_called_once()
        for section, fields in quota_fields.items():
            self.assertEqual(report["inventory"][section]["status"], "OK")
            result = report["inventory"][section]["items"][0]
            for number, field in enumerate(fields):
                self.assertEqual(result[field], number + 10)
                self.assertEqual(result[f"usage.{field}"], number + 2)
                self.assertEqual(result[f"reservation.{field}"], number)
        self.assertEqual(report["inventory"]["compute_quotas"]["items"][0]["key_pairs"], 25)
        self.assertEqual(report["inventory"]["storage_quotas"]["items"][0]["per_volume_gigabytes"], 25)
        self.assertNotIn("sensitive-value", json.dumps(report))

    def test_service_access_failures_do_not_retry_or_mutate_resources(self):
        from keystoneauth1.session import Session
        from openstack.compute.v2._proxy import Proxy as ComputeProxy
        from openstack.container_infrastructure_management.v1._proxy import Proxy as MagnumProxy
        from requests import Response

        for service, proxy_class, section, following in (
            ("compute", ComputeProxy, "compute_services", "host_aggregates"),
            ("container-infrastructure-management", MagnumProxy, "container_services", "container_clusters"),
        ):
            for status in (403, 401):
                with self.subTest(service=service, status=status), ExitStack() as stack:
                    conn, proxies, _ = self.fake_connection([service])
                    proxy = proxy_class(session=Session(), endpoint_override="https://service.invalid/v1",
                                        default_microversion="2.1" if service == "compute" else None)
                    proxies[service].services = proxy.services
                    response = Response()
                    response.status_code = status
                    response._content = json.dumps({"error": {"message": "sensitive-value"}}).encode()
                    get = stack.enter_context(patch.object(proxy, "get", return_value=response))
                    access = stack.enter_context(patch.object(conn.session.auth, "get_access", wraps=conn.session.auth.get_access))
                    blocked_methods = ["post", "put", "patch", "delete"]
                    if service != "compute":
                        blocked_methods += ["get_cluster_certificate", "create_cluster_certificate"]
                    mutations = [stack.enter_context(patch.object(proxy, name)) for name in blocked_methods]
                    args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=False)
                    report = discovery.discover(conn, args)
                    get.assert_called_once()
                    access.assert_called_once()
                    for mutation in mutations:
                        mutation.assert_not_called()
                    self.assertEqual(report["inventory"][section]["status"], "ACCESS_DENIED" if status == 403 else "AUTHENTICATION_FAILED")
                    self.assertEqual(report["inventory"][following]["status"], "OK" if status == 403 else "NOT_CHECKED")
                    self.assertNotIn("sensitive-value", json.dumps(report))

    def test_sdk_flavor_and_image_aliases_preserve_capacity_and_integrity_metadata(self):
        from openstack.compute.v2.flavor import Flavor
        from openstack.image.v2.image import Image

        conn, proxies, _ = self.fake_connection(["compute", "image"])
        flavor = Flavor.existing(**{
            "id": "flavor-one", "vcpus": 4, "ram": 8192, "disk": 40, "swap": "512",
            "OS-FLV-EXT-DATA:ephemeral": 10, "OS-FLV-DISABLED:disabled": True,
            "extra_specs": {"unapproved_field": "sensitive-value"},
        })
        image = Image.existing(
            id="image-one", architecture="x86_64", size=1024, virtual_size=2048,
            os_hash_algo="sha512", os_hash_value="approved-digest", properties={"unapproved_field": "sensitive-value"},
        )
        proxies["compute"].flavors = lambda **kwargs: iter([flavor])
        proxies["image"].images = lambda **kwargs: iter([image])
        args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=False)
        report = discovery.discover(conn, args)
        result = report["inventory"]["flavors"]["items"][0]
        self.assertTrue(result["is_disabled"])
        self.assertEqual(result["ephemeral"], 10)
        self.assertEqual(result["swap"], 512)
        result = report["inventory"]["images"]["items"][0]
        for field, value in (("architecture", "x86_64"), ("size", 1024), ("virtual_size", 2048),
                             ("hash_algo", "sha512"), ("hash_value", "approved-digest")):
            self.assertEqual(result[field], value)
        self.assertNotIn("sensitive-value", json.dumps(report))

    def test_empty_missing_and_denied_results_are_distinct(self):
        self.assertEqual(discovery.collect(lambda: iter(()), "id", 1)["status"], "OK")
        self.assertEqual(discovery.collect(lambda: None, "id", 1, True)["status"], "NOT_FOUND")
        error = RuntimeError("secret response")
        error.status_code = 401
        self.assertEqual(discovery.failure_status(error), "AUTHENTICATION_FAILED")
        error.status_code = 404
        self.assertEqual(discovery.failure_status(error), "NOT_FOUND")

    def test_cli_validates_bounds_before_loading_credentials(self):
        for options in (("--timeout", "0"), ("--timeout", "61"), ("--max-items", "0"), ("--max-items", "1001")):
            with self.subTest(options=options), patch.object(discovery, "connect_cloud") as connect, redirect_stderr(StringIO()):
                with self.assertRaises(SystemExit) as error:
                    discovery.main(["--cloud", "test", *options])
                self.assertEqual(error.exception.code, 2)
                connect.assert_not_called()

    def test_http_preflight_stops_before_authentication(self):
        output = StringIO()
        with patch.object(discovery, "connect_cloud", return_value=(None, "HTTP_REQUIRES_APPROVAL")), \
                patch.object(discovery, "discover") as inventory, redirect_stdout(output):
            self.assertEqual(discovery.main(["--cloud", "test"]), 1)
        inventory.assert_not_called()
        self.assertEqual(json.loads(output.getvalue())["status"], "HTTP_REQUIRES_APPROVAL")

    def test_top_level_failure_does_not_print_exception_secrets(self):
        output = StringIO()
        with patch.object(discovery, "connect_cloud", side_effect=RuntimeError("token=sensitive-value")), redirect_stdout(output):
            self.assertEqual(discovery.main(["--cloud", "test"]), 1)
        self.assertEqual(json.loads(output.getvalue()), {"status": "REQUEST_FAILED"})

    def test_invalid_arguments_do_not_echo_mistaken_credentials(self):
        for options in (("--timeout", "sensitive-value"), ("--os-password", "sensitive-value")):
            output, errors = StringIO(), StringIO()
            with self.subTest(options=options), patch.object(discovery, "connect_cloud") as connect, redirect_stdout(output), redirect_stderr(errors):
                self.assertEqual(discovery.main(["--cloud", "test", *options]), 2)
                connect.assert_not_called()
            self.assertNotIn("sensitive-value", output.getvalue() + errors.getvalue())
            self.assertEqual(json.loads(output.getvalue())["status"], "INVALID_ARGUMENTS")

    def test_request_guard_blocks_unapproved_transport_origins_and_mutations(self):
        import requests

        session = discovery.session_constructor("https://identity.invalid/v3", False)()
        transport = session.session
        self.assertFalse(transport.trust_env)
        transport.allow_endpoint("https://compute.invalid/v2.1")
        try:
            for method, url in (
                ("GET", "http://identity.invalid/v3"),
                ("GET", "https://unapproved.invalid/v3"),
                ("POST", "https://compute.invalid/v2.1/servers"),
                ("DELETE", "https://compute.invalid/v2.1/servers/server-id"),
            ):
                request = requests.Request(method, url).prepare()
                with self.subTest(method=method, url=url), self.assertRaises(RuntimeError) as error, patch.object(requests.Session, "send") as send:
                    transport.send(request, verify=True)
                    send.assert_not_called()
                self.assertEqual(discovery.failure_status(error.exception), "TRANSPORT_POLICY_BLOCKED")
            for method, url in (("POST", "https://identity.invalid/v3/auth/tokens"), ("GET", "https://compute.invalid/v2.1/servers?limit=2")):
                request = requests.Request(method, url).prepare()
                with patch.object(requests.Session, "send", return_value="safe-response") as send:
                    self.assertEqual(transport.send(request, verify=True), "safe-response")
                    self.assertFalse(send.call_args.kwargs["allow_redirects"])
        finally:
            transport.close()

    def test_sdk_session_disables_redirects_and_automatic_401_retry(self):
        from keystoneauth1.session import Session

        session = discovery.session_constructor("https://identity.invalid/v3", False)()
        try:
            with patch.object(Session, "request", return_value="safe-response") as request:
                self.assertEqual(session.request("https://identity.invalid/v3", "GET", redirect=True, allow_reauth=True), "safe-response")
                self.assertFalse(request.call_args.kwargs["redirect"])
                self.assertFalse(request.call_args.kwargs["allow_reauth"])
        finally:
            session.session.close()

    def test_dictionary_next_link_is_reported_incomplete_without_disclosing_body(self):
        import requests

        session = discovery.session_constructor("https://identity.invalid/v3", False)()
        transport = session.session
        request = requests.Request("GET", "https://identity.invalid/v3/roles").prepare()
        try:
            for next_link in (None, "https://identity.invalid/v3/roles?marker=sensitive-value"):
                response = requests.Response()
                response.status_code = 200
                response.headers["Content-Type"] = "application/json"
                response._content = json.dumps({"roles": [{"id": "role-one"}], "links": {"next": next_link}}).encode()
                with patch.object(requests.Session, "send", return_value=response) as send:
                    if next_link:
                        result = discovery.collect(lambda: [transport.send(request, verify=True)], "id", 5)
                        self.assertEqual(result["status"], "UNSUPPORTED_PAGINATION")
                        self.assertNotIn("sensitive-value", json.dumps(result))
                    else:
                        self.assertIs(transport.send(request, verify=True), response)
                    self.assertEqual(send.call_count, 1)
        finally:
            transport.close()

    def test_request_preparation_ignores_netrc_and_environment_proxies(self):
        import requests

        session = discovery.session_constructor("https://identity.invalid/v3", False)()
        transport = session.session
        try:
            with patch("requests.sessions.get_netrc_auth") as netrc, patch("requests.sessions.get_environ_proxies") as proxies:
                prepared = transport.prepare_request(requests.Request("GET", "https://identity.invalid/v3"))
                settings = transport.merge_environment_settings(prepared.url, {}, False, None, None)
                netrc.assert_not_called()
                proxies.assert_not_called()
                self.assertNotIn("Authorization", prepared.headers)
                self.assertEqual(settings["proxies"], {})
        finally:
            transport.close()

    def test_interface_preferences_and_unrestricted_interface_selection(self):
        for interface in (["internal", "public"], ["public", "internal"], None):
            with self.subTest(interface=interface):
                conn, _, allowed = self.fake_connection(["identity"], interface=interface)
                args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=True)
                report = discovery.discover(conn, args)
                self.assertEqual(report["services"]["identity"]["status"], "OK")
                expected = [f"https://{interface[0]}.invalid/v3"] if interface else ["https://internal.invalid/v3", "https://public.invalid/v3"]
                self.assertEqual(allowed, expected)

    def test_magnum_catalog_aliases_select_only_the_preferred_region_endpoint(self):
        service = "container-infrastructure-management"
        for alias in ("container-infra", "container-infrastructure"):
            with self.subTest(alias=alias):
                conn, proxies, allowed = self.fake_connection([service], interface=["internal", "public"])
                entry = conn.session.auth.get_access(conn.session).service_catalog.catalog[0]
                entry["type"] = alias
                entry["endpoints"] = [
                    {"interface": "internal", "region_id": "other-region", "url": "https://other.invalid/v1"},
                    {"interface": "public", "region": "verified-region", "url": "https://public.invalid/v1"},
                    {"interface": "internal", "region_id": "verified-region", "url": "https://internal.invalid/v1"},
                ]
                args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=True)
                with patch.object(proxies[service], "clusters", return_value=iter(())) as clusters, \
                        patch.object(proxies[service], "cluster_templates", return_value=iter(())) as templates:
                    report = discovery.discover(conn, args)
                self.assertEqual(report["services"][service]["status"], "OK")
                self.assertEqual(allowed, ["https://internal.invalid/v1"])
                clusters.assert_called_once_with(max_items=6)
                templates.assert_called_once_with(max_items=6)

    def test_magnum_without_a_selected_region_does_not_query_cluster_inventory(self):
        service = "container-infrastructure-management"
        conn, proxies, allowed = self.fake_connection([service])
        entry = conn.session.auth.get_access(conn.session).service_catalog.catalog[0]
        entry["type"] = "container-infra"
        for endpoint in entry["endpoints"]:
            endpoint["region"] = "other-region"
        args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=True)
        with patch.object(proxies[service], "clusters") as clusters, \
                patch.object(proxies[service], "cluster_templates") as templates:
            report = discovery.discover(conn, args)
        self.assertEqual(report["services"][service]["status"], "NO_SELECTED_ENDPOINT")
        self.assertEqual(allowed, [])
        self.assertNotIn("container_clusters", report["inventory"])
        clusters.assert_not_called()
        templates.assert_not_called()

    def test_magnum_sdk_pagination_is_bounded_and_excludes_sensitive_fields(self):
        from keystoneauth1.session import Session
        from openstack.container_infrastructure_management.v1._proxy import Proxy
        from requests import Response

        service = "container-infrastructure-management"
        proxy = Proxy(session=Session(), endpoint_override="https://magnum.invalid/v1")
        conn, proxies, _ = self.fake_connection([service])
        proxies[service].clusters = proxy.clusters
        proxies[service].cluster_templates = proxy.cluster_templates
        requests_by_resource = {"clusters": [], "clustertemplates": []}

        def response_for(url, **kwargs):
            key = url.rstrip("/").split("/")[-1]
            requests_by_resource[key].append(kwargs["params"])
            page = len(requests_by_resource[key])
            self.assertLessEqual(page, 2)
            numbers = (1,) if page == 1 else (2, 3, 4)
            records = [{
                "uuid": f"{key}-{number}", "name": f"approved-{number}",
                "status": "CREATE_COMPLETE", "node_count": 3, "coe": "kubernetes",
                "public": False, "tls_disabled": False, "master_lb_enabled": True,
                "labels": {"token": "sensitive-value"},
                "http_proxy": "http://user:sensitive-value@proxy.invalid",
                "https_proxy": "https://user:sensitive-value@proxy.invalid",
                "reason": "sensitive-value", "status_reason": "sensitive-value",
                "csr": "sensitive-value", "pem": "sensitive-value",
            } for number in numbers]
            response = Response()
            response.status_code = 200
            response._content = json.dumps({key: records, "links": [{
                "rel": "next", "href": f"https://magnum.invalid/v1/{key}?marker={key}-{numbers[-1]}&limit=2",
            }]}).encode()
            return response

        args = SimpleNamespace(cloud="test", allow_http=False, max_items=2, summary=False)
        with patch.object(proxy, "get", side_effect=response_for):
            report = discovery.discover(conn, args)
        for key, section in (("clusters", "container_clusters"), ("clustertemplates", "container_cluster_templates")):
            result = report["inventory"][section]
            self.assertEqual(result["status"], "OK")
            self.assertEqual(result["count"], 2)
            self.assertTrue(result["truncated"])
            self.assertEqual([item["uuid"] for item in result["items"]], [f"{key}-1", f"{key}-2"])
            self.assertEqual(requests_by_resource[key][0], {"limit": 3})
            self.assertEqual(requests_by_resource[key][1]["marker"], [f"{key}-1"])
            for item in result["items"]:
                for field in ("labels", "http_proxy", "https_proxy", "reason", "status_reason", "csr", "pem"):
                    self.assertNotIn(field, item)
        self.assertEqual(report["inventory"]["container_clusters"]["items"][0]["node_count"], 3)
        template = report["inventory"]["container_cluster_templates"]["items"][0]
        self.assertEqual(template["coe"], "kubernetes")
        self.assertFalse(template["is_public"])
        self.assertFalse(template["is_tls_disabled"])
        self.assertTrue(template["is_master_lb_enabled"])
        self.assertNotIn("sensitive-value", json.dumps(report))

    def test_magnum_denied_inventory_does_not_request_or_create_certificates(self):
        from keystoneauth1.session import Session
        from openstack.container_infrastructure_management.v1._proxy import Proxy
        from requests import Response

        service = "container-infrastructure-management"
        proxy = Proxy(session=Session(), endpoint_override="https://magnum.invalid/v1")
        conn, proxies, _ = self.fake_connection([service])
        proxies[service].clusters = proxy.clusters
        proxies[service].cluster_templates = proxy.cluster_templates
        responses = []
        for status, body in ((403, {"error": {"message": "sensitive-value"}}), (200, {"clustertemplates": []})):
            response = Response()
            response.status_code = status
            response._content = json.dumps(body).encode()
            responses.append(response)
        args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=False)
        with patch.object(proxy, "get", side_effect=responses) as get, \
                patch.object(proxy, "get_cluster_certificate") as get_certificate, \
                patch.object(proxy, "create_cluster_certificate") as create_certificate:
            report = discovery.discover(conn, args)
        self.assertEqual(report["inventory"]["container_clusters"]["status"], "ACCESS_DENIED")
        self.assertEqual(report["inventory"]["container_clusters"]["count"], 0)
        self.assertEqual(report["inventory"]["container_cluster_templates"]["status"], "OK")
        self.assertEqual(get.call_count, 2)
        self.assertEqual([call.args[0] for call in get.call_args_list], ["/clusters", "/clustertemplates"])
        get_certificate.assert_not_called()
        create_certificate.assert_not_called()
        self.assertNotIn("sensitive-value", json.dumps(report))

    def test_summary_excludes_identifiers_in_encryption_sections(self):
        conn, proxies, _ = self.fake_connection(["block-storage"])
        proxies["block-storage"].types = lambda **kwargs: iter([{"id": "private-volume-type-id"}])
        args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=True)
        report = discovery.discover(conn, args)
        self.assertEqual(report["inventory"]["volume_encryption"]["count"], 1)
        self.assertNotIn("private-volume-type-id", json.dumps(report))

    def test_unscoped_authentication_does_not_expand_project_queries(self):
        conn, proxies, _ = self.fake_connection(["identity", "compute"], project_id=None)
        args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=True)
        with patch.object(proxies["identity"], "role_assignments") as roles, patch.object(proxies["compute"], "get_quota_set") as quotas:
            report = discovery.discover(conn, args)
        roles.assert_not_called()
        quotas.assert_not_called()
        self.assertEqual(report["inventory"]["current_role_assignments"]["status"], "NO_PROJECT_SCOPE")
        self.assertEqual(report["inventory"]["compute_quotas"]["status"], "NO_PROJECT_SCOPE")

    def test_authentication_failure_stops_following_inventory_requests(self):
        conn, proxies, _ = self.fake_connection(["identity"])
        args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=True)
        error = RuntimeError("secret response")
        error.status_code = 401
        with patch.object(proxies["identity"], "roles", side_effect=error), patch.object(proxies["identity"], "get_project") as project:
            report = discovery.discover(conn, args)
        project.assert_not_called()
        self.assertEqual(report["inventory"]["roles"]["status"], "AUTHENTICATION_FAILED")
        self.assertEqual(report["inventory"]["current_project"]["status"], "NOT_CHECKED")

    def test_disabled_tls_and_persistent_auth_cache_stop_before_connection(self):
        args = SimpleNamespace(cloud="test", region=None, timeout=10, allow_http=False)
        with patch("openstack.config.OpenStackConfig") as factory, patch("openstack.connection.Connection") as connect:
            loader = factory.return_value
            loader.cloud_config = {"cache": {"auth": True}}
            self.assertEqual(discovery.connect_cloud(args)[1], "PERSISTENT_AUTH_CACHE_NOT_SUPPORTED")
            loader.get_one.assert_not_called()
            loader.cloud_config = {}
            loader.get_one.return_value.config = {"verify": False}
            self.assertEqual(discovery.connect_cloud(args)[1], "TLS_VERIFICATION_REQUIRED")
            connect.assert_not_called()

    def test_env_file_preserves_literal_password_characters_without_execution(self):
        lines = [
            'OPENSTACK_AUTH_URL=https://identity.invalid/v3',
            'OPENSTACK_HORIZON_URL=https://console.invalid',
            'OPENSTACK_USERNAME=test-user',
            'OPENSTACK_PASSWORD=literal#$$=back\\slash$(no-command)',
            'OPENSTACK_PROJECT_NAME=test-project',
            'OPENSTACK_USER_DOMAIN_NAME=test-domain',
            'OPENSTACK_PROJECT_DOMAIN_NAME=test-domain',
        ]
        with tempfile.TemporaryDirectory(prefix='openstack-discovery-test-') as directory:
            path = Path(directory) / '.env'
            path.write_text('\n'.join(lines) + '\n')
            path.chmod(0o600)
            auth = discovery.env_auth(path)
            self.assertEqual(auth['password'], 'literal#$$=back\\slash$(no-command)')
            self.assertNotIn('horizon_url', auth)
            path.write_text('\n'.join(lines).replace('OPENSTACK_PASSWORD=literal#$$=back\\slash$(no-command)', 'OPENSTACK_PASSWORD=" spaces # $ = \\"quoted\\" "') + '\n')
            self.assertEqual(discovery.env_auth(path)['password'], ' spaces # $ = "quoted" ')
        self.assertFalse(Path(directory).exists())

    def test_env_file_rejects_missing_duplicate_or_unrestricted_fields(self):
        with tempfile.TemporaryDirectory(prefix='openstack-discovery-test-') as directory:
            path = Path(directory) / '.env'
            path.write_text('OPENSTACK_PASSWORD=sensitive-value\n')
            path.chmod(0o600)
            with self.assertRaises(ValueError):
                discovery.env_auth(path)
            path.write_text('OPENSTACK_PASSWORD=one\nOPENSTACK_PASSWORD=two\n')
            with self.assertRaises(ValueError):
                discovery.env_auth(path)
            path.chmod(0o644)
            with self.assertRaises(ValueError):
                discovery.env_auth(path)
        self.assertFalse(Path(directory).exists())

    def test_env_source_reuses_http_preflight_without_named_cloud_or_environment_auth(self):
        auth = {
            'auth_url': 'http://identity.invalid/v3', 'username': 'test-user',
            'password': 'sensitive-value', 'project_name': 'test-project',
            'user_domain_name': 'test-domain', 'project_domain_name': 'test-domain',
        }
        with tempfile.TemporaryDirectory(prefix='openstack-discovery-test-') as directory:
            path = Path(directory) / '.env'
            path.write_text('\n'.join(f'OPENSTACK_{key.upper()}={value}' for key, value in auth.items()) + '\n')
            path.chmod(0o600)
            args = SimpleNamespace(cloud=None, env_file=str(path), region=None, timeout=10, allow_http=False)
            with patch.dict(os.environ, {'OS_USERNAME': 'unrelated-user'}), patch('openstack.connection.Connection') as connect:
                conn, status = discovery.connect_cloud(args)
            self.assertIsNone(conn)
            self.assertEqual(status, 'HTTP_REQUIRES_APPROVAL')
            connect.assert_not_called()
        self.assertFalse(Path(directory).exists())

    def test_identity_callbacks_use_identity_proxy_when_other_services_exist(self):
        calls = []

        class Proxy:
            def get_endpoint_data(self):
                return SimpleNamespace(api_version=(3, 0))

            def __getattr__(self, method):
                def request(*args, **kwargs):
                    calls.append(method)
                    return {"id": "project-id"} if method in ("get_project", "get_quota_set") else iter(())
                return request

        identity, compute = Proxy(), Proxy()
        catalog = [
            {"type": service, "endpoints": [{"interface": "public", "region": "verified-region", "url": "https://cloud.invalid/v3"}]}
            for service in ("identity", "compute")
        ]
        access = SimpleNamespace(project_id="project-id", user_id="user-id", service_catalog=SimpleNamespace(catalog=catalog))
        conn = SimpleNamespace(
            session=SimpleNamespace(auth=SimpleNamespace(get_access=lambda session: access), session=SimpleNamespace(allow_endpoint=lambda url: None)),
            config=SimpleNamespace(
                region_name="verified-region", config={"auth_type": "password"},
                get_region_name=lambda service: "verified-region", get_interface=lambda service: "public",
                get_endpoint=lambda service: None, get_service_type=lambda service: service,
                get_service_name=lambda service: None,
            ),
            identity=identity, compute=compute,
        )
        args = SimpleNamespace(cloud="test", allow_http=False, max_items=5, summary=True)
        with patch.object(identity, "regions", create=True, side_effect=lambda **kwargs: iter([{"id": "verified-region"}])) as regions:
            report = discovery.discover(conn, args)
            regions.assert_called_once_with()
        self.assertEqual(report["inventory"]["regions"]["count"], 1)
        self.assertNotIn("items", report["inventory"]["regions"])
        self.assertNotIn("scope", report)
        self.assertNotIn("cloud.invalid", json.dumps(report))


if __name__ == "__main__":
    unittest.main()
