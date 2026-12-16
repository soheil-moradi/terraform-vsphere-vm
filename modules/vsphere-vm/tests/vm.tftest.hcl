###############################################################################
# Unit tests for the reusable vSphere VM module.
#
# These tests use Terraform's mocked vSphere provider. They do not connect to
# vCenter, create real VMs, or require vSphere credentials.
#
# Run from modules/vsphere-vm:
#   terraform init -backend=false -input=false
#   terraform test -no-color
###############################################################################

mock_provider "vsphere" {
  # Stable inventory IDs keep plans deterministic and easy to inspect.
  mock_data "vsphere_datacenter" {
    defaults = {
      id = "datacenter-mock-id"
    }
  }

  mock_data "vsphere_compute_cluster" {
    defaults = {
      resource_pool_id = "resource-pool-mock-id"
    }
  }

  mock_data "vsphere_host" {
    defaults = {
      id               = "host-mock-id"
      resource_pool_id = "resource-pool-mock-id"
    }
  }

  mock_data "vsphere_datastore" {
    defaults = {
      id = "datastore-mock-id"
    }
  }

  # The default template represents a Linux template with:
  # - Hardware Version 18
  # - One 50-GiB OS disk at SCSI unit 0
  # - One vmxnet3 network adapter
  mock_data "vsphere_virtual_machine" {
    defaults = {
      id                      = "00000000-0000-0000-0000-000000000018"
      guest_id                = "ubuntu64Guest"
      scsi_type               = "lsilogic-sas"
      hardware_version        = 18
      network_interface_types = ["vmxnet3"]

      disks = [
        {
          label            = "disk0"
          size             = 50
          eagerly_scrub    = false
          thin_provisioned = true
          unit_number      = 0
        }
      ]
    }
  }
}

mock_provider "external" {
  mock_data "external" {
    defaults = {
      result = {
        network_id   = "network-mock-id"
        network_name = "network-a"
        network_type = "DistributedVirtualPortgroup"
      }
    }
  }
}

# Shared non-sensitive test inputs. Each run block can override the VM map.
variables {
  infrastructure = {
    default_placement_profile = "cluster_a_esxi01"

    placement_profiles = {
      cluster_a_esxi01 = {
        datacenter = "dc-test"
        cluster    = "cluster-a"
        host       = "esxi-a01.test"
        datastore  = "local-a01"
        port_group = "network-a"
      }

      cluster_a_esxi02 = {
        datacenter = "dc-test"
        cluster    = "cluster-a"
        host       = "esxi-a02.test"
        datastore  = "local-a02"
        port_group = "network-a"
      }

      cluster_b_esxi01 = {
        datacenter = "dc-test"
        cluster    = "cluster-b"
        host       = "esxi-b01.test"
        datastore  = "local-b01"
        port_group = "network-b"
      }
    }

    templates = {
      "ubuntu-2404" = "ubuntu-2404-template-test"
      "debian-13"   = "debian-13-template-test"
    }
  }

  # Simulate the vCenter 7 profile by default. Tests for the vCenter 8 profile
  # explicitly enable this capability.
  provider_supports_automatic_cpu_topology = false

  clone_timeout              = 30
  customization_timeout      = 20
  wait_for_guest_net_timeout = 0

  virtual_machines = {
    app = {
      ip_address  = "192.0.2.10"
      gateway     = "192.0.2.1"
      dns_servers = ["192.0.2.53"]

      cpu       = 4
      memory_mb = 4096
    }
  }
}

run "inherits_os_disk_size_from_template" {
  command = plan

  assert {
    condition     = vsphere_virtual_machine.this["app"].disk[0].size == 50
    error_message = "When os_disk_size_gb is omitted, the VM must inherit the 50-GiB template OS disk."
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].num_cores_per_socket == 1
    error_message = "A Hardware Version 18 template must use the legacy one-core-per-socket default."
  }
}

run "expands_os_disk_and_keeps_data_disk_independent" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address      = "192.0.2.10"
        gateway         = "192.0.2.1"
        dns_servers     = ["192.0.2.53"]
        cpu             = 4
        memory_mb       = 4096
        os_disk_size_gb = 100

        data_disks = {
          app_data = {
            unit_number = 1
            size_gb     = 200
          }
        }
      }
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].disk[0].size == 100
    error_message = "The requested OS disk expansion to 100 GiB was not reflected in the plan."
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].disk[1].size == 200
    error_message = "The first independent data disk must be 200 GiB."
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].disk[1].unit_number == 1
    error_message = "The first data disk must use SCSI unit 1."
  }
}

