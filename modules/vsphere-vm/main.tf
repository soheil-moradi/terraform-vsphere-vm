###############################################################################
# Resolve each VM to one complete placement profile.
# The profile is atomic: datacenter, cluster, host, local datastore, and network
# cannot be independently mixed by a VM consumer.
###############################################################################

locals {
  vm_placement_profile_names = {
    for key, vm in var.virtual_machines : key => coalesce(
      vm.placement_profile,
      var.infrastructure.default_placement_profile
    )
  }

  # Query only profiles actually used by this VM fleet. Unused admin profiles do
  # not create unnecessary vCenter API lookups or permission requirements.
  used_placement_profile_names = toset(values(local.vm_placement_profile_names))

  used_placement_profiles = {
    for profile_name in local.used_placement_profile_names :
    profile_name => var.infrastructure.placement_profiles[profile_name]
  }

  used_datacenter_names = toset([
    for profile in values(local.used_placement_profiles) : profile.datacenter
  ])

  # OS aliases are mapped to actual vCenter template names by the environment administrator.
  vm_templates = {
    for key, vm in var.virtual_machines : key => lookup(
      var.infrastructure.templates,
      vm.os,
      ""
    )
  }

  vm_effective_cores_per_socket = {
    for key, vm in var.virtual_machines : key => (
      vm.cores_per_socket != null ? vm.cores_per_socket : (
        var.provider_supports_automatic_cpu_topology &&
        data.vsphere_virtual_machine.template[key].hardware_version >= 20
        ? 0
        : 1
      )
    )
  }
}

###############################################################################
# Targeted discovery: only objects referenced by the selected placement profiles
# and VM OS aliases are looked up. No full vCenter inventory export is needed.
###############################################################################

data "vsphere_datacenter" "this" {
  for_each = local.used_datacenter_names
  name     = each.value
}

data "vsphere_compute_cluster" "this" {
  for_each = local.used_placement_profiles

  name          = each.value.cluster
  datacenter_id = data.vsphere_datacenter.this[each.value.datacenter].id
}

data "vsphere_host" "this" {
  for_each = local.used_placement_profiles

  name          = each.value.host
  datacenter_id = data.vsphere_datacenter.this[each.value.datacenter].id
}

data "vsphere_datastore" "this" {
  for_each = local.used_placement_profiles

  name          = each.value.datastore
  datacenter_id = data.vsphere_datacenter.this[each.value.datacenter].id
}

# Resolve a network by its exact display name through the vCenter REST API.
# VMware inventory names can escape reserved characters (for example "/" as "%2f").
# The resolver therefore lists networks within the selected Datacenter and performs
# exact matching after decoding VMware's inventory-name escaping.
#
# Pass the logical Datacenter name, not a user-supplied MOID. The resolver discovers
# the API Datacenter identifier itself. Credentials remain in TF_VAR_* environment
# variables and are never included in this external data-source query or its result.
# The effective, non-secret root TLS policy is forwarded explicitly.
data "external" "network" {
  for_each = local.used_placement_profiles

  program = [
    "python3",
    "${path.module}/scripts/resolve_network.py",
  ]

  query = {
    network_name         = each.value.port_group
    datacenter_name      = each.value.datacenter
    allow_unverified_ssl = tostring(var.allow_unverified_ssl)
  }
}

data "vsphere_virtual_machine" "template" {
  for_each = var.virtual_machines

  name = local.vm_templates[each.key]
  datacenter_id = data.vsphere_datacenter.this[
    var.infrastructure.placement_profiles[local.vm_placement_profile_names[each.key]].datacenter
  ].id
}

###############################################################################
# VM provisioning
###############################################################################

