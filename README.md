# Terraform vSphere VM Provisioning

Provision Linux virtual machines on VMware vCenter using a reusable Terraform module. Define the machines you need; the administrator maps placement and OS aliases to the actual vCenter inventory.

## Start here

**New user? Follow the [Quick Start](docs/quick-start.md) to create your first VM.** No custom CLI or application is required.

| What you want to do | Guide |
| --- | --- |
| Connect to vCenter and create your first VM | [Quick Start](docs/quick-start.md) |
| Prepare an environment and templates | [Administrator guide](docs/administrator-guide.md) |
| Create or change VM requirements | [User guide](docs/user-guide.md) |
| Look up supported settings and defaults | [Configuration reference](docs/configuration-reference.md) |
| Understand how it works | [Architecture](docs/architecture.md) |
| Operate existing deployments safely | [Operations runbook](docs/operations-runbook.md) |
| Fix an error | [Troubleshooting](docs/troubleshooting.md) |
| Contribute or run tests | [Developer guide](docs/developer-guide.md) |
| Explore future development | [Roadmap](ROADMAP.md) |

## Compatibility and prerequisites

| Example root | Pinned vSphere provider | Documented target |
| --- | --- | --- |
| [vcenter-7](examples/vcenter-7) | 2.14.2 | vSphere 7.x and 8.x |
| [vcenter-8](examples/vcenter-8) | 2.17.1 | vSphere 8.x and 9.x |

- Terraform CLI >= 1.16.7, < 2.0.0; CI uses 1.17.0. Python 3 and Bash for the documented Linux workflow.
- A reachable vCenter with appropriate inventory and VM provisioning permissions; a trusted CA is recommended.
- An approved Linux template with exactly one OS disk at SCSI unit 0, one NIC, functioning VMware Tools/open-vm-tools and guest customization support.
- Approved static IPv4, gateway, prefix and DNS; a valid placement profile and compatible ESXi hardware.
- Access to the Terraform provider registry or an approved provider mirror.

See [provider compatibility](docs/provider-compatibility.md) before selecting a profile.

## How configuration works

Keep the real files in a private deployment directory, separate from this public source repository:

| File | Purpose |
| --- | --- |
| `.env` | Optional local vCenter host, username, password, TLS setting |
| `environment.auto.tfvars` | Administrator-owned placement and template catalog |
| `terraform.tfvars` | VM requirements |

Example VM request (replace the documentation-only IPs with approved values):

```hcl
virtual_machines = {
  "web-01" = {
    os          = "ubuntu-2404"
    cpu         = 2
    memory_mb   = 4096
    ip_address  = "192.0.2.11"
    gateway     = "192.0.2.1"
    dns_servers = ["192.0.2.53"]
  }
}
```

The default placement and /24 prefix are used unless overridden. The [Quick Start](docs/quick-start.md) shows the complete private workspace setup, module path, credential loading and reviewed-plan workflow.

## Capabilities and limitations

- Multiple Linux VMs per deployment, stable VM map keys, OS aliases for Ubuntu 24.04 and Debian 13.
- Atomic host-pinned placement profiles, exact-name network discovery, static IPv4 customization.
- CPU topology, CPU/Memory Hot Add, memory limit, OS disk growth and up to 14 named additional data disks.
- One NIC and one SCSI controller only; no DHCP, IPAM, automatic capacity scheduling or guest filesystem expansion. Validate host/datastore/network access and IP availability before applying.
- Terraform manages VMs; Ansible can handle guest configuration. Packer and platform integrations are future work.

Details: [placement](docs/placement-profiles.md), [network discovery](docs/network-discovery.md), [storage](docs/storage.md), [Hot Add](docs/hot-add.md).

## Security and quality

TLS verification is enabled by default. If an authorized operator explicitly opts out, both the vSphere provider and Python REST resolver use the same effective Terraform flag. Bypass exposes credentials and API traffic to interception; prefer a trusted CA.

Local `.env` is optional plaintext, not a secret manager. Keep it private with mode 0600. Never commit credentials, real inventory values, private inputs, plans or state. Runtime provider credentials remain sensitive and ephemeral. See [security and state](docs/security-and-state.md).

CI performs formatting, validation of both example roots, Python unit tests and mocked Terraform tests. These do not demonstrate live vCenter acceptance. See [developer guide](docs/developer-guide.md) and [release process](docs/release-process.md).

Existing deployments: follow the [upgrade instructions](docs/quick-start.md#existing-deployments) without replacing your state or private configuration.

## Roadmap and license

The [development roadmap](ROADMAP.md) describes possible CLI, workspace management, preflight, integrations, API, Web UI and RBAC. These are not current features.

[MIT License](LICENSE) · [Contributing](CONTRIBUTING.md) · [Security policy](SECURITY.md)