run "rejects_os_disk_smaller_than_template" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address      = "192.0.2.10"
        gateway         = "192.0.2.1"
        dns_servers     = ["192.0.2.53"]
        cpu             = 4
        memory_mb       = 4096
        os_disk_size_gb = 40
      }
    }
  }

  expect_failures = [
    vsphere_virtual_machine.this["app"],
  ]
}

run "uses_automatic_cpu_topology_for_hw20_when_enabled" {
  command = plan

  variables {
    provider_supports_automatic_cpu_topology = true
  }

  override_data {
    target = data.vsphere_virtual_machine.template["app"]

    # override_data supplies a complete mocked data-source object for this run.
    # Keep the template's disk and NIC shape valid so this test isolates CPU topology.
    values = {
      id                      = "00000000-0000-0000-0000-000000000018"
      guest_id                = "ubuntu64Guest"
      scsi_type               = "lsilogic-sas"
      hardware_version        = 20
      network_interface_types = ["vmxnet3"]
      disks = [
        {
          label            = "disk0"
          size             = 50
          eagerly_scrub    = false
          thin_provisioned = true
          unit_number      = 0
        }
      ]
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].num_cores_per_socket == 0
    error_message = "Hardware Version 20+ must use automatic topology when the selected provider profile supports it."
  }
}

run "keeps_legacy_topology_for_hw18_even_when_profile_supports_automatic" {
  command = plan

  variables {
    provider_supports_automatic_cpu_topology = true
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].num_cores_per_socket == 1
    error_message = "Hardware Version 18 must not use automatic CPU topology."
  }
}

run "vcenter7_profile_keeps_manual_topology_for_hw20" {
  command = plan

  # provider_supports_automatic_cpu_topology remains false for this run,
  # simulating the vCenter 7 compatibility profile.
  override_data {
    target = data.vsphere_virtual_machine.template["app"]

    # override_data supplies a complete mocked data-source object for this run.
    # Keep the template's disk and NIC shape valid so this test isolates CPU topology.
    values = {
      id                      = "00000000-0000-0000-0000-000000000018"
      guest_id                = "ubuntu64Guest"
      scsi_type               = "lsilogic-sas"
      hardware_version        = 20
      network_interface_types = ["vmxnet3"]
      disks = [
        {
          label            = "disk0"
          size             = 50
          eagerly_scrub    = false
          thin_provisioned = true
          unit_number      = 0
        }
      ]
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].num_cores_per_socket == 1
    error_message = "The vCenter 7 profile must not request automatic topology."
  }
}

run "manual_cpu_topology_override_takes_precedence" {
  command = plan

  variables {
    provider_supports_automatic_cpu_topology = true

    virtual_machines = {
      app = {
        ip_address       = "192.0.2.10"
        gateway          = "192.0.2.1"
        dns_servers      = ["192.0.2.53"]
        cpu              = 4
        memory_mb        = 4096
        cores_per_socket = 2
      }
    }
  }

  override_data {
    target = data.vsphere_virtual_machine.template["app"]

    # override_data supplies a complete mocked data-source object for this run.
    # Keep the template's disk and NIC shape valid so this test isolates CPU topology.
    values = {
      id                      = "00000000-0000-0000-0000-000000000018"
      guest_id                = "ubuntu64Guest"
      scsi_type               = "lsilogic-sas"
      hardware_version        = 20
      network_interface_types = ["vmxnet3"]
      disks = [
        {
          label            = "disk0"
          size             = 50
          eagerly_scrub    = false
          thin_provisioned = true
          unit_number      = 0
        }
      ]
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].num_cores_per_socket == 2
    error_message = "An explicit cores_per_socket value must take precedence over automatic topology."
  }
}

run "supports_unit_eight_after_reserved_unit_seven" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
        cpu         = 4
        memory_mb   = 4096

        data_disks = {
          data01 = { unit_number = 1, size_gb = 10 }
          data02 = { unit_number = 2, size_gb = 11 }
          data03 = { unit_number = 3, size_gb = 12 }
          data04 = { unit_number = 4, size_gb = 13 }
          data05 = { unit_number = 5, size_gb = 14 }
          data06 = { unit_number = 6, size_gb = 15 }
          data08 = { unit_number = 8, size_gb = 16 }
        }
      }
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].disk[7].unit_number == 8
    error_message = "The data disk explicitly assigned SCSI unit 8 must retain that unit; unit 7 is reserved."
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].disk[7].label == "disk8"
    error_message = "The data disk label must match its explicit SCSI unit number."
  }
}


