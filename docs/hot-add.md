# CPU and Memory Hot Add

The module exposes two independent VM settings:

```hcl
cpu_hot_add_enabled    = true
memory_hot_add_enabled = true
```

Both settings default to `true` and can be independently disabled per VM by
explicitly setting them to `false`. Existing deployments upgrading to these
defaults may require VM reconfiguration or a reboot. CPU Hot Add allows vCPUs to be added while a VM is powered on when the
selected virtual hardware and guest support it. Memory Hot Add allows memory to
be added while the VM is powered on under the same conditions. Enabling either
setting does not change `cpu` or `memory_mb`; those values remain the current
Terraform target size.

## Compatibility requirements

- The vSphere provider supports both settings in the vCenter 7 profile
  (`vmware/vsphere` 2.14.2) and the vCenter 8 profile (2.17.1).
- Support still depends on the guest OS and virtual hardware. Check the VMware
  [Guest OS Compatibility Guide](https://partnerweb.vmware.com/comp_guide2/search.php)
  for the specific guest OS and template used by the environment.
- Run at least one `terraform apply` after enabling Hot Add before relying on a
  later online CPU or memory increase. The first configuration of the capability
  may require a normal VM reconfiguration or reboot.
- For Linux 64-bit guests with 3 GB or less configured memory, increasing memory
  beyond 3 GB requires the VM to be powered off. Later memory increases can be
  hot-added once the capability is active. See VMware KB [2008405](https://knowledge.broadcom.com/external/article/2008405).
- Changing either Hot Add flag can itself require a VM reboot. Increasing memory
  while Memory Hot Add is enabled can be performed online when the guest and
  vSphere compatibility rules allow it; reducing memory still requires a normal
  powered-off reconfiguration.

## Memory limits

`memory_limit_mb` is the vSphere resource-allocation ceiling, not the guest's
current RAM and not a reservation. When Memory Hot Add is enabled, set it to at
least the intended future `memory_mb` value. For example:

```hcl
memory_mb              = 4096
memory_limit_mb        = 8192
memory_hot_add_enabled = true
```

The module rejects a `memory_limit_mb` lower than `memory_mb`. It does not
automatically increase the guest's RAM to the limit; a later Terraform change to
`memory_mb` is still required.

## vNUMA and CPU topology

`cores_per_socket` controls virtual socket topology. It is separate from vNUMA.
The module does not expose `num_cores_per_numa_node`; vSphere/ESXi retains
automatic vNUMA placement. Do not use Hot Add as a way to force a fixed vNUMA
layout. For NUMA-sensitive workloads, validate the guest's observed topology,
host NUMA layout, licensing limits, and application behavior in a disposable
environment before enabling online growth.

Keep the source template's virtual hardware version compatible with every ESXi
host selected by the placement profiles. A newer hardware version alone does not
guarantee that the guest OS supports Hot Add.

The provider's complete resource documentation is available for
[v2.14.2](https://github.com/vmware/terraform-provider-vsphere/blob/v2.14.2/docs/resources/virtual_machine.md)
and [v2.17.1](https://github.com/vmware/terraform-provider-vsphere/blob/v2.17.1/docs/resources/virtual_machine.md).
