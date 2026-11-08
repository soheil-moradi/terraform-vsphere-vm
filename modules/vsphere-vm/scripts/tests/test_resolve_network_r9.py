import ssl
import sys
import unittest
from pathlib import Path
from unittest.mock import patch, ANY

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import resolve_network as resolver


class ResolverNameTests(unittest.TestCase):
    def test_decodes_slash_backslash_and_literal_percent(self):
        self.assertEqual(
            resolver.decode_inventory_name("VLAN-104 (192.0.2.0%2f24)"),
            "VLAN-104 (192.0.2.0/24)",
        )
        self.assertEqual(
            resolver.decode_inventory_name("Ops%5cBackup"),
            "Ops\\Backup",
        )
        self.assertEqual(
            resolver.decode_inventory_name("Literal%252fText"),
            "Literal%2fText",
        )

    def test_decodes_utf8_and_normalizes_unicode(self):
        self.assertEqual(
            resolver.decode_inventory_name("Caf%C3%A9"),
            "Café",
        )

    def test_selects_network_when_vcenter_returns_escaped_slash(self):
        result = resolver.select_exact_network(
            [
                {
                    "name": "VLAN-104 (192.0.2.104%2f24)",
                    "network": "dvportgroup-104",
                    "type": "DISTRIBUTED_PORTGROUP",
                }
            ],
            "VLAN-104 (192.0.2.104/24)",
            "dc-test",
        )
        self.assertEqual(result["network_id"], "dvportgroup-104")
        self.assertEqual(result["network_name"], "VLAN-104 (192.0.2.104/24)")
        self.assertEqual(result["network_type"], "DistributedVirtualPortgroup")

    def test_exact_name_does_not_use_substring_matching(self):
        with self.assertRaisesRegex(resolver.ResolverError, "No visible vCenter network"):
            resolver.select_exact_network(
                [
                    {
                        "name": "Production Network - Backup",
                        "network": "network-1",
                        "type": "STANDARD_PORTGROUP",
                    }
                ],
                "Production Network",
                "DC",
            )

    def test_ambiguous_same_name_is_rejected(self):
        with self.assertRaisesRegex(resolver.ResolverError, "is ambiguous"):
            resolver.select_exact_network(
                [
                    {
                        "name": "Shared Network",
                        "network": "network-1",
                        "type": "STANDARD_PORTGROUP",
                    },
                    {
                        "name": "Shared Network",
                        "network": "dvportgroup-2",
                        "type": "DISTRIBUTED_PORTGROUP",
                    },
                ],
                "Shared Network",
                "DC",
            )

    def test_duplicate_rows_for_same_network_are_collapsed(self):
        result = resolver.select_exact_network(
            [
                {
                    "name": "Shared Network",
                    "network": "network-1",
                    "type": "STANDARD_PORTGROUP",
                },
                {
                    "name": "Shared Network",
                    "network": "network-1",
                    "type": "STANDARD_PORTGROUP",
                },
            ],
            "Shared Network",
            "DC",
        )
        self.assertEqual(result["network_id"], "network-1")

    def test_network_type_is_discovered_without_user_input(self):
        for api_type, expected in (
            ("STANDARD_PORTGROUP", "Network"),
            ("DISTRIBUTED_PORTGROUP", "DistributedVirtualPortgroup"),
            ("OPAQUE_NETWORK", "OpaqueNetwork"),
        ):
            with self.subTest(api_type=api_type):
                result = resolver.select_exact_network(
                    [{"name": "net", "network": "id-1", "type": api_type}],
                    "net",
                    "DC",
                )
                self.assertEqual(result["network_type"], expected)


class DatacenterResolutionTests(unittest.TestCase):
    def test_selects_datacenter_by_name_and_api_identifier(self):
        datacenters = [
            {"name": "Other_DC", "datacenter": "datacenter-2"},
            {"name": "dc-test", "datacenter": "datacenter-test-id"},
        ]
        self.assertEqual(
            resolver.select_datacenter_id(datacenters, "dc-test"),
            "datacenter-test-id",
        )

    def test_selects_datacenter_with_escaped_slash_in_name(self):
        datacenters = [
            {"name": "Primary%2fDR", "datacenter": "datacenter-9"},
        ]
        self.assertEqual(
            resolver.select_datacenter_id(datacenters, "Primary/DR"),
            "datacenter-9",
        )

    def test_missing_datacenter_fails_clearly(self):
        with self.assertRaisesRegex(resolver.ResolverError, "No visible vCenter Datacenter"):
            resolver.select_datacenter_id(
                [{"name": "Other_DC", "datacenter": "datacenter-2"}],
                "dc-test",
            )

    def test_ambiguous_datacenter_name_is_rejected(self):
        with self.assertRaisesRegex(resolver.ResolverError, "is ambiguous"):
            resolver.select_datacenter_id(
                [
                    {"name": "Duplicate", "datacenter": "datacenter-2"},
                    {"name": "Duplicate", "datacenter": "datacenter-test-id"},
                ],
                "Duplicate",
            )

    def test_extracts_wrapped_and_unwrapped_datacenter_responses(self):
        rows = [{"name": "DC", "datacenter": "datacenter-1"}]
        self.assertEqual(resolver.extract_datacenter_list(rows), rows)
        self.assertEqual(
            resolver.extract_datacenter_list({"value": rows}),
            rows,
        )


