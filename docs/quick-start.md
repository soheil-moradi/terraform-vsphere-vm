# Quick Start — create your first VM

This Bash/Linux guide uses Terraform directly. It assumes a new disposable deployment, an existing compatible Linux template and authorized vCenter access. For existing deployments, see [upgrade instructions](#existing-deployments) below. Do not run a real apply until you have reviewed and approved the saved plan.

## 1. Check prerequisites

```bash
terraform version
python3 --version
git --version
```

Use Terraform >= 1.16.7 and < 2.0.0. CI uses 1.17.0. Confirm vCenter access, template readiness, approved IPs and host/datastore/network compatibility with your infrastructure administrator. See the [administrator guide](administrator-guide.md).

## 2. Create a private workspace

Choose vCenter 8 below; change the profile to `vcenter-7` if needed. Both provider profiles are independently pinned. Start from a new workspace, not an existing deployment.

```bash
umask 077
mkdir -p ~/terraform-work
cd ~/terraform-work
git clone https://github.com/soheil-moradi/terraform-vsphere-vm.git
cd terraform-vsphere-vm
git rev-parse HEAD
profile=vcenter-8
# Run only if ../my-vcenter-deployment does not exist.
test ! -e ../my-vcenter-deployment && cp -a "examples/$profile" ../my-vcenter-deployment
```

If the destination already exists, stop and choose a new name. Use a reviewed release or commit that includes Phase 1; record its revision and keep it unchanged between plan and apply. Then:

```bash
cd ../my-vcenter-deployment
chmod 700 .
vim main.tf
```

In the **private copy only**, change the existing module source to:

```hcl
source = "../terraform-vsphere-vm/modules/vsphere-vm"
```

This path assumes the two directories are siblings. Do not edit the reusable module. Do not initialize a new state for VMs already managed elsewhere.

```bash
umask 077
cp -n .env.example .env
chmod 600 .env
cp -n environment.auto.tfvars.example environment.auto.tfvars
cp -n terraform.tfvars.example terraform.tfvars
```

## 3. Configure the connection

```bash
vim .env
```

```bash
TF_VAR_vsphere_server='vcenter.example.com'
TF_VAR_vsphere_user='terraform@example.com'
TF_VAR_vsphere_password='CHANGE_ME'
TF_VAR_allow_unverified_ssl=false
```

Replace placeholders with real values only in the private file. Use a hostname or IP, not an inventory URL. This is trusted shell syntax: single-quote values and escape embedded single quotes correctly (for example `'a'\''b'` represents `a'b`). Never source an untrusted file. Terraform does not load `.env` automatically.

Keep TLS verification enabled and trust the vCenter CA. Explicit `true` disables certificate verification for both clients and risks MITM exposure. Use only with explicit authorization. Existing tfvars/CLI TLS values override environment variables; see [security](security-and-state.md). For production use protected runtime secrets or the interactive prompt described there instead of plaintext.

## 4. Configure the environment (administrator)

```bash
vim environment.auto.tfvars
```

For a first VM, replace the example with one valid placement profile and one template mapping:

```hcl
api_timeout = 10

infrastructure = {
  default_placement_profile = "general"
  placement_profiles = {
    general = {
      datacenter = "EXAMPLE-DC"
      cluster    = "EXAMPLE-CLUSTER"
      host       = "esxi01.example.internal"
      datastore  = "EXAMPLE-DATASTORE"
      port_group = "EXAMPLE-NETWORK"
      folder     = null
    }
  }
  templates = {
    "ubuntu-2404" = "EXAMPLE-UBUNTU-2404-TEMPLATE"
  }
}
```

Replace every inventory placeholder with the real, approved name. Use the exact network display name; no MOID is necessary. See [placement profiles](placement-profiles.md).

## 5. Define one VM (consumer)

```bash
vim terraform.tfvars
```

Replace the example fleet with a single VM for the first trial:

```hcl
virtual_machines = {
  "web-01" = {
    os            = "ubuntu-2404"
    cpu           = 2
    memory_mb     = 4096
    ip_address    = "192.0.2.11"
    prefix_length = 24
    gateway       = "192.0.2.1"
    dns_servers   = ["192.0.2.53"]
  }
}
```

Replace the documentation-only addresses with approved unused IPs. This inherits the default placement profile and OS disk size. Keep the map key stable after deployment. See the [user guide](user-guide.md) for multiple VMs and disks.

## 6. Initialize, validate and review

From the private directory, for a new local-state lab only:

```bash
(
  set -e
  set +x
  umask 077
  set -a
  . ./.env
  set +a
  terraform init -input=false -lockfile=readonly
  terraform validate -no-color
  terraform plan -input=false -out=review.tfplan
  terraform show -no-color review.tfplan
)
```

Credentials are exported only in the subshell. Both clients use the effective Terraform TLS flag. A plan contacts vCenter but does not provision VMs. Review the complete plan, expected names, placement, network, disks and any delete/replacement actions. Stop if anything is unexpected. Protect the plan as sensitive.

For an existing or remote-backend deployment, initialize only with the intended approved backend and state; do not migrate it as part of this guide.

If provider registry access requires an approved proxy, follow [provider initialization through SOCKS5](troubleshooting.md#registry-access-through-an-approved-socks5-proxy) instead: initialize separately without vCenter credentials, then load runtime credentials and run validate/plan using the approved internal network route. Do not leave the download proxy enabled for vCenter traffic.

## 7. Apply only after explicit approval

This is the live provisioning step for an authorized operator, not part of automated tests. Keep the same directory, source revision and connection target. If any input or target changes, generate and review a new plan.

```bash
(
  set -e
  set +x
  umask 077
  set -a
  . ./.env
  set +a
  terraform apply review.tfplan
)
```

Runtime ephemeral credentials must be supplied again for a separate apply. A saved plan carries the approved non-ephemeral TLS value; changing the TLS setting requires a new plan. Verify actual placement, CPU/RAM, disks, IP and guest networking in vCenter and the guest. See [operations](operations-runbook.md).

## Existing deployments

- Keep the private directory, backend, state, VM map keys, provider pins and approved configuration intact; back up state securely before changes.
- Review the new module revision. Update the private root module block by adding `allow_unverified_ssl = var.allow_unverified_ssl`. Preserve all other arguments and the source path. The root variable and provider setting already exist.
- Copy only the new `.env.example` if you want the optional local workflow. Never overwrite an existing `.env` or tfvars file.
- Existing `allow_unverified_ssl` assignments in tfvars take precedence over the environment variable. Keep an intentional override or remove the old assignment manually to use `.env` as the source. Check the effective policy before connecting; a previously true provider-only setting now also disables resolver verification.
- Initialize against the existing backend and verify a fresh plan. The external query gains non-secret TLS metadata; no VM address changes are intended. Stop on unexpected resource replacement or deletion.
- No state migration is required by the configuration design; live-state compatibility must be confirmed by your reviewed plan.

If blocked, consult [troubleshooting](troubleshooting.md).
