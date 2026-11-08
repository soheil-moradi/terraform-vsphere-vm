# Terraform vSphere VM Provisioning

[![Terraform quality checks](https://github.com/soheil-moradi/terraform-vsphere-vm/actions/workflows/terraform-ci.yml/badge.svg?branch=main)](https://github.com/soheil-moradi/terraform-vsphere-vm/actions/workflows/terraform-ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Terraform](https://img.shields.io/badge/Terraform-1.17%2B-623CE4?logo=terraform&logoColor=white)](https://developer.hashicorp.com/terraform)
[![vSphere](https://img.shields.io/badge/VMware%20vSphere-7%20%7C%208-607078?logo=vmware&logoColor=white)](docs/provider-compatibility.md)

A reusable Terraform module for cloning Linux virtual machines from vSphere templates. The current scope targets Ubuntu Server 24.04 and Debian 13, static IPv4 customization, per-VM compute/storage sizing, and placement across datacenters, clusters, datastores, folders, and port groups.

The repository is a **public, generic personal project**. It must never contain company-specific inventory values, credentials, state, plans, or internal network information.

## 🧰 Toolchain

- **Terraform CLI** provisions and manages VMs.
- **VMware vSphere Provider** communicates with vCenter.
- **Packer** is planned for a later phase to build versioned Linux templates from ISO images.
- **Ansible** remains responsible for guest-level configuration after provisioning, including filesystem expansion after an OS disk is enlarged.
- **GitHub Actions** checks formatting, validates generic examples, and runs mocked-provider module tests. Company-specific GitLab CI/CD is out of scope for this public repository.

## 🔌 Compatibility profiles

Two examples are provided because provider support differs by vSphere generation:

| Root example | Provider | Provider's documented target |
|---|---:|---|
| `examples/vcenter-7` | `vmware/vsphere` 2.14.2 | vSphere 7.x and 8.x |
| `examples/vcenter-8` | `vmware/vsphere` 2.17.1 | vSphere 8.x and 9.x |

The child module uses a broad compatible provider constraint; each root example pins its own exact provider version and has its own lock file. The vCenter 7 lock file must be generated locally and committed after `terraform init` / `terraform providers lock`.

**Do not confuse vCenter and ESXi compatibility.** A provider may support vCenter 8 while the selected VM hardware version still needs to be compatible with every ESXi host that can receive the VM. In a mixed ESXi 7/8 cluster, use a template hardware version supported by the oldest eligible host. This module reads the template hardware version for CPU-topology selection, but does not independently verify every host's exact build.

See [Provider compatibility](docs/provider-compatibility.md) for details.

## 🗂️ Repository layout

```text
.
├── modules/
│   └── vsphere-vm/             # Reusable VM module
├── examples/
│   ├── vcenter-7/              # Provider 2.14.2 profile
│   └── vcenter-8/              # Provider 2.17.1 profile
├── docs/                       # Compatibility, storage, and security notes
└── .github/workflows/           # Public CI quality checks
```

## ⚙️ Configuration model

The project separates one-time environment configuration from everyday VM requests:

- The infrastructure administrator maintains `environment.auto.tfvars` with a default placement-profile key and a catalog of atomic Datacenter/Cluster/ESXi-host/local-Datastore/Port-Group tuples. The administrator also maps actual template names to stable OS aliases `ubuntu-2404` and `debian-13`.
- The VM consumer maintains `terraform.tfvars` with VM requirements: OS alias, CPU, RAM, static IPv4 settings, OS disk size, named data disks, and optionally an approved logical placement-profile alias.
- Normal VM definitions do not need to expose or repeat vCenter inventory names.
- Terraform resolves the required objects automatically during `plan`; no separate inventory export is required.
- Network selection is name-only: the module discovers Standard, Distributed, and Opaque network IDs through the vCenter REST API, scoped to the selected Datacenter.
- The vSphere Memory Limit is explicitly set equal to configured VM RAM by default; optional higher limits support memory hot-add ceilings without changing memory reservation.
- A VM selects one complete placement tuple through `placement_profile`; independent cluster/host/datastore overrides are intentionally not exposed because they can create invalid local-storage combinations.

See [Configuration model](docs/configuration-model.md), [Placement profiles](docs/placement-profiles.md), [Network discovery](docs/network-discovery.md), and [Migration guide](docs/migration-configuration-v2.md) for examples and migration steps.

See [CPU and Memory Hot Add](docs/hot-add.md) for the independent Hot Add flags,
guest and hardware compatibility requirements, vNUMA behavior, reboot semantics,
and the relationship between Memory Hot Add and `memory_limit_mb`.

For the operational lifecycle, see [the runbook](docs/operations-runbook.md),
[troubleshooting](docs/troubleshooting.md), and [the release process](docs/release-process.md).

## 📋 Requirements

- Terraform CLI `>= 1.16.7, < 2.0.0` (the supplied local workflow used Terraform 1.17.0).
- A vCenter version compatible with the selected provider profile (vCenter 7.0+ for the automatic network resolver).
- Python 3 on the Terraform runner; the internal network resolver uses only the Python standard library.
- The pinned `hashicorp/external` provider, installed automatically by `terraform init`.
- A Linux source template with exactly one OS disk at SCSI unit 0 and exactly one NIC.
- VMware Tools / open-vm-tools installed and working in the template.
- Static IPv4 address, prefix, gateway, and at least one IPv4 DNS server per VM.
- The selected template's virtual hardware version must be compatible with all eligible ESXi hosts in the target cluster.

## 💾 Storage behavior

### OS disk

`os_disk_size_gb` is optional per VM:

- Omit it or set it to `null` to inherit the template OS disk size.
- Set a positive whole-number GiB value to increase the cloned OS VMDK.
- A value smaller than the source template disk fails a precondition.

The module rejects a requested size below the source template disk. It cannot compare a new input with a previously expanded disk using only the current configuration: if a disk was expanded from 50 GiB to 100 GiB, do not later set 80 GiB. vSphere does not support shrinking a VMDK, so such a plan may fail during apply. Keep the requested size at least as large as the disk's current capacity. Increasing VMDK capacity does not automatically grow the Linux partition/filesystem; use Ansible for that guest-level operation.

### Data disks

`data_disks` is independent of the OS disk. Each entry supports its own size, thin/thick provisioning, eager-zeroing, and `keep_on_remove` behavior. The current module supports up to 14 data disks on the first SCSI controller and reserves SCSI unit 7.

See [Storage behavior](docs/storage.md).

## 🧠 Memory allocation

The module sets `memory_limit` explicitly. If `memory_limit_mb` is omitted, the limit equals `memory_mb`; an override must be a whole number greater than or equal to configured memory. vSphere's `Unlimited` setting does not grant more guest RAM than configured; it simply omits a separate explicit cap. This numeric limit is a ceiling, not a physical-memory reservation. `memory_reservation` remains at the vSphere default unless a future explicit reservation policy is introduced.

## 🧮 CPU topology

`cores_per_socket` is an optional manual override. If omitted, the module reads the source template's `hardware_version`:

- Hardware version below 20: use one core per socket.
- Hardware version 20+ and a provider/API profile that supports automatic topology: pass `0` so ESXi assigns topology at power-on.
- A positive `cores_per_socket` value overrides the automatic/default choice and must divide the vCPU count.

The vCenter 7 profile disables automatic topology because it pins provider 2.14.2. The vCenter 8 profile enables it with provider 2.17.1. The module does not introspect provider binary versions; the root profile declares that capability explicitly.

## 🔥 CPU and Memory Hot Add

`cpu_hot_add_enabled` and `memory_hot_add_enabled` are optional per-VM settings
and default to `false`. They only enable the corresponding vSphere capability;
they do not change the configured `cpu` or `memory_mb` values. Memory Hot Add
requires a `memory_limit_mb` high enough for the intended future memory size.

These capabilities depend on the selected guest OS and virtual hardware. VMware
requires at least one apply before Hot Add can be used, and changing either flag
can require a VM reboot. Linux 64-bit guests with 3 GB or less initially require
power-off for an increase beyond 3 GB. vNUMA remains automatic because this
module does not expose `num_cores_per_numa_node`; see [CPU and Memory Hot Add](docs/hot-add.md)
for the complete compatibility guidance.

## 🧪 Use the public example without exposing company configuration

Create a private local deployment directory from the relevant profile. Keep `environment.auto.tfvars` (administrator-owned) separate from `terraform.tfvars` (VM consumer-owned). Copy the two `.example` files to those private names and edit them locally. If the private directory is a sibling of the public repository, adjust the module source path to `../terraform-vsphere-vm/modules/vsphere-vm`. Never commit the private directory. See [Configuration model](docs/configuration-model.md).

## 🔐 Credentials

The vCenter username, password, and server endpoint are declared as both `sensitive` and `ephemeral` input variables in each example profile. Terraform 1.10+ supports ephemeral variables in provider configuration; their values are available at runtime but omitted from saved plan and state files. `sensitive` additionally redacts them from normal CLI output.

Do not put credentials in `terraform.tfvars`, `.env` files, shell profiles, scripts, command-line `-var` arguments, or version control. For an interactive local run, prompt for credentials in a subshell so they are not written to shell history or left exported in the parent shell:

```bash
(
  set +x
  umask 077

  read -r -p "vCenter username: " TF_VAR_vsphere_user
  read -r -s -p "vCenter password: " TF_VAR_vsphere_password
  printf '\n'
  read -r -p "vCenter server: " TF_VAR_vsphere_server

  export TF_VAR_vsphere_user TF_VAR_vsphere_password TF_VAR_vsphere_server
  terraform plan -input=false
)
```

The values still exist in the Terraform process environment and memory while the command runs; ephemeral does not protect against root, a compromised host, same-user process inspection, shell tracing, or provider/debug logs. Do not enable `TF_LOG`/trace logging for normal runs. Re-enter credentials for a separate `apply` invocation, and review the plan before applying.

For CI/CD, use the CI platform's protected secret variables or an approved secret manager with a restricted runner. Masking alone is not a complete security boundary. Keep state and saved plan files private even when provider credentials are ephemeral, because other resource attributes may still be sensitive.

## ✅ Unit tests

The reusable module includes mocked-provider tests. They do not connect to vCenter or create real VMs:

```bash
cd modules/vsphere-vm
terraform init -backend=false -input=false
terraform test -no-color
```

## 🚦 Initialize, validate, plan, and apply

Run commands from one selected private deployment directory. The infrastructure administrator copies and configures `environment.auto.tfvars` once; VM consumers copy and edit `terraform.tfvars`:

```bash
cp environment.auto.tfvars.example environment.auto.tfvars
cp terraform.tfvars.example terraform.tfvars
# The administrator fills environment.auto.tfvars; the VM consumer edits terraform.tfvars.
terraform fmt -recursive
terraform init -backend=false -input=false
terraform validate
terraform plan -out=review.tfplan
```

After configuring the intended backend (local for a personal lab, secured remote backend for a team), initialize again without `-backend=false`. Review the complete plan before applying:

```bash
terraform show review.tfplan
terraform apply review.tfplan
```

Do not run `apply` against Production without reviewing and approving the plan. Do not use `terraform destroy` unless VM and disk removal is explicitly intended.

## 🔒 Lock files

Commit each example's `.terraform.lock.hcl`. It pins provider selections and checksums, not company configuration. The vCenter 8 lock file is included. Generate the vCenter 7 lock file in its directory:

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

## ⚠️ Current limitations

- One network interface per VM; multi-NIC support is not included yet.
- Exactly one source-template OS disk at SCSI unit 0; add data disks through `data_disks`.
- Up to 14 additional data disks on the first SCSI controller; additional SCSI controller management is not included.
- The module checks duplicate static IPs only within the input map; it cannot detect IPs already used outside Terraform.
- Network names are resolved exactly through the vCenter REST API. Spaces, parentheses, slashes, and CIDR suffixes require no manual escaping or MOID. Duplicate exact-name objects in one Datacenter fail safely as ambiguous. See [Network discovery](docs/network-discovery.md).
- Each placement profile pins a VM to one ESXi host and its configured local datastore. The module checks that the host belongs to the selected cluster. The current provider datastore data source does not expose host mount membership, so the administrator must verify that each local datastore is mounted on its paired host in vCenter; vCenter validates actual accessibility when the clone task is submitted. The default profile is deterministic, not capacity-aware load balancing.
- Guest partition/filesystem expansion after OS VMDK growth is delegated to Ansible.
- Packer image-building and GitLab CI/CD are future phases, not part of this release.

## 🛡️ Security and state

Never commit `terraform.tfvars`, credentials, state files, plan files, `.terraform/`, provider binaries, real inventory names, private IP ranges, or internal DNS zones. State and plan files may contain sensitive values even when outputs are marked sensitive. Use separate state per environment and a secured remote backend with locking for future team workflows.

See [Security and state](docs/security-and-state.md).

## 🗺️ Roadmap

1. Validate the refactored module in disposable lab environments for both provider profiles.
2. Test create, update, and destroy behavior, especially OS disk growth and data disk lifecycle.
3. Add multi-NIC and multi-SCSI-controller support only if required by real use cases.
4. Add Packer builds for Ubuntu 24.04 and Debian 13 from ISO.
5. Integrate Ansible inventory and post-provisioning workflows.
6. Add private GitLab CI/CD with protected secrets, remote state/locking, reviewed plans, and controlled applies.

## 🌐 Network resolver runtime

The module uses the pinned `hashicorp/external` provider and a Python 3 standard-library helper to resolve exact network names through the vCenter REST API. The helper requires the same `TF_VAR_vsphere_user`, `TF_VAR_vsphere_password`, and `TF_VAR_vsphere_server` runtime environment variables as the vSphere provider. Credentials are not included in the external query or returned to Terraform state. TLS verification remains enabled; trust the vCenter CA certificate on the runner.