class ApiQueryTests(unittest.TestCase):
    def test_network_query_is_scoped_by_datacenter_only(self):
        url = resolver.build_network_list_url(
            "https://vcenter.example",
            "datacenter-test-id",
        )
        self.assertEqual(
            url,
            "https://vcenter.example/api/vcenter/network?datacenters=datacenter-test-id",
        )
        self.assertNotIn("names=", url)

    def test_datacenter_name_query_is_url_encoded(self):
        url = resolver.build_datacenter_list_url(
            "https://vcenter.example",
            "Primary / DC",
        )
        self.assertIn("names=Primary+%2F+DC", url)

    @patch.object(
        resolver,
        "request_json",
        side_effect=[
            {"value": []},
            {"value": [{"name": "dc-test", "datacenter": "datacenter-test-id"}]},
        ],
    )
    def test_datacenter_lookup_falls_back_to_unfiltered_list_for_escaped_names(
        self, request_json
    ):
        context = ssl.create_default_context()
        rows = resolver.list_datacenters(
            "https://vcenter.example",
            "session-token",
            "dc-test",
            context,
        )
        self.assertEqual(rows[0]["datacenter"], "datacenter-test-id")
        self.assertEqual(request_json.call_count, 2)
        self.assertIn("names=dc-test", request_json.call_args_list[0].args[0])
        self.assertEqual(
            request_json.call_args_list[1].args[0],
            "https://vcenter.example/api/vcenter/datacenter",
        )

    @patch.object(
        resolver,
        "request_json",
        return_value={
            "value": [
                {
                    "name": "network-a",
                    "network": "net-1",
                    "type": "STANDARD_PORTGROUP",
                }
            ]
        },
    )
    def test_network_listing_uses_only_resolved_datacenter_id(self, request_json):
        context = ssl.create_default_context()
        rows = resolver.list_networks(
            "https://vcenter.example",
            "session-token",
            "datacenter-test-id",
            context,
        )
        self.assertEqual(rows[0]["network"], "net-1")
        url = request_json.call_args.args[0]
        self.assertEqual(
            url,
            "https://vcenter.example/api/vcenter/network?datacenters=datacenter-test-id",
        )
        self.assertNotIn("names=", url)

    def test_resolve_requires_runtime_credentials(self):
        with self.assertRaisesRegex(resolver.ResolverError, "TF_VAR_vsphere_user"):
            resolver.resolve(
                {
                    "network_name": "net",
                    "datacenter_name": "DC",
                },
                environ={},
            )

    @patch.object(resolver, "close_session")
    @patch.object(
        resolver,
        "list_networks",
        return_value=[
            {
                "name": "VLAN-104 (192.0.2.104%2f24)",
                "network": "dvportgroup-104",
                "type": "DISTRIBUTED_PORTGROUP",
            }
        ],
    )
    @patch.object(
        resolver,
        "list_datacenters",
        return_value=[
            {"name": "dc-test", "datacenter": "datacenter-test-id"}
        ],
    )
    @patch.object(resolver, "create_session", return_value="session-token")
    def test_resolve_maps_datacenter_name_then_decodes_network_name(
        self,
        create_session,
        list_datacenters,
        list_networks,
        close_session,
    ):
        env = {
            "TF_VAR_vsphere_user": "test-user",
            "TF_VAR_vsphere_password": "test-password",
            "TF_VAR_vsphere_server": "vcenter.example",
        }
        result = resolver.resolve(
            {
            "network_name": "VLAN-104 (192.0.2.104/24)",
            "datacenter_name": "dc-test",
            },
            environ=env,
        )

        self.assertEqual(result["network_id"], "dvportgroup-104")
        self.assertEqual(result["network_name"], "VLAN-104 (192.0.2.104/24)")
        list_networks.assert_called_once()
        self.assertEqual(list_networks.call_args.args[2], "datacenter-test-id")
        close_session.assert_called_once_with(
            "https://vcenter.example",
            "session-token",
            ANY,
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
