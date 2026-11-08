# Operations runbook

This runbook describes the manual workflow for using the public examples with a
private environment profile. It deliberately contains no company inventory,
credentials, state, or backend configuration.

## 1. Prepare a private working directory

Copy one example profile to a private directory outside this public repository.
Keep `environment.auto.tfvars` administrator-owned and `terraform.tfvars`
consumer-owned. Edit only the private copies.

```bash
cp -a examples/vcenter-8 ~/terraform-vsphere-vm-environments/lab-vcenter-8
cd ~/terraform-vsphere-vm-environments/lab-vcenter-8
cp environment.auto.tfvars.example environment.auto.tfvars
cp terraform.tfvars.example terraform.tfvars
```

Never commit the private directory, its state, a saved plan, or real inventory
values to this repository.

## 2. Preflight checklist

- Select the correct root profile for the target provider and vCenter generation.
- Confirm the source template is off, has one OS disk at SCSI unit 0, and has one NIC.
- Confirm the template has VMware Tools or `open-vm-tools` working.
- Confirm every placement profile's host, cluster, datastore, and network tuple in vCenter.
- Confirm the selected template hardware version is supported by every eligible ESXi host.
- Decide whether the state is local lab state or a secured remote backend.
- Export runtime credentials only for the command that needs them.

## 3. Initialize and validate

```bash
terraform fmt -recursive
terraform init -backend=false -input=false
terraform validate -no-color
terraform test -no-color
```

Use `terraform providers lock` when a lock file needs additional platforms. Keep
the generated lock file under version control in the public repository.

## 4. Plan and review

```bash
terraform plan -input=false -out=review.tfplan
terraform show -no-color review.tfplan
```

Review resource names, placement, template selection, network IDs, disk sizes,
Hot Add flags, and any destroy or replacement action. A plan is not approval;
the operator must explicitly approve the reviewed plan.

## 5. Apply and verify

```bash
terraform apply review.tfplan
terraform output -json
```

Verify in vCenter and inside the guest that the VM has the expected name,
placement, NIC, static address, hostname, DNS, OS disk, and data disks. Verify
VMware Tools reports the guest IP before relying on `vm_detected_ip_addresses`.

## 6. Change and destroy policy

Use a new reviewed plan for every change. Do not reduce an OS disk request below
the disk's current capacity. Guest partition/filesystem growth belongs to
Ansible. Run `terraform destroy` only when VM and disk removal is explicitly
intended and separately approved.

## 7. Disposable-lab acceptance

Before a production use, test create, update, and destroy behavior in a disposable
vCenter 7 and vCenter 8 lab. Include OS disk growth, named data disk removal,
guest customization, local datastore placement, and CPU/Memory Hot Add where the
guest OS and hardware support it.