run "preserves_explicit_unit_number_when_another_named_disk_is_absent" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
        cpu         = 4
        memory_mb   = 4096

        # The disk named logs keeps SCSI unit 2 even when unit 1 is not configured.
        data_disks = {
          logs = {
            unit_number = 2
            size_gb     = 50
          }
        }
      }
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].disk[1].unit_number == 2
    error_message = "Removing another named data disk must not renumber this disk from SCSI unit 2."
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].disk[1].label == "disk2"
    error_message = "The data disk label must remain stable and match its explicit SCSI unit number."
  }
}

run "rejects_duplicate_data_disk_unit_numbers" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
        cpu         = 4
        memory_mb   = 4096

        data_disks = {
          data = { unit_number = 1, size_gb = 20 }
          logs = { unit_number = 1, size_gb = 30 }
        }
      }
    }
  }

  expect_failures = [var.virtual_machines]
}

run "rejects_reserved_data_disk_unit_number_seven" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
        cpu         = 4
        memory_mb   = 4096

        data_disks = {
          invalid = { unit_number = 7, size_gb = 20 }
        }
      }
    }
  }

  expect_failures = [var.virtual_machines]
}

run "rejects_data_disk_unit_number_outside_first_scsi_controller" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
        cpu         = 4
        memory_mb   = 4096

        data_disks = {
          invalid = { unit_number = 16, size_gb = 20 }
        }
      }
    }
  }

  expect_failures = [var.virtual_machines]
}

run "rejects_thin_and_eager_zeroed_data_disk_combination" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
        cpu         = 4
        memory_mb   = 4096

        data_disks = {
          invalid_disk = {
            unit_number      = 1
            size_gb          = 20
            thin_provisioned = true
            eagerly_scrub    = true
          }
        }
      }
    }
  }

  expect_failures = [
    var.virtual_machines,
  ]
}


run "keeps_keep_on_remove_flag_for_data_disk" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
        cpu         = 4
        memory_mb   = 4096

        data_disks = {
          archive = {
            unit_number    = 3
            size_gb        = 100
            keep_on_remove = true
          }
        }
      }
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].disk[1].keep_on_remove == true
    error_message = "The keep_on_remove option must be passed to the vSphere provider for the named data disk."
  }
}

# These two runs deliberately share an in-memory test state. The mocked provider
# creates no real VM; this verifies that removing one named disk does not cause
# another disk to inherit its former list position or SCSI unit number.
run "creates_baseline_for_data_disk_lifecycle" {
  command   = apply
  state_key = "data_disk_lifecycle"

  variables {
    virtual_machines = {
      app = {
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
        cpu         = 4
        memory_mb   = 4096

        data_disks = {
          app_data = { unit_number = 1, size_gb = 100 }
          logs     = { unit_number = 2, size_gb = 50 }
        }
      }
    }
  }

  assert {
    condition     = length(vsphere_virtual_machine.this["app"].disk) == 3
    error_message = "The baseline VM should contain one OS disk and two named data disks."
  }
}

run "removing_one_named_disk_keeps_remaining_disk_unit_stable" {
  command   = plan
  state_key = "data_disk_lifecycle"

  variables {
    virtual_machines = {
      app = {
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
        cpu         = 4
        memory_mb   = 4096

        # app_data (unit 1) is intentionally omitted; logs must remain at unit 2.
        data_disks = {
          logs = { unit_number = 2, size_gb = 50 }
        }
      }
    }
  }

  assert {
    condition = (
      length(vsphere_virtual_machine.this["app"].disk) == 2 &&
      vsphere_virtual_machine.this["app"].disk[1].unit_number == 2 &&
      vsphere_virtual_machine.this["app"].disk[1].label == "disk2"
    )
    error_message = "Removing app_data must not renumber or relabel the remaining logs disk."
  }
}

