# Host-local datastore placement profiles

## Why profiles are atomic

In a vSphere environment with multiple clusters and local ESXi datastores, compute and storage placement are coupled. A VM must not be scheduled to Host A while its VM files and VMDKs are placed on Host B's inaccessible local datastore.

Each profile therefore groups:

- Datacenter
- Cluster
- ESXi host
- Local datastore paired with that host
- Network/port-group name (type auto-discovered by default)
- Optional network inventory path or ambiguity selectors
- Optional VM folder

The administrator owns the mapping. A VM consumer chooses a logical profile alias, or omits it to use the configured default.

## Example topology

```text
DC01
├── CLUSTER-A
│   ├── ESXi-01 ── LOCAL-DS-01  => profile: general
│   └── ESXi-02 ── LOCAL-DS-02  => profile: batch-node-a
└── CLUSTER-B
    ├── ESXi-03 ── LOCAL-DS-03  => profile: database-node-b
    └── ESXi-04 ── LOCAL-DS-04  => profile: batch-node-b
```

## Placement safeguards

1. Every profile requires a host; this implementation is intentionally host-pinned for local storage.
2. Terraform resolves the cluster and host independently.
3. A lifecycle precondition compares their root resource pool IDs. A host that is not a member of the configured cluster fails planning.
4. Terraform resolves the datastore in the profile's datacenter. Network lookup auto-discovers Standard, Distributed, and Opaque network objects by name; optional type, DVS UUID, or absolute-path selectors are available only for ambiguous/scoped cases.
5. The VM resource uses the selected cluster's root resource pool, the selected host ID, and the selected datastore ID together.
6. The profile is selected as one key, preventing VM consumers from independently overriding cluster/host/datastore/network.

## Important provider limitation

The vSphere provider's `vsphere_datastore` data source exposes the datastore ID and storage statistics, but not the set of ESXi hosts that currently mount the datastore. Terraform can therefore verify the datastore's existence in the datacenter but cannot independently prove the host-to-local-datastore relationship during plan using this provider data source alone. The infrastructure administrator must confirm this pairing in vCenter. vCenter validates access when the clone task is submitted.

The `vsphere_host` data source exposes `resource_pool_id`; for a host in a cluster, this is the cluster root resource pool. This enables the module to verify host membership in the configured cluster before provisioning.

## DRS and future shared storage

A local datastore requires compute pinning to its owning host. This implementation does not let DRS freely choose a host for a profile. If shared datastores are introduced later, a separate shared-storage profile mode can be added where host pinning is optional and DRS can select a compatible host. Do not set a host to null in the current schema.

The default profile is not a load-balancing algorithm. It is a deterministic default. Use separate approved aliases for hosts in the same or different clusters when distributing workloads.

## Network portability

Do not require consumers to know whether a port group is backed by a Standard vSwitch, a vSphere Distributed Switch, or an Opaque/NSX network. The default data-source lookup omits `filter.network_type`, allowing the provider to discover any supported network type. Use `network_type`, `distributed_virtual_switch_uuid`, or an absolute `network_path` only when a name collision or inventory-scope issue makes automatic name lookup ambiguous. Standard port groups can be host-specific; for such cases, the administrator may provide a per-profile absolute network inventory path.
