# Automatic network discovery

## User-facing configuration

A placement profile requires only the exact network display name:

```hcl
placement_profiles = {
  app_host_01 = {
    datacenter = "DC-A"
    cluster    = "CLUSTER-A"
    host       = "esxi-a01.example.internal"
    datastore  = "LOCAL-DS-A01"
    port_group = "Production Network (192.0.2.0/24)"
  }
}
```

Users do not enter a network type, MOID, DVS UUID, or inventory path.

## How discovery works

The module resolves the network through the vCenter Automation REST API:

1. Terraform resolves the selected Datacenter using the vSphere provider.
2. The module's internal Python helper creates a short-lived vCenter API session using the same runtime credentials already supplied to Terraform.
3. It resolves the Datacenter API ID by logical name, then calls `GET /api/vcenter/network` with only the `datacenters` filter. Network names are decoded and matched exactly in Python.
4. The API returns the Network identifier, display name, and type for visible objects.
5. The helper passes only the selected network identifier, name, and discovered type back to Terraform.
6. The VM NIC uses the returned Network identifier.
7. The helper deletes its API session in a `finally` block.

Network names are not sent as a server-side names filter. VMware inventory escapes such as %2f are decoded once and names are compared exactly after Unicode normalization; slashes are not interpreted as inventory path separators.

The REST API returns Standard Port Groups (`STANDARD_PORTGROUP`), Distributed Port Groups (`DISTRIBUTED_PORTGROUP`), and Opaque/NSX networks (`OPAQUE_NETWORK`). The module maps these values internally to the provider-style type names. No network-type setting is required from the user.

## Ambiguous names

The resolver scopes each lookup to the selected Datacenter and requires exactly one exact-name match. If more than one visible object has the same exact display name in that Datacenter, it fails safely and lists the candidate types and IDs. It never silently selects the first result. In that exceptional case, make the network names unique in vCenter; the normal user configuration remains name-only.

## Runtime requirements and security

- vCenter 7.0 or later (the filtered `/api/vcenter/network` endpoint is available from vSphere API 7.0.0.0).
- Python 3 available on the Terraform runner; the helper uses only the Python standard library.
- The official `hashicorp/external` Terraform provider is pinned by the module.
- The same runtime environment variables used by the vSphere provider must be present: `TF_VAR_vsphere_user`, `TF_VAR_vsphere_password`, and `TF_VAR_vsphere_server`.
- Credentials are not sent in the external data-source query and are not returned in its result. Only non-secret query/result metadata (including the TLS flag) is passed through the external data source.
- TLS certificate validation is enabled by default. The root forwards the effective Terraform allow_unverified_ssl value as a non-secret string in the query. Only explicit true disables peer verification; invalid flags fail closed and omitted flags default to false. Prefer trusting the vCenter CA in the OS trust store or set SSL_CERT_FILE for Python. Bypass risks MITM exposure. See [security and state](security-and-state.md).
- The resolver creates and deletes a short-lived API session for each selected placement profile.

## Troubleshooting

- HTTP 401: verify the runtime username/password and account status.
- HTTP 403: the account can authenticate but cannot view the selected network/Datacenter. Check read/view permissions on the network and its inventory parents.
- No match: verify the exact display name, selected Datacenter, and visibility permissions.
- Ambiguous: multiple objects share the same exact name in the selected Datacenter. Rename them to unique display names; do not guess a type.
- TLS error: install/trust the vCenter CA certificate or set `SSL_CERT_FILE` to the trusted CA bundle.
