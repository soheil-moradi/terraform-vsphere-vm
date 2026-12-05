# Configuration model

The project separates environment-owned placement policy from VM workload requirements.
No separate inventory export is required for normal provisioning.

## Files and ownership

| File | Owner | Purpose |
|---|---|---|
| `.env` (optional) | Authorized operator | Runtime connection and TLS settings; plaintext, private |
| `environment.auto.tfvars` | Infrastructure administrator | Datacenter/cluster/host/local-datastore/network tuples, default placement profile, OS template catalog |
| `terraform.tfvars` | VM consumer | VM name, OS alias, CPU, RAM, static IP, OS disk, data disks, optional logical placement-profile alias |
| `variables.tf` / `main.tf` | Project maintainers | Schema, targeted discovery, validation, and VM provisioning |

Keep the real `.env` and both `.tfvars` files outside the public repository. The repository contains only generic `.example` files.

## Environment administrator configuration

Each placement profile is an atomic tuple. For this deployment topology, one profile represents one ESXi host and the local datastore that belongs to that host. The profile also defines the cluster, datacenter, and port group to use.

```hcl
api_timeout = 10

infrastructure = {
  default_placement_profile = "general"

  placement_profiles = {
    general = {
      datacenter = "DC-A"
      cluster    = "CLUSTER-A"
      host       = "esxi-a01.example.internal"
      datastore  = "LOCAL-DS-A01"
      # Enter the exact display name; the module discovers its ID and type automatically.
      port_group = "VM-NETWORK-A"
      folder     = null
    }

    "batch-node-a" = {
      datacenter = "DC-A"
      cluster    = "CLUSTER-A"
      host       = "esxi-a02.example.internal"
      datastore  = "LOCAL-DS-A02"
      port_group = "VM-NETWORK-A"
      folder     = null
    }

    "database-node-b" = {
      datacenter = "DC-B"
      cluster    = "CLUSTER-B"
      host       = "esxi-b01.example.internal"
      datastore  = "LOCAL-DS-B01"
      port_group = "VM-NETWORK-B"
      folder     = "Workloads/Cluster-B"
    }
  }

  templates = {
    "ubuntu-2404" = "UBUNTU-2404-TEMPLATE"
    "debian-13"   = "DEBIAN-13-TEMPLATE"
  }
}
```

`default_placement_profile` is mandatory and must reference a key in `placement_profiles`. Each profile requires non-empty `datacenter`, `cluster`, `host`, `datastore`, and `port_group` values. `folder` is optional; null uses the datacenter VM root.

Create one profile per host/local-datastore pair. If two hosts are in the same cluster but have different local datastores, they still need separate profiles. If hosts belong to different clusters, each profile identifies its own cluster. Profile keys are logical aliases; they do not have to match real inventory names. Use meaningful approved aliases such as `general`, `batch-node-a`, or `database-node-b` if consumers should not see topology details.

## VM consumer configuration

Consumers choose an OS alias and VM requirements. `placement_profile` is optional: omit it to use the administrator's default profile, or choose an approved logical profile alias.

```hcl
virtual_machines = {
  api-01 = {
    os                = "ubuntu-2404"
    placement_profile = "general"

    cpu           = 4
    memory_mb       = 8192
    # Omit to set the explicit vSphere Memory Limit to 8192 MB.
    # memory_limit_mb = 8192
    ip_address      = "192.0.2.40"
    prefix_length = 24
    gateway       = "192.0.2.1"
    dns_servers   = ["192.0.2.53"]

    os_disk_size_gb = 80
    data_disks      = {}
  }

  worker-01 = {
    os                = "debian-13"
    placement_profile = "batch-node-a"

    cpu           = 8
    memory_mb     = 16384
    ip_address    = "192.0.2.41"
    prefix_length = 24
    gateway       = "192.0.2.1"
    dns_servers   = ["192.0.2.53"]

    os_disk_size_gb = null
    data_disks      = {}
  }
}
```

Consumers never set a raw cluster, host, datastore, datacenter, port-group, or folder name in their VM definition. This prevents accidentally combining a host from one cluster with a local datastore from another host.

## Discovery and validation behavior

During `terraform plan`, the module performs targeted data-source lookups only for placement profiles referenced by the VM fleet:

- Datacenter;
- Cluster and its root resource pool;
- ESXi host and its root resource pool;
- Datastore;
- Network/port group;
- OS template in the selected profile's datacenter.

The module checks that the selected ESXi host's `resource_pool_id` equals the selected cluster's `resource_pool_id`. The vSphere provider documents that a host belonging to a cluster returns that cluster's root resource pool through the host data source. A mismatch fails a resource precondition during planning.

The provider's datastore data source resolves the datastore ID and storage statistics but does not expose a host-mount/accessibility list. Therefore Terraform can verify that the datastore exists in the selected datacenter, but the provider cannot independently prove at plan time that the selected ESXi host has that local datastore mounted. The administrator must map each host to its correct local datastore. vCenter validates actual datastore accessibility when the clone task is submitted; an incorrect host/datastore pairing will fail during apply. Never approve a production apply until each profile's pair has been checked in vCenter.

The module pins `host_system_id` for each profile. This is required for host-local storage: leaving host selection to DRS could place the VM on another host that cannot access the selected local datastore. The profile's `resource_pool_id` still comes from the selected cluster.

## Profile selection and capacity policy

The default profile is a fixed placement choice, not a capacity-aware scheduler. If the default points to one ESXi host, VMs that omit `placement_profile` will target that host. The module does not currently inspect free CPU/RAM or choose the least-loaded host. The infrastructure administrator should publish approved logical profile aliases and allocate VMs deliberately. Capacity-based scheduling can be added later as a separate policy, but it must account for local-datastore locality.

## Private deployment directory

Keep actual environment and workload files outside the public source repository. For example:

```text
~/w/
├── terraform-vsphere-vm/                 # public generic source repository
└── private-vsphere-deployment/
    └── vcenter-8/
        ├── main.tf
        ├── providers.tf
        ├── variables.tf
        ├── .env
        ├── environment.auto.tfvars
        ├── terraform.tfvars
        └── .terraform.lock.hcl
```

Adjust the module source path in the private root to point to the public repository's `modules/vsphere-vm` directory. For the nested layout above use `../../terraform-vsphere-vm/modules/vsphere-vm`; for the sibling layout in [Quick Start](quick-start.md) use `../terraform-vsphere-vm/modules/vsphere-vm`. Load the optional private .env in a subshell or export runtime credentials directly. Remove legacy TLS tfvars assignments only if .env should control that flag. Never copy real inventory values back into public example files.

## Memory allocation behavior

The module sets the vSphere VM `memory_limit` explicitly. When `memory_limit_mb` is omitted, it equals `memory_mb` (for example, 8192 MB configured RAM produces an 8192 MB Memory Limit in vSphere). An optional `memory_limit_mb` override is allowed only when it is a whole number greater than or equal to `memory_mb`; this supports workloads that plan to use memory hot-add up to a higher ceiling.

A Memory Limit is a ceiling on host physical memory allocation; it is not a reservation or a guarantee. vSphere's `Unlimited` setting does not let the guest use more RAM than its configured `memory_mb`; it means there is no separate explicit resource-allocation cap. Setting the numeric limit equal to configured RAM makes that ceiling explicit in the vSphere UI. The module does not set `memory_reservation`, so vSphere's default reservation behavior remains unchanged. If a workload needs guaranteed physical RAM, configure a separate reservation policy deliberately rather than treating a limit as a reservation.

## Network discovery behavior

The user-facing input is only `port_group`, containing the exact network display name. The module resolves that name through the vCenter Automation REST API using the selected Datacenter ID as the network-list filter, then decoding VMware inventory escaping and matching the exact name locally. The API returns the network Managed Object ID and type; Terraform passes the ID to the VM NIC.

This avoids the upstream govmomi Finder behavior that interprets a slash in a lookup string as an inventory-path separator. Names containing spaces, parentheses, slashes, and CIDR suffixes are compared locally after decoding inventory-name escapes, without manual MOIDs or paths.

The resolver automatically supports Standard Port Groups, Distributed Port Groups, and Opaque/NSX networks. Users do not specify a network type. If multiple visible objects have the same exact name inside the selected Datacenter, the resolver fails safely and lists the candidates rather than choosing an arbitrary object. See [Automatic network discovery](network-discovery.md) for API, runtime, and security details.