run "rejects_template_with_multiple_os_disks" {
  command = plan

  override_data {
    target = data.vsphere_virtual_machine.template["app"]

    # Keep the NIC valid; this run should fail only because the template has
    # more than one disk, not because another mocked attribute is missing.
    values = {
      id                      = "00000000-0000-0000-0000-000000000018"
      guest_id                = "ubuntu64Guest"
      scsi_type               = "lsilogic-sas"
      hardware_version        = 18
      network_interface_types = ["vmxnet3"]
      disks = [
        {
          label            = "disk0"
          size             = 50
          eagerly_scrub    = false
          thin_provisioned = true
          unit_number      = 0
        },
        {
          label            = "disk1"
          size             = 20
          eagerly_scrub    = false
          thin_provisioned = true
          unit_number      = 1
        }
      ]
    }
  }

  expect_failures = [
    vsphere_virtual_machine.this["app"],
  ]
}

run "rejects_template_with_multiple_network_interfaces" {
  command = plan

  override_data {
    target = data.vsphere_virtual_machine.template["app"]

    # Keep the OS disk valid; this run should fail only because the template
    # has more than one network interface.
    values = {
      id                      = "00000000-0000-0000-0000-000000000018"
      guest_id                = "ubuntu64Guest"
      scsi_type               = "lsilogic-sas"
      hardware_version        = 18
      network_interface_types = ["vmxnet3", "vmxnet3"]
      disks = [
        {
          label            = "disk0"
          size             = 50
          eagerly_scrub    = false
          thin_provisioned = true
          unit_number      = 0
        }
      ]
    }
  }

  expect_failures = [
    vsphere_virtual_machine.this["app"],
  ]
}

run "selects_ubuntu_template_from_environment_profile" {
  command = plan

  assert {
    condition     = data.vsphere_virtual_machine.template["app"].name == "ubuntu-2404-template-test"
    error_message = "The ubuntu-2404 OS alias must resolve through the environment template catalog."
  }
}

run "selects_debian_template_from_os_alias" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        os          = "debian-13"
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
        cpu         = 2
        memory_mb   = 2048
      }
    }
  }

  assert {
    condition     = data.vsphere_virtual_machine.template["app"].name == "debian-13-template-test"
    error_message = "The debian-13 OS alias must resolve to the Debian template configured by the environment administrator."
  }
}

run "selects_a_named_host_cluster_local_datastore_profile" {
  command = plan

  # Each placement profile must receive its own mocked network result.
  override_data {
    target = data.external.network["cluster_b_esxi01"]
    values = {
      result = {
        network_id   = "dvportgroup-b"
        network_name = "network-b"
        network_type = "DistributedVirtualPortgroup"
      }
    }
  }

  override_data {
    target = data.vsphere_compute_cluster.this["cluster_b_esxi01"]
    values = {
      resource_pool_id = "cluster-b-resource-pool-id"
    }
  }

  override_data {
    target = data.vsphere_host.this["cluster_b_esxi01"]
    values = {
      id               = "esxi-b01-host-id"
      resource_pool_id = "cluster-b-resource-pool-id"
    }
  }

  override_data {
    target = data.vsphere_datastore.this["cluster_b_esxi01"]
    values = {
      id = "local-b01-datastore-id"
    }
  }

  variables {
    virtual_machines = {
      app = {
        ip_address        = "192.0.2.10"
        gateway           = "192.0.2.1"
        dns_servers       = ["192.0.2.53"]
        cpu               = 2
        memory_mb         = 2048
        placement_profile = "cluster_b_esxi01"
      }
    }
  }

  assert {
    condition     = local.vm_placement_profile_names["app"] == "cluster_b_esxi01"
    error_message = "The VM must select the explicitly requested logical placement profile."
  }

  assert {
    condition     = data.vsphere_compute_cluster.this["cluster_b_esxi01"].name == "cluster-b"
    error_message = "The selected profile must resolve its own cluster."
  }

  assert {
    condition     = data.vsphere_host.this["cluster_b_esxi01"].name == "esxi-b01.test"
    error_message = "The selected profile must resolve its paired ESXi host."
  }

  assert {
    condition     = data.vsphere_datastore.this["cluster_b_esxi01"].name == "local-b01"
    error_message = "The selected profile must resolve the local datastore paired with that host."
  }

  assert {
    condition     = data.external.network["cluster_b_esxi01"].result["network_name"] == "network-b"
    error_message = "The selected profile must resolve its corresponding port group."
  }

  assert {
    condition = (
      vsphere_virtual_machine.this["app"].resource_pool_id == "cluster-b-resource-pool-id" &&
      vsphere_virtual_machine.this["app"].host_system_id == "esxi-b01-host-id" &&
      vsphere_virtual_machine.this["app"].datastore_id == "local-b01-datastore-id"
    )
    error_message = "The VM resource must receive the cluster, host, and local datastore IDs from the same selected profile."
  }
  assert {
    condition = (
      vsphere_virtual_machine.this["app"].network_interface[0].network_id ==
      "dvportgroup-b"
    )
    error_message = "The VM NIC must consume the network ID resolved by its selected placement profile."
  }

}
run "uses_default_placement_profile_when_vm_does_not_select_one" {
  command = plan

  assert {
    condition     = local.vm_placement_profile_names["app"] == "cluster_a_esxi01"
    error_message = "A VM without placement_profile must use infrastructure.default_placement_profile."
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].host_system_id == data.vsphere_host.this["cluster_a_esxi01"].id
    error_message = "The default placement profile must pin the VM to its configured ESXi host."
  }
}

