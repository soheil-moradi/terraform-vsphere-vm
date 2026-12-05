"""TLS policy regression tests: no real network calls or credentials."""
import json
from pathlib import Path
import ssl
import sys
import unittest
from unittest.mock import MagicMock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import resolve_network as resolver


class ResolverTLSTests(unittest.TestCase):
    def test_default_and_explicit_false_verify_certificates(self):
        for query in ({}, {"allow_unverified_ssl": "false"}):
            with self.subTest(query=query):
                context = resolver.build_ssl_context(query)
                self.assertEqual(context.verify_mode, ssl.CERT_REQUIRED)
                self.assertTrue(context.check_hostname)

    def test_explicit_true_disables_verification(self):
        context = resolver.build_ssl_context({"allow_unverified_ssl": "true"})
        self.assertEqual(context.verify_mode, ssl.CERT_NONE)
        self.assertFalse(context.check_hostname)

    def test_malformed_policy_fails_before_network_access(self):
        env = {
            "TF_VAR_vsphere_user": "dummy",
            "TF_VAR_vsphere_password": "dummy",
            "TF_VAR_vsphere_server": "vcenter.example.test",
        }
        for value in (True, False, None, "", "TRUE", "yes", "0", 1, [], {}):
            with self.subTest(value=value):
                with patch.object(resolver, "urlopen") as request:
                    with self.assertRaisesRegex(resolver.ResolverError, "allow_unverified_ssl"):
                        resolver.resolve({
                            "network_name": "VM Network",
                            "datacenter_name": "DC",
                            "allow_unverified_ssl": value,
                        }, environ=env)
                    request.assert_not_called()

    def test_effective_policy_used_for_all_requests_and_cleanup(self):
        for flag in (None, "false", "true"):
            with self.subTest(flag=flag):
                env = {
                    "TF_VAR_vsphere_user": "dummy",
                    "TF_VAR_vsphere_password": "dummy",
                    "TF_VAR_vsphere_server": "vcenter.example.test",
                    # Deliberately contradict the effective Terraform setting.
                    "TF_VAR_allow_unverified_ssl": "false" if flag == "true" else "true",
                }
                query = {"network_name": "VM Network", "datacenter_name": "DC"}
                if flag is not None:
                    query["allow_unverified_ssl"] = flag
                replies = [
                    "session",
                    [{"name": "DC", "datacenter": "datacenter-1"}],
                    [{"name": "VM Network", "network": "network-1", "type": "STANDARD_PORTGROUP"}],
                    None,
                ]
                seen = []

                def fake_urlopen(request, **kwargs):
                    seen.append((request.method, kwargs["context"]))
                    response = MagicMock()
                    response.__enter__.return_value.read.return_value = json.dumps(
                        replies.pop(0)
                    ).encode()
                    return response

                with patch.object(resolver, "urlopen", side_effect=fake_urlopen):
                    result = resolver.resolve(query, environ=env)
                self.assertEqual(result["network_id"], "network-1")
                self.assertEqual(set(result), {"network_id", "network_name", "network_type"})
                self.assertEqual([method for method, _ in seen], ["POST", "GET", "GET", "DELETE"])
                context = seen[0][1]
                self.assertTrue(all(ctx is context for _, ctx in seen))
                self.assertEqual(context.verify_mode, ssl.CERT_NONE if flag == "true" else ssl.CERT_REQUIRED)
                self.assertEqual(context.check_hostname, flag != "true")
