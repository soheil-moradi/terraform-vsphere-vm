## Unreleased

### Breaking Changes

- Enable CPU and Memory Hot Add by default for both vCenter 7 and vCenter 8 profiles.
- Preserve independent per-VM opt-out controls.
- Update automated regression tests, examples, and documentation.
- Existing deployments may require VM reconfiguration or a reboot when adopting the new defaults.

### Phase 1 — Easier Terraform onboarding

- Add private local `.env` connection templates for both vCenter profiles; preserve sensitive/ephemeral runtime credentials.
- Forward the effective root TLS policy to the external resolver; verification remains enabled by default, explicit bypass affects both clients, and malformed resolver flags fail before connecting.
- Remove the duplicate TLS assignment from new environment examples. Existing private roots must pass `allow_unverified_ssl` into the module; remove legacy tfvars overrides only if `.env` should control TLS.
- Add regression tests, Quick Start, role-based documentation and the future platform roadmap. No changes to provider pins, VM resource identities, backend configuration or workload schema.

- Document approved SOCKS5 registry initialization and all three data disk provisioning combinations in the storage guide, configuration reference and both example roots.
- Record operator-confirmed Phase 1 live creation and no-change follow-up plan in [the acceptance record](docs/phase-1-acceptance.md).

## R10 - CPU and Memory Hot Add coverage

- Preserve the existing `cpu_hot_add_enabled` and `memory_hot_add_enabled`
  inputs, both disabled by default, and add mocked-provider regression coverage
  for default, independent, combined, and memory-limit scenarios.
- Update both vCenter 7 and vCenter 8 generic examples with explicit safe
  defaults for the two Hot Add settings.
- Document guest OS and virtual hardware compatibility, first-apply and reboot
  behavior, Linux memory-size restrictions, vNUMA boundaries, and the
  `memory_limit_mb` future-ceiling relationship.

## R8 - Name-only automatic network discovery

- Resolve exact network display names through the vCenter REST API, filtered by selected Datacenter.
- Pass the discovered Network MOID to the VM NIC internally; users do not enter MOIDs, network types, DVS UUIDs, or inventory paths.
- Support Standard, Distributed, and Opaque/NSX networks and names containing spaces, parentheses, slashes, and CIDR suffixes.
- Fail safely if more than one visible network has the same exact name in the selected Datacenter.
- Add a pinned `hashicorp/external` dependency and a Python 3 standard-library resolver.
- Keep credentials out of external data-source query/result values; use runtime `TF_VAR_vsphere_*` environment variables and short-lived vCenter API sessions.


- Set each VM's vSphere Memory Limit explicitly to `memory_mb` by default; added an optional validated `memory_limit_mb` override that cannot be lower than configured guest memory. Memory reservation remains independent and unchanged.
- Added mocked-provider tests for memory limits and all three provider-reported network object types.

- Split administrator-owned vCenter environment configuration from VM-consumer workload inputs.
- Added stable OS aliases (`ubuntu-2404`, `debian-13`) mapped to actual templates in the private environment profile.
- Replaced independent placement defaults/overrides with atomic `placement_profiles` that bind Datacenter, Cluster, ESXi host, host-local Datastore, Port Group, and optional folder.
- Added a required environment default placement profile and optional per-VM `placement_profile` selection.
- Added a plan-time precondition verifying that the selected ESXi host belongs to the selected cluster by comparing root resource-pool IDs.
- Documented that the current provider datastore data source does not expose host-mount membership; administrators must verify local datastore pairing in vCenter before apply.
- Kept targeted vSphere data-source lookups inside Terraform; a separate inventory collection tool is not required.
- Updated module tests for default and named placement-profile selection across multiple clusters, invalid profile aliases, host/cluster mismatch, OS template selection, and invalid OS/template mappings.

# Changelog

## 2.2.0 - Stable data-disk identity (unreleased)

- Change `data_disks` from a positional list to a map keyed by stable logical names.
- Require explicit unique SCSI unit numbers (1-6 and 8-15) for data disks.
- Prevent list-position-based unit-number shifts when a data disk is removed from configuration.
- Expand validation and mocked-provider tests for duplicate, reserved, and out-of-range SCSI units.
- Clarify the lifecycle implications of `keep_on_remove`.

## 2.0.0 - Refactoring baseline

- Split root examples into vCenter 7 and vCenter 8 provider profiles.
- Keep the reusable child module provider constraint broad; root examples pin exact provider versions.
- Resolve CPU topology from source template hardware version and provider/API capability, with an explicit per-VM manual override.
- Add optional `os_disk_size_gb`; null inherits the source template disk size and values below the template disk are rejected.
- Keep `data_disks` independent from the OS disk.
- Add explicit template preconditions for one OS disk at SCSI unit 0 and one network interface.
- Expand documentation for compatibility, storage, security, and state separation.
- Remove Terraform provider cache files from the distributable project.

## 2.1.0 - Mocked-provider unit tests

- Add mocked-provider Terraform tests for OS disk inheritance, expansion, and validation.
- Test CPU topology selection for legacy and automatic-capable profiles.
- Test data disk independence and reserved SCSI unit allocation.
- Add negative tests for invalid disk provisioning flags and unsupported template layouts.
- Run the module test suite in GitHub Actions.