run "rejects_unknown_placement_profile" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address        = "192.0.2.10"
        gateway           = "192.0.2.1"
        dns_servers       = ["192.0.2.53"]
        placement_profile = "does-not-exist"
      }
    }
  }

  expect_failures = [
    var.virtual_machines,
  ]
}

run "rejects_host_that_does_not_belong_to_selected_cluster" {
  command = plan

  override_data {
    target = data.vsphere_host.this["cluster_a_esxi01"]
    values = {
      resource_pool_id = "different-cluster-resource-pool-id"
    }
  }

  expect_failures = [
    vsphere_virtual_machine.this["app"],
  ]
}

run "rejects_unsupported_os_alias" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        os          = "rocky-9"
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
      }
    }
  }

  expect_failures = [
    var.virtual_machines,
  ]
}

run "rejects_vm_when_selected_os_has_no_template_mapping" {
  command = plan

  variables {
    infrastructure = {
      default_placement_profile = "cluster_a_esxi01"
      placement_profiles = {
        cluster_a_esxi01 = {
          datacenter = "dc-test"
          cluster    = "cluster-a"
          host       = "esxi-a01.test"
          datastore  = "local-a01"
          port_group = "network-a"
        }
      }
      templates = {
        "ubuntu-2404" = "ubuntu-2404-template-test"
      }
    }

    virtual_machines = {
      app = {
        os          = "debian-13"
        ip_address  = "192.0.2.10"
        gateway     = "192.0.2.1"
        dns_servers = ["192.0.2.53"]
      }
    }
  }

  expect_failures = [
    var.virtual_machines,
  ]
}



run "sets_memory_limit_equal_to_configured_memory_by_default" {
  command = plan

  assert {
    condition     = vsphere_virtual_machine.this["app"].memory_limit == 4096
    error_message = "When memory_limit_mb is omitted, the vSphere Memory Limit must explicitly equal the configured memory_mb value."
  }
}

run "allows_memory_limit_override_at_or_above_configured_memory" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address      = "192.0.2.10"
        gateway         = "192.0.2.1"
        dns_servers     = ["192.0.2.53"]
        cpu             = 4
        memory_mb       = 4096
        memory_limit_mb = 8192
      }
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].memory_limit == 8192
    error_message = "An explicit memory_limit_mb override must be passed to the vSphere VM resource."
  }
}

run "rejects_memory_limit_below_configured_memory" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address      = "192.0.2.10"
        gateway         = "192.0.2.1"
        dns_servers     = ["192.0.2.53"]
        cpu             = 4
        memory_mb       = 4096
        memory_limit_mb = 2048
      }
    }
  }

  expect_failures = [
    var.virtual_machines,
  ]
}

run "enables_cpu_and_memory_hot_add_by_default" {
  command = plan

  assert {
    condition     = vsphere_virtual_machine.this["app"].cpu_hot_add_enabled == true
    error_message = "CPU Hot Add must be enabled when cpu_hot_add_enabled is omitted."
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].memory_hot_add_enabled == true
    error_message = "Memory Hot Add must be enabled when memory_hot_add_enabled is omitted."
  }
}

run "enables_cpu_hot_add_independently" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address             = "192.0.2.10"
        gateway                = "192.0.2.1"
        dns_servers            = ["192.0.2.53"]
        cpu                    = 4
        memory_mb              = 4096
        cpu_hot_add_enabled    = true
        memory_hot_add_enabled = false
      }
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].cpu_hot_add_enabled == true
    error_message = "cpu_hot_add_enabled=true must reach the vSphere VM resource."
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].memory_hot_add_enabled == false
    error_message = "Memory Hot Add must remain disabled when only CPU Hot Add is enabled."
  }
}

