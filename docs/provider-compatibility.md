# Provider and vSphere compatibility

The repository provides two root examples so that each environment can select a provider version with an explicit support target.

| Example | Provider | Published support target | Automatic CPU topology |
|---|---:|---|---|
| `examples/vcenter-7` | `2.14.2` | vSphere 7.x and 8.x | Disabled in this profile |
| `examples/vcenter-8` | `2.17.1` | vSphere 8.x and 9.x | Enabled when the source template is hardware version 20+ |

The reusable child module does not pin an exact provider release. The root example is responsible for selecting the provider version and committing its own `.terraform.lock.hcl`.

## Important distinctions

- vCenter compatibility is about the provider's API compatibility with the vCenter Server.
- ESXi compatibility is about whether the selected VM virtual hardware version can run on every ESXi host that may receive the VM.
- A vCenter 8 cluster can contain ESXi 7 and ESXi 8 hosts. The template's virtual hardware version must remain compatible with all eligible hosts if DRS/vMotion may place the VM on any of them.
- The current module reads `hardware_version` from the source template and selects CPU topology accordingly. It does not automatically inspect every ESXi host's exact build and prove that a template can run on all of them. Choose a template compatible with the target cluster's eligible hosts.

## CPU topology policy

`cores_per_socket` is an optional per-VM override:

- Omitted (`null`): the module selects a safe default based on template hardware version and the provider capability declared by the root example.
- Template hardware version below 20: use one core per socket.
- Template hardware version 20 or newer, with automatic CPU topology enabled in the root profile: pass `0` to the provider, meaning ESXi assigns topology at power-on.
- Positive explicit value: use the requested manual cores-per-socket value, provided it divides the vCPU count.

Terraform configuration cannot reliably introspect the selected provider binary version from inside a module. For that reason the root profile declares `provider_supports_automatic_cpu_topology`. Do not enable it for a provider release that does not support the automatic value. The included vCenter 7 profile deliberately disables it.

## Lock files

Each root example has an independent provider lock file. Both root lock files are included and pin the corresponding provider. For maintainers only, if additional platform checksums are needed, regenerate the relevant lock file deliberately; example for vCenter 7:

```bash
cd examples/vcenter-7
terraform init -backend=false -input=false
terraform providers lock \
  -platform=linux_amd64 \
  -platform=windows_amd64 \
  -platform=darwin_amd64 \
  -platform=darwin_arm64
terraform init -backend=false -input=false -lockfile=readonly
```

Review and commit the generated `examples/vcenter-7/.terraform.lock.hcl`. Never fabricate provider checksums or copy a lock file from a different provider version.
