# VM storage behavior

## OS disk

Every source template must contain exactly one OS disk at SCSI unit 0. The module preserves the source disk's provisioning flags and creates the destination disk with one of two sizes:

- `os_disk_size_gb = null` (default): inherit the source template disk size.
- `os_disk_size_gb = N`: request a destination OS disk of `N` GiB.

The requested size must be a positive whole number and must not be smaller than the source template OS disk. The provider's clone workflow requires the destination disk size to be at least the source disk size.

The module precondition validates the requested size against the source template. For an already-managed VM, the vSphere provider also compares the requested disk size with the current disk in state and rejects a shrink (the provider reports `virtual disks cannot be shrunk`). The mocked-provider unit tests do not execute this provider-side behavior; verify it during the disposable-lab integration phase with a real provider and a test VM. Never lower the configured OS disk size below the disk's current capacity.

This setting controls the virtual disk (VMDK) capacity only. It does not expand the partition or filesystem inside Ubuntu/Debian. Use Ansible (for example, `growpart` followed by the appropriate filesystem growth tool) for guest-level expansion after provisioning.

## Data disks

`data_disks` is an optional map on each VM. The map key is a stable logical name (for example `app_data` or `logs`). Each disk requires an explicit `unit_number` and `size_gb`, and supports:

- `unit_number`: unique SCSI unit number on the first SCSI controller. Valid values are 1-6 and 8-15; unit 7 is reserved and unit 0 is the OS disk.
- `size_gb`: positive whole-number capacity in GiB.
- `thin_provisioned`: defaults to `true`.
- `eagerly_scrub`: defaults to `false`; do not combine with thin provisioning.
- `keep_on_remove`: defaults to `false`; when true, the provider retains the backing VMDK when the disk device is removed or the VM is destroyed. Retained VMDKs must be tracked and cleaned up separately.

The module supports up to 14 additional data disks on the first SCSI controller. Explicit unit numbers and stable map keys prevent list-position changes from automatically renumbering other data disks when one entry is removed. Do not change a disk's `unit_number` casually after deployment; treat it as part of that disk's identity. Additional SCSI controller management is not part of this release.

Example:

```hcl
data_disks = {
  app_data = {
    unit_number = 1
    size_gb     = 200
  }
  logs = {
    unit_number = 2
    size_gb     = 50
    thin_provisioned = false
  }
}
```

### Migration from the previous list format

The previous module interface accepted a positional list and assigned SCSI unit numbers from list positions. The current interface intentionally uses a named map with explicit unit numbers. Convert each old list item to a stable key and assign its current SCSI unit number before upgrading the module. For example, the first old data disk becomes `app_data` at unit 1 and the second becomes `logs` at unit 2. Do not change the unit number of an already-deployed disk as part of this syntax migration. No automatic state migration is required for newly-created deployments; existing deployments must be reviewed with a saved plan before any apply.

## Template contract

For predictable clone behavior, use a Linux template with:

- exactly one OS VMDK at SCSI unit 0;
- exactly one network interface;
- a supported SCSI controller type;
- VMware Tools / open-vm-tools installed and functioning;
- guest customization support enabled.