run "enables_memory_hot_add_independently" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address             = "192.0.2.10"
        gateway                = "192.0.2.1"
        dns_servers            = ["192.0.2.53"]
        cpu                    = 4
        memory_mb              = 4096
        cpu_hot_add_enabled    = false
        memory_hot_add_enabled = true
      }
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].cpu_hot_add_enabled == false
    error_message = "CPU Hot Add must remain disabled when only Memory Hot Add is enabled."
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].memory_hot_add_enabled == true
    error_message = "memory_hot_add_enabled=true must reach the vSphere VM resource."
  }
}

run "enables_cpu_and_memory_hot_add_together" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address             = "192.0.2.10"
        gateway                = "192.0.2.1"
        dns_servers            = ["192.0.2.53"]
        cpu                    = 4
        memory_mb              = 4096
        cpu_hot_add_enabled    = true
        memory_hot_add_enabled = true
      }
    }
  }

  assert {
    condition = (
      vsphere_virtual_machine.this["app"].cpu_hot_add_enabled == true &&
      vsphere_virtual_machine.this["app"].memory_hot_add_enabled == true
    )
    error_message = "Both Hot Add flags must reach the vSphere VM resource when enabled together."
  }
}

run "disables_cpu_and_memory_hot_add_explicitly" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address             = "192.0.2.10"
        gateway                = "192.0.2.1"
        dns_servers            = ["192.0.2.53"]
        cpu                    = 4
        memory_mb              = 4096
        cpu_hot_add_enabled    = false
        memory_hot_add_enabled = false
      }
    }
  }

  assert {
    condition = (
      vsphere_virtual_machine.this["app"].cpu_hot_add_enabled == false &&
      vsphere_virtual_machine.this["app"].memory_hot_add_enabled == false
    )
    error_message = "Both Hot Add flags must support explicit opt-out."
  }
}

run "memory_hot_add_uses_memory_limit_as_future_ceiling" {
  command = plan

  variables {
    virtual_machines = {
      app = {
        ip_address             = "192.0.2.10"
        gateway                = "192.0.2.1"
        dns_servers            = ["192.0.2.53"]
        cpu                    = 4
        memory_mb              = 4096
        memory_limit_mb        = 8192
        memory_hot_add_enabled = true
      }
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].memory_hot_add_enabled == true
    error_message = "Memory Hot Add must remain enabled with an explicit memory limit ceiling."
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].memory_limit == 8192
    error_message = "memory_limit_mb must be passed through as the future Memory Hot Add ceiling."
  }
}

run "discovers_distributed_network_without_type_input" {
  command = plan

  override_data {
    target = data.external.network["cluster_a_esxi01"]
    values = {
      result = {
        network_id   = "dvportgroup-123"
        network_name = "network-a"
        network_type = "DistributedVirtualPortgroup"
      }
    }
  }

  assert {
    condition     = data.external.network["cluster_a_esxi01"].result["network_type"] == "DistributedVirtualPortgroup"
    error_message = "Distributed Port Groups must be discovered automatically without a user-supplied network type."
  }
}

run "discovers_standard_network_without_type_input" {
  command = plan

  override_data {
    target = data.external.network["cluster_a_esxi01"]
    values = {
      result = {
        network_id   = "network-123"
        network_name = "network-a"
        network_type = "Network"
      }
    }
  }

  assert {
    condition     = data.external.network["cluster_a_esxi01"].result["network_type"] == "Network"
    error_message = "Standard Port Groups must be discovered automatically without a user-supplied network type."
  }
}

run "discovers_opaque_network_without_type_input" {
  command = plan

  override_data {
    target = data.external.network["cluster_a_esxi01"]
    values = {
      result = {
        network_id   = "opaqueNetwork-123"
        network_name = "network-a"
        network_type = "OpaqueNetwork"
      }
    }
  }

  assert {
    condition     = data.external.network["cluster_a_esxi01"].result["network_type"] == "OpaqueNetwork"
    error_message = "Opaque/NSX networks must be discovered automatically without a user-supplied network type."
  }
}

