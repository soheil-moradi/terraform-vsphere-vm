# R9 Network Resolver patch

## What this patch changes

- Terraform now sends only `network_name` and the configured logical `datacenter_name` to the external resolver.
- The resolver discovers the Datacenter's API identifier from the Datacenter name. Consumers do not enter or maintain a Datacenter MOID.
- Network discovery is scoped to that resolved Datacenter. The network name is not sent as a server-side filter because vCenter may return VMware-escaped inventory names.
- Network names are compared locally and exactly after decoding VMware inventory escapes such as `%2f` to `/`, `%5c` to `\\`, and `%25` to `%`.
- Network type remains auto-detected for Standard Port Groups, Distributed Port Groups, and Opaque Networks.
- If more than one distinct network object has the same decoded name in the selected Datacenter, the resolver fails safely instead of guessing.

## User configuration

No change is required to `environment.auto.tfvars`. Continue using normal vCenter display names, for example:

```hcl
datacenter = "DC-Name"
port_group = "Example-PortGroup (192.0.2.0/24)"
```

Do not enter `%2f`, a Datacenter MOID, a Network MOID, or a network type.

## Files in this patch

- `modules/vsphere-vm/main.tf` — sends the Datacenter name to the resolver.
- `modules/vsphere-vm/scripts/resolve_network.py` — resolves the Datacenter ID and the network ID.
- `modules/vsphere-vm/scripts/tests/test_resolve_network_r9.py` — 18 new regression tests. It is intentionally a new filename because the Python test suite was not included in the uploaded R8 archive; this avoids overwriting the user's existing tests.
- `modules/vsphere-vm/tests/vm.tftest.hcl` — updates the external data-source query assertions.

## Apply

From the Terraform repository root:

```bash
unzip -o ~/Downloads/terraform-vsphere-vm-v2-network-resolver-r9.zip -d .
terraform fmt -recursive
python3 -m unittest discover -s modules/vsphere-vm/scripts/tests -v
cd modules/vsphere-vm
terraform test -no-color
```

Then validate the vCenter 7, vCenter 8, and private deployment roots as before.

This patch does not run `terraform apply` and does not change any vCenter object.
