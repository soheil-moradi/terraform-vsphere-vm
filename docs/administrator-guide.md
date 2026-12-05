# Administrator guide

Start with the [Quick Start](quick-start.md) for workspace setup. The administrator prepares the private environment catalog once and publishes approved logical placement and OS aliases to consumers.

## Preflight

- Select the correct [provider profile](provider-compatibility.md); ensure the template's virtual hardware is compatible with eligible ESXi hosts.
- Prepare a dedicated authorized vCenter account with inventory visibility, template clone, resource allocation, datastore, network, folder and VM customization permissions appropriate to the actual environment. Validate least privilege in a lab; no universal role is installed by this project.
- Trust the vCenter CA on the runner for both provider and Python requests. See [security and state](security-and-state.md) for optional local .env, runtime credentials and explicit bypass risks.
- Verify each host belongs to its cluster and can access the specified datastore and network. Check capacity and approved IPs manually; no automated IPAM or capacity scheduler exists.
- Prepare powered-off Linux templates with exactly one OS disk at SCSI unit 0, one NIC, compatible guest hardware and functioning VMware Tools/open-vm-tools.
- Choose a distinct private deployment root and state for each intended deployment. For team operations use an approved secured backend with locking and backup; no backend is installed by this repository.

## Configuration

Use [configuration model](configuration-model.md) for the full environment example, [placement profiles](placement-profiles.md) for host-local storage and [configuration reference](configuration-reference.md) for supported fields. Keep environment.auto.tfvars private. The consumer edits VM requirements only; this file ownership convention is not an independent access-control boundary.

Review every plan, verify guest results and follow the [operations runbook](operations-runbook.md). Do not change certificates, OS trust settings or permissions without separate authorization.
