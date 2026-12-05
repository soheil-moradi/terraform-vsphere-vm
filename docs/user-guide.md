# VM consumer guide

Use the [Quick Start](quick-start.md) for the first VM. Ask the infrastructure administrator for approved OS aliases, placement profiles, IPs, DNS and capacity. Edit only private terraform.tfvars for VM requirements.

```hcl
virtual_machines = {
  "web-01" = {
    os          = "ubuntu-2404"
    cpu         = 2
    memory_mb   = 4096
    ip_address  = "192.0.2.11"
    gateway     = "192.0.2.1"
    dns_servers = ["192.0.2.53"]
  }
  "db-01" = {
    os                = "debian-13"
    placement_profile = "database"
    cpu               = 4
    memory_mb         = 8192
    ip_address        = "192.0.2.21"
    gateway           = "192.0.2.1"
    dns_servers       = ["192.0.2.53"]
    os_disk_size_gb   = 100
    data_disks = {
      database = {
        unit_number = 1
        size_gb     = 200
      }
    }
  }
}
```

The administrator must have configured the database profile and Debian template. Addresses are documentation-only. Each map key is the stable Terraform resource identity; changing a key can propose replacement. Removing an entry can destroy a VM and its disks. Never renumber deployed disks casually or shrink a VMDK. Review a new plan for every change. Keep actual values private.

See [configuration reference](configuration-reference.md), [storage](storage.md), [Hot Add](hot-add.md) and [operations](operations-runbook.md) for detailed behavior. Ansible handles guest filesystem growth after VMDK growth.
