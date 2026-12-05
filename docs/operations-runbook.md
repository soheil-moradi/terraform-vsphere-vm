# Operations runbook

Use the [Quick Start](quick-start.md) for a new private deployment and its [upgrade section](quick-start.md#existing-deployments) for existing state. Never overwrite an existing private root or initialize new state for already-managed machines.

## Preflight

- Select the intended provider profile, reviewed module revision and backend/state.
- Verify powered-off template contract, guest customization, VMware Tools and ESXi hardware compatibility.
- Verify placement, host/datastore/network accessibility, capacity and approved unique IPs.
- Use protected runtime credentials or load a trusted private mode-0600 .env in a subshell. TLS verification defaults to enabled.
- Back up existing state securely. Review lock-file changes; do not migrate backend or state without separate approval.

## Plan and review

For a new local lab, follow Quick Start initialization. For existing deployments use the approved backend and state. In the private working directory:

```bash
(
  set -e
  set +x
  umask 077
  set -a
  . ./.env
  set +a
  terraform validate -no-color
  terraform plan -input=false -out=review.tfplan
  terraform show -no-color review.tfplan
)
```

Review names, placement, templates, network IDs, disk sizes, Hot Add flags, destroy and replacement actions. Stop on unexpected effects. A plan is not approval. Protect state and plan files; do not publish logs/output containing internal data.

## Apply and verify (authorized operator only)

Use the same reviewed plan, private directory, module revision and connection target. Reload runtime credentials for the separate process. Re-plan if any configuration or target changes.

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

Verify actual VM placement, CPU/RAM, NIC, guest IP, hostname, DNS and disks. VMware Tools reporting alone does not establish complete guest acceptance.

## Change, destroy and recovery

Review a fresh plan for every change. Keep VM map keys and disk unit numbers stable. Do not shrink disks; use Ansible for guest filesystem growth. Removing entries can destroy VMs/disks. Destroy requires separate approval. On failure inspect vCenter tasks and state before retrying; never blindly restore or edit state. For code rollback restore the previous reviewed module/root version and re-plan, not automatically apply.

## Lab acceptance

See the [Phase 1 acceptance record](phase-1-acceptance.md) for the operator-reported live test and its limits.

With separate authorization, verify create, update and destroy in disposable vCenter 7 and 8 environments, including OS disk growth, data disks, guest customization and compatible Hot Add. Verify trusted TLS and optionally approved bypass. The [developer guide](developer-guide.md) covers offline mocked checks.