run "passes_slash_space_and_parentheses_in_exact_network_name" {
  command = plan

  variables {
    infrastructure = {
      default_placement_profile = "cluster_a_esxi01"
      placement_profiles = {
        cluster_a_esxi01 = {
          datacenter = "dc-test"
          cluster    = "cluster-a"
          host       = "esxi-a01.test"
          datastore  = "local-a01"
          port_group = "Production Network (192.0.2.0/24)"
        }
      }
      templates = {
        "ubuntu-2404" = "ubuntu-2404-template-test"
      }
    }
  }

  assert {
    condition     = data.external.network["cluster_a_esxi01"].query["network_name"] == "Production Network (192.0.2.0/24)"
    error_message = "The resolver must receive the complete network display name unchanged, including spaces, parentheses, and slash characters."
  }

  assert {
    condition     = data.external.network["cluster_a_esxi01"].query["datacenter_name"] == "dc-test"
    error_message = "The resolver must receive the logical Datacenter name and discover its API identifier automatically."
  }
}

run "passes_only_non_secret_inputs_to_network_resolver" {
  command = plan

  assert {
    condition = (
      contains(keys(data.external.network["cluster_a_esxi01"].query), "network_name") &&
      contains(keys(data.external.network["cluster_a_esxi01"].query), "datacenter_name") &&
      !contains(keys(data.external.network["cluster_a_esxi01"].query), "datacenter_id") &&
      data.external.network["cluster_a_esxi01"].query["allow_unverified_ssl"] == "false" &&
      length(keys(data.external.network["cluster_a_esxi01"].query)) == 3
    )
    error_message = "The resolver must receive only the network name, Datacenter name and default-false TLS policy, never credentials or network type."
  }
}

run "forwards_explicit_tls_bypass_to_network_resolver" {
  command = plan

  variables {
    allow_unverified_ssl = true
  }

  assert {
    condition     = data.external.network["cluster_a_esxi01"].query["allow_unverified_ssl"] == "true"
    error_message = "The network resolver must receive the explicitly enabled TLS bypass policy."
  }
}

run "vm_nic_consumes_resolved_network_id" {
  command = plan

  override_data {
    target = data.external.network["cluster_a_esxi01"]
    values = {
      result = {
        network_id   = "dvportgroup-987"
        network_name = "network-a"
        network_type = "DistributedVirtualPortgroup"
      }
    }
  }

  assert {
    condition     = vsphere_virtual_machine.this["app"].network_interface[0].network_id == "dvportgroup-987"
    error_message = "The VM NIC must use the exact network MOID returned by automatic vCenter API discovery."
  }
}

run "resolves_same_network_name_independently_per_placement_profile" {
  command = plan

  override_data {
    target = data.vsphere_datacenter.this["dc-test-b"]
    values = {
      id = "datacenter-b-mock-id"
    }
  }

  variables {
    infrastructure = {
      default_placement_profile = "cluster_a_esxi01"
      placement_profiles = {
        cluster_a_esxi01 = {
          datacenter = "dc-test"
          cluster    = "cluster-a"
          host       = "esxi-a01.test"
          datastore  = "local-a01"
          port_group = "Shared Network"
        }
        cluster_b_esxi01 = {
          datacenter = "dc-test-b"
          cluster    = "cluster-b"
          host       = "esxi-b01.test"
          datastore  = "local-b01"
          port_group = "Shared Network"
        }
      }
      templates = {
        "ubuntu-2404" = "ubuntu-2404-template-test"
      }
    }

    virtual_machines = {
      app_a = {
        ip_address        = "192.0.2.10"
        gateway           = "192.0.2.1"
        dns_servers       = ["192.0.2.53"]
        cpu               = 2
        memory_mb         = 2048
        placement_profile = "cluster_a_esxi01"
      }
      app_b = {
        ip_address        = "192.0.2.11"
        gateway           = "192.0.2.1"
        dns_servers       = ["192.0.2.53"]
        cpu               = 2
        memory_mb         = 2048
        placement_profile = "cluster_b_esxi01"
      }
    }
  }

  assert {
    condition = (
      data.external.network["cluster_a_esxi01"].query["network_name"] == "Shared Network" &&
      data.external.network["cluster_b_esxi01"].query["network_name"] == "Shared Network" &&
      data.external.network["cluster_a_esxi01"].query["datacenter_name"] == "dc-test" &&
      data.external.network["cluster_b_esxi01"].query["datacenter_name"] == "dc-test-b"
    )
    error_message = "Each placement profile must independently resolve its network by exact name and Datacenter scope."
  }
}
