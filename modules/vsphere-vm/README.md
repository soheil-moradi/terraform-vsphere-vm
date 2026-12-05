# vSphere VM module

This child module clones Linux templates into vCenter and applies static IPv4
guest customization. It is consumed by the generic roots in
[`examples/vcenter-7`](../../examples/vcenter-7) and
[`examples/vcenter-8`](../../examples/vcenter-8).

## Contract

The source template must have exactly one OS disk at SCSI unit 0, exactly one
NIC, a supported SCSI controller, and functioning VMware Tools or
`open-vm-tools`. The module adds optional data disks itself and supports one
atomic placement profile per VM.

## Inputs

- `infrastructure`: administrator-owned placement profiles and OS template aliases.
- `virtual_machines`: consumer-owned VM requirements, including CPU, memory,
  static IPv4 settings, optional OS disk growth, named data disks, and Hot Add flags.
- `clone_timeout`, `customization_timeout`, and `wait_for_guest_net_timeout`:
  operation waiters.
- `allow_unverified_ssl`: optional, default false; pass the same effective TLS policy as the root provider. Credentials remain runtime environment variables.
- `provider_supports_automatic_cpu_topology`: capability declared by the root
  profile rather than inferred from the provider binary.

See the [root README](../../README.md) and
[configuration model](../../docs/configuration-model.md) for complete examples.

## Outputs

The module returns VM names, configured and detected IP addresses, IDs, UUIDs,
template hardware versions, and effective CPU topology. IP addresses and
identifiers are marked sensitive where appropriate.

## Verification

The module includes mocked-provider tests. Run them from this directory:

```bash
terraform init -backend=false -input=false
terraform test -no-color
```

The tests do not connect to vCenter or create real VMs. Use the disposable-lab
workflow in [`docs/operations-runbook.md`](../../docs/operations-runbook.md) for
provider and guest integration testing.
