import json
import sys
import unittest
from unittest.mock import patch
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from resolve_network import (  # noqa: E402
    ResolverError,
    build_network_list_url,
    extract_network_list,
    normalize_server,
    resolve,
    select_exact_network,
)


class FakeResponse:
    def __init__(self, body=b""):
        self.body = body

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, traceback):
        return False

    def read(self):
        return self.body


class NetworkResolverTests(unittest.TestCase):
    """R8 behavioral coverage updated for the R9 Datacenter-name contract."""

    def test_resolves_distributed_portgroup_with_slash_in_name(self):
        name = "Production Network (192.0.2.0/24)"
        result = select_exact_network(
            [{
                "name": name,
                "network": "dvportgroup-123",
                "type": "DISTRIBUTED_PORTGROUP",
            }],
            name,
            "Production-DC",
        )
        self.assertEqual(result["network_id"], "dvportgroup-123")
        self.assertEqual(
            result["network_type"], "DistributedVirtualPortgroup"
        )
        self.assertEqual(result["network_name"], name)

    def test_resolves_standard_portgroup_without_type_input(self):
        result = select_exact_network(
            [{
                "name": "VM Network",
                "network": "network-12",
                "type": "STANDARD_PORTGROUP",
            }],
            "VM Network",
            "Production-DC",
        )
        self.assertEqual(result["network_type"], "Network")

    def test_resolves_opaque_network_without_type_input(self):
        result = select_exact_network(
            [{
                "name": "NSX Segment",
                "network": "opaqueNetwork-8",
                "type": "OPAQUE_NETWORK",
            }],
            "NSX Segment",
            "Production-DC",
        )
        self.assertEqual(result["network_type"], "OpaqueNetwork")

    def test_requires_exact_name_match(self):
        with self.assertRaisesRegex(
            ResolverError, "No visible vCenter network"
        ):
            select_exact_network(
                [{
                    "name": "Production Network",
                    "network": "dvportgroup-123",
                    "type": "DISTRIBUTED_PORTGROUP",
                }],
                "Production Network (192.0.2.0/24)",
                "Production-DC",
            )

    def test_rejects_ambiguous_exact_name_instead_of_guessing(self):
        networks = [
            {
                "name": "Production",
                "network": "network-1",
                "type": "STANDARD_PORTGROUP",
            },
            {
                "name": "Production",
                "network": "dvportgroup-1",
                "type": "DISTRIBUTED_PORTGROUP",
            },
        ]
        with self.assertRaisesRegex(ResolverError, "is ambiguous"):
            select_exact_network(networks, "Production", "Production-DC")

    def test_accepts_wrapped_vcenter_api_response(self):
        result = extract_network_list({
            "value": [{
                "name": "VM Network",
                "network": "network-1",
                "type": "STANDARD_PORTGROUP",
            }]
        })
        self.assertEqual(len(result), 1)

    def test_network_list_url_is_scoped_by_datacenter_not_network_name(self):
        url = build_network_list_url(
            "https://vcenter.example",
            "datacenter-7",
        )
        parsed = urlsplit(url)
        self.assertEqual(
            parse_qs(parsed.query),
            {"datacenters": ["datacenter-7"]},
        )
        self.assertNotIn("names", parse_qs(parsed.query))

    def test_resolve_runs_session_datacenter_network_and_cleanup(self):
        name = "Production Network (192.0.2.0/24)"
        replies = [
            FakeResponse(json.dumps("session-test-token").encode()),
            FakeResponse(json.dumps([
                {"name": "Production-DC", "datacenter": "datacenter-7"}
            ]).encode()),
            FakeResponse(json.dumps([
                {
                    "name": name,
                    "network": "dvportgroup-123",
                    "type": "DISTRIBUTED_PORTGROUP",
                }
            ]).encode()),
            FakeResponse(b""),
        ]
        seen_requests = []

        def fake_urlopen(request, **kwargs):
            seen_requests.append(request)
            return replies.pop(0)

        env = {
            "TF_VAR_vsphere_user": "test-user",
            "TF_VAR_vsphere_password": "test-password",
            "TF_VAR_vsphere_server": "vcenter.example.test",
        }

        with patch("resolve_network.urlopen", side_effect=fake_urlopen):
            result = resolve(
                {
                    "network_name": name,
                    "datacenter_name": "Production-DC",
                },
                environ=env,
            )

        self.assertEqual(result["network_id"], "dvportgroup-123")
        self.assertEqual(
            [request.method for request in seen_requests],
            ["POST", "GET", "GET", "DELETE"],
        )

        datacenter_query = parse_qs(
            urlsplit(seen_requests[1].full_url).query
        )
        self.assertEqual(
            datacenter_query,
            {"names": ["Production-DC"]},
        )

        network_query = parse_qs(
            urlsplit(seen_requests[2].full_url).query
        )
        self.assertEqual(
            network_query,
            {"datacenters": ["datacenter-7"]},
        )
        self.assertNotIn("test-password", seen_requests[1].full_url)
        self.assertNotIn("test-password", seen_requests[2].full_url)

    def test_resolver_closes_session_when_name_is_not_found(self):
        replies = [
            FakeResponse(json.dumps("session-test-token").encode()),
            FakeResponse(json.dumps([
                {"name": "Production-DC", "datacenter": "datacenter-7"}
            ]).encode()),
            FakeResponse(json.dumps([]).encode()),
            FakeResponse(b""),
        ]
        seen_requests = []

        def fake_urlopen(request, **kwargs):
            seen_requests.append(request)
            return replies.pop(0)

        env = {
            "TF_VAR_vsphere_user": "test-user",
            "TF_VAR_vsphere_password": "test-password",
            "TF_VAR_vsphere_server": "vcenter.example.test",
        }

        with patch("resolve_network.urlopen", side_effect=fake_urlopen):
            with self.assertRaisesRegex(
                ResolverError, "No visible vCenter network"
            ):
                resolve(
                    {
                        "network_name": "Missing Network",
                        "datacenter_name": "Production-DC",
                    },
                    environ=env,
                )

        self.assertEqual(
            [request.method for request in seen_requests],
            ["POST", "GET", "GET", "DELETE"],
        )

    def test_resolve_requires_runtime_credentials(self):
        with self.assertRaisesRegex(ResolverError, "TF_VAR_vsphere_user"):
            resolve(
                {
                    "network_name": "VM Network",
                    "datacenter_name": "Production-DC",
                },
                environ={},
            )

    def test_normalizes_vcenter_server(self):
        self.assertEqual(
            normalize_server("https://vcenter.example:443/"),
            "https://vcenter.example:443",
        )

    def test_rejects_plain_http_server(self):
        with self.assertRaisesRegex(ResolverError, "requires HTTPS"):
            normalize_server("http://vcenter.example")


if __name__ == "__main__":
    unittest.main(verbosity=2)