resource "vsphere_virtual_machine" "this" {
  for_each = var.virtual_machines

  # Identity and placement. One profile selects a coherent host/cluster/storage/network tuple.
  name             = coalesce(each.value.name, each.key)
  folder           = var.infrastructure.placement_profiles[local.vm_placement_profile_names[each.key]].folder
  resource_pool_id = data.vsphere_compute_cluster.this[local.vm_placement_profile_names[each.key]].resource_pool_id
  datastore_id     = data.vsphere_datastore.this[local.vm_placement_profile_names[each.key]].id
  host_system_id   = data.vsphere_host.this[local.vm_placement_profile_names[each.key]].id

  # Preserve guest OS, SCSI controller and firmware settings from the template.
  guest_id  = data.vsphere_virtual_machine.template[each.key].guest_id
  scsi_type = data.vsphere_virtual_machine.template[each.key].scsi_type
  firmware  = data.vsphere_virtual_machine.template[each.key].firmware

  # CPU: total vCPU count and the resolved topology policy.
  num_cpus             = each.value.cpu
  num_cores_per_socket = local.vm_effective_cores_per_socket[each.key]
  cpu_hot_add_enabled  = each.value.cpu_hot_add_enabled

  # Memory is expressed in MB by the vSphere provider.
  # Make the vSphere UI limit explicit: by default it equals the configured RAM.
  # This is a ceiling, not a reservation/guarantee of physical host RAM.
  memory                 = each.value.memory_mb
  memory_limit           = each.value.memory_limit_mb == null ? each.value.memory_mb : each.value.memory_limit_mb
  memory_hot_add_enabled = each.value.memory_hot_add_enabled

  wait_for_guest_net_timeout = var.wait_for_guest_net_timeout

  # Current module interface intentionally supports one NIC per VM.
  network_interface {
    network_id = data.external.network[local.vm_placement_profile_names[each.key]].result["network_id"]
    adapter_type = try(
      data.vsphere_virtual_machine.template[each.key].network_interface_types[0],
      "vmxnet3"
    )
  }

  # OS disk: inherit the template's size when os_disk_size_gb is null.
  # A requested size is validated below and may not be smaller than the template disk.
  disk {
    label            = "disk0"
    unit_number      = 0
    size             = each.value.os_disk_size_gb == null ? try(data.vsphere_virtual_machine.template[each.key].disks[0].size, 0) : each.value.os_disk_size_gb
    eagerly_scrub    = try(data.vsphere_virtual_machine.template[each.key].disks[0].eagerly_scrub, false)
    thin_provisioned = try(data.vsphere_virtual_machine.template[each.key].disks[0].thin_provisioned, true)
    keep_on_remove   = false
  }

  # Optional data disks use named map keys and explicit SCSI unit numbers.
  # This avoids shifting the remaining disks' unit numbers when one disk is removed.
  # SCSI unit 7 is reserved; valid data-disk units are 1-6 and 8-15.
  dynamic "disk" {
    for_each = {
      for disk_name, disk in each.value.data_disks :
      format("%02.0f-%s", disk.unit_number, disk_name) => disk
    }
    iterator = data_disk

    content {
      # Keep the provider label stable by deriving it from the explicit SCSI unit.
      label            = "disk${data_disk.value.unit_number}"
      unit_number      = data_disk.value.unit_number
      size             = data_disk.value.size_gb
      thin_provisioned = data_disk.value.thin_provisioned
      eagerly_scrub    = data_disk.value.eagerly_scrub
      keep_on_remove   = data_disk.value.keep_on_remove
    }
  }

  # Clone and apply static IPv4 guest customization.
  clone {
    template_uuid = data.vsphere_virtual_machine.template[each.key].id
    timeout       = var.clone_timeout

    customize {
      timeout = var.customization_timeout

      linux_options {
        host_name = coalesce(each.value.hostname, each.value.name, each.key)
        domain    = each.value.domain
      }

      network_interface {
        ipv4_address = each.value.ip_address
        ipv4_netmask = each.value.prefix_length
      }

      ipv4_gateway    = each.value.gateway
      dns_server_list = each.value.dns_servers
      dns_suffix_list = length(each.value.dns_suffixes) > 0 ? each.value.dns_suffixes : null
    }
  }

  lifecycle {
    # A pinned ESXi host must resolve to the same root resource pool as the selected
    # cluster. The provider documents host.resource_pool_id as the cluster root pool
    # for a host that is a member of that cluster.
    precondition {
      condition = try(
        data.vsphere_host.this[local.vm_placement_profile_names[each.key]].resource_pool_id ==
        data.vsphere_compute_cluster.this[local.vm_placement_profile_names[each.key]].resource_pool_id,
        false
      )
      error_message = "Placement profile '${local.vm_placement_profile_names[each.key]}' selects an ESXi host that is not a member of its configured cluster. Check the profile's host and cluster names."
    }

    # The source template must have exactly one OS disk, located at SCSI unit 0.
    # The module adds data disks itself so template data disks cannot be duplicated.
    precondition {
      condition = try(
        length(data.vsphere_virtual_machine.template[each.key].disks) == 1 &&
        data.vsphere_virtual_machine.template[each.key].disks[0].unit_number == 0,
        false
      )
      error_message = "Template '${local.vm_templates[each.key]}' must contain exactly one OS disk at SCSI unit 0. Define additional disks through data_disks."
    }

    # Prevent a requested OS disk size from being smaller than the source template disk.
    precondition {
      condition = each.value.os_disk_size_gb == null ? true : try(
        each.value.os_disk_size_gb >= data.vsphere_virtual_machine.template[each.key].disks[0].size,
        false
      )
      error_message = "os_disk_size_gb for VM '${each.key}' cannot be smaller than the source template OS disk. Disk shrinking is not supported by this module."
    }

    # The module currently customizes one guest NIC. Fail clearly rather than silently
    # ignoring extra NICs already present on a source template.
    precondition {
      condition     = length(data.vsphere_virtual_machine.template[each.key].network_interface_types) == 1
      error_message = "Template '${local.vm_templates[each.key]}' must contain exactly one network interface. Multi-NIC support is not implemented in this module yet."
    }
  }
}
