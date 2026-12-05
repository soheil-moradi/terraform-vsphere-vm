# Troubleshooting

## Provider initialization

If `terraform init` cannot reach the registry, check DNS, proxy, firewall, and
the provider cache on the runner. Do not fabricate lock-file checksums. Retry
with the same pinned versions after restoring registry access.

## Network resolver failures

- **Missing runtime credentials:** export `TF_VAR_vsphere_user`,
  `TF_VAR_vsphere_password`, and `TF_VAR_vsphere_server` for the Terraform process.
- **TLS error:** trust the vCenter CA for both clients; Python also supports SSL_CERT_FILE. Verification defaults to enabled. If an authorized lab uses explicit bypass, check legacy tfvars overrides and confirm the private root forwards allow_unverified_ssl to the child. Do not disable verification merely to silence an unexplained certificate error.
- **.env not loaded:** Terraform does not auto-source .env; use the subshell in [Quick Start](quick-start.md). Do not print passwords or enable tracing.
- **Unreadable module directory:** check the private root's relative module source path against the actual checkout location.
- **No network match:** check the exact display name and Datacenter scope.
- **Ambiguous match:** rename the duplicate network objects so one exact name
  resolves safely.
- **HTTP 403:** grant the account read permission on the Datacenter and network
  inventory parents.

## Template and placement failures

- A template with more than one OS disk or NIC fails the module preconditions.
- A requested OS disk smaller than the source disk is rejected; vSphere cannot
  shrink an existing VMDK.
- A host/cluster mismatch means the selected host is not in the configured cluster.
- The provider cannot prove local datastore mount membership at plan time; verify
  every host/datastore pairing manually in vCenter.

## Guest customization failures

Confirm VMware Tools is installed and running, the source template supports Linux
guest customization, and the guest has one NIC. Check the customization timeout
and inspect the guest's installer and cloud-init logs. Do not let a retained
cloud-init network configuration overwrite the vSphere customization policy.

## Hot Add failures

Check [CPU and Memory Hot Add](hot-add.md). The guest OS and virtual hardware must
support the feature, at least one apply is required before use, and changing the
Hot Add flags can require a reboot. Memory Hot Add also needs a sufficient
`memory_limit_mb` ceiling.
