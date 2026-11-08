# Migrating to placement profiles

This change replaces independent default/override placement fields with an atomic `placement_profiles` map. It is designed for environments with multiple clusters and ESXi hosts using host-local datastores.

This configuration refactor does not automatically import, delete, or recreate existing VMs. It changes how new VM placement is described. Always review the plan before applying, especially when using an existing state.

## 1. Replace the old environment object

The previous shape:

```hcl
infrastructure = {
  datacenter = "DC01"
  cluster    = "CLUSTER01"
  datastore  = "DATASTORE01"
  port_group = "VM-NETWORK"
  templates  = {
    "ubuntu-2404" = "UBUNTU-TEMPLATE"
    "debian-13"   = "DEBIAN-TEMPLATE"
  }
  folder = null
  host   = null
}
```

Becomes:

```hcl
infrastructure = {
  default_placement_profile = "general"

  placement_profiles = {
    general = {
      datacenter = "DC01"
      cluster    = "CLUSTER-A"
      host       = "esxi01.example.internal"
      datastore  = "LOCAL-DS-ESXI01"
      port_group = "VM-NETWORK-A"
      folder     = null
    }

    database = {
      datacenter = "DC01"
      cluster    = "CLUSTER-B"
      host       = "esxi04.example.internal"
      datastore  = "LOCAL-DS-ESXI04"
      port_group = "VM-NETWORK-B"
      folder     = null
    }
  }

  templates = {
    "ubuntu-2404" = "UBUNTU-TEMPLATE"
    "debian-13"   = "DEBIAN-TEMPLATE"
  }
}
```

Create one profile for each eligible host/local-datastore pair. If several hosts belong to one cluster, each host still gets its own profile when its local datastore differs. For multiple clusters, set the matching cluster in each profile. `default_placement_profile` must match one of the profile keys.

## 2. Replace per-VM placement overrides

The previous optional `placement` object allowed independent overrides for cluster, host, datastore, network, and other fields. That could accidentally combine unrelated values.

Remove the old `placement` object and replace it with one atomic logical key:

```hcl
app01 = {
  os                = "ubuntu-2404"
  placement_profile = "database"
  # Keep all VM-specific CPU, memory, IP, and disk settings unchanged.
}
```

If a VM previously overrode any placement fields, create a complete profile containing its datacenter, cluster, host, datastore, port group, and optional folder. Then set the VM's `placement_profile` to that profile key. Do not carry over only the old datastore or host field.

If no per-VM placement is needed, omit `placement_profile`; the environment default is used.

## 3. Preserve VM and storage settings

Keep VM-specific fields unchanged: `name`, `hostname`, `domain`, `ip_address`, `prefix_length`, `gateway`, `dns_servers`, `dns_suffixes`, `cpu`, `cores_per_socket`, hot-add flags, `memory_mb`, `os_disk_size_gb`, and `data_disks`.

Keep the logical OS aliases `ubuntu-2404` and `debian-13`. Actual vCenter template names remain in the administrator-owned `infrastructure.templates` map.

Do not renumber existing data-disk SCSI units during this migration. Keep the existing named `data_disks` map and its explicit unit numbers.

## 4. Validate without provisioning

From the private deployment root:

```bash
terraform fmt -recursive
terraform init -backend=false -input=false -lockfile=readonly
terraform validate
terraform plan -out=review.tfplan
terraform show review.tfplan
```

Review the full plan. Do not apply if it proposes unexpected VM replacement, destruction, or disk changes. The module verifies that each selected ESXi host belongs to its configured cluster. The current vSphere provider data source does not expose datastore-to-host mount membership, so the administrator must verify each local datastore is mounted on its paired host in vCenter before approving apply.
