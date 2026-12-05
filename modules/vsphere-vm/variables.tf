###############################################################################
# Environment profile (owned by the infrastructure administrator)
###############################################################################

variable "infrastructure" {
  description = "Environment-owned catalog of host-pinned placement profiles and OS template aliases."
  type = object({
    default_placement_profile = string
    placement_profiles = map(object({
      datacenter = string
      cluster    = string
      host       = string
      datastore  = string
      port_group = string
      folder     = optional(string)
    }))
    templates = map(string)
  })
  nullable = false

  validation {
    condition = (
      length(trimspace(var.infrastructure.default_placement_profile)) > 0 &&
      length(var.infrastructure.placement_profiles) > 0 &&
      contains(keys(var.infrastructure.placement_profiles), var.infrastructure.default_placement_profile) &&
      alltrue([
        for profile_name, profile in var.infrastructure.placement_profiles :
        can(regex("^[a-z][a-z0-9_-]{0,39}$", profile_name)) &&
        alltrue([
          for value in [
            profile.datacenter,
            profile.cluster,
            profile.host,
            profile.datastore,
            profile.port_group,
          ] : length(trimspace(value)) > 0
        ]) &&
        (profile.folder == null ? true : length(trimspace(profile.folder)) > 0)
      ]) &&
      length(var.infrastructure.templates) > 0 &&
      alltrue([
        for os_key, template_name in var.infrastructure.templates :
        contains(["ubuntu-2404", "debian-13"], os_key) && length(trimspace(template_name)) > 0
      ])
    )
    error_message = "infrastructure must define a valid default_placement_profile, at least one placement profile with non-empty datacenter/cluster/host/datastore/port_group values, and at least one supported OS template mapping. Profile keys must use lowercase letters, digits, underscore, or hyphen. Network names are resolved automatically by exact name within the selected datacenter."
  }
}

variable "allow_unverified_ssl" {
  description = "Disable TLS certificate verification in the external network resolver. Pass the same effective value used in the root vSphere provider."
  type        = bool
  default     = false
  nullable    = false
}

variable "provider_supports_automatic_cpu_topology" {
  description = <<-EOT
    Set true only when the selected vSphere provider and target vCenter API support
    automatic CPU topology (num_cores_per_socket = 0). The vCenter 8 profile enables
    this for provider 2.17.1; the vCenter 7 profile leaves it disabled for provider 2.14.2.
  EOT
  type        = bool
  default     = false
}

###############################################################################
# Operation timeouts
###############################################################################

variable "clone_timeout" {
  description = "Maximum time to wait for the vSphere clone operation, in minutes."
  type        = number
  default     = 30

  validation {
    condition     = var.clone_timeout >= 1 && var.clone_timeout == floor(var.clone_timeout)
    error_message = "clone_timeout must be a positive whole number of minutes."
  }
}

variable "customization_timeout" {
  description = "Maximum time to wait for Linux guest customization, in minutes."
  type        = number
  default     = 20

  validation {
    condition     = var.customization_timeout >= 1 && var.customization_timeout == floor(var.customization_timeout)
    error_message = "customization_timeout must be a positive whole number of minutes."
  }
}

variable "wait_for_guest_net_timeout" {
  description = "Minutes to wait for VMware Tools to report guest networking; zero disables the wait."
  type        = number
  default     = 5

  validation {
    condition     = var.wait_for_guest_net_timeout >= 0 && var.wait_for_guest_net_timeout == floor(var.wait_for_guest_net_timeout)
    error_message = "wait_for_guest_net_timeout must be a non-negative whole number of minutes."
  }
}

###############################################################################
# VM fleet definition
###############################################################################

variable "virtual_machines" {
  description = <<-EOT
    Map of Linux VM definitions. The map key is the stable Terraform resource identity.
    The source template must contain exactly one OS disk at SCSI unit 0 and one NIC.
    The OS disk size can inherit the template size or be increased per VM. Additional
    data disks are defined as a map with stable logical names and explicit SCSI unit numbers.
  EOT

  type = map(object({
    # Consumers select a supported OS alias; the environment profile maps it to a real template.
    os = optional(string, "ubuntu-2404")

    # Optional logical profile alias. Null uses infrastructure.default_placement_profile.
    # This selects a complete host/cluster/local-datastore/network tuple atomically.
    placement_profile = optional(string)

    # VM inventory name and guest operating-system identity.
    name     = optional(string)
    hostname = optional(string)
    domain   = optional(string, "example.test")

    # Static IPv4 guest customization. DHCP is not used by this module.
    ip_address    = string
    prefix_length = optional(number, 24)
    gateway       = string
    dns_servers   = list(string)
    dns_suffixes  = optional(list(string), [])

    # Compute sizing.
    cpu              = optional(number, 2)
    cores_per_socket = optional(number)
    # Allow vSphere to add vCPUs while the guest is powered on when the selected
    # virtual hardware and guest OS support CPU Hot Add. Changing this setting
    # can itself require a VM reboot; it is intentionally disabled by default.
    cpu_hot_add_enabled = optional(bool, false)
    memory_mb           = optional(number, 2048)
    # Null means an explicit vSphere Memory Limit equal to memory_mb.
    # An override must be >= configured memory to avoid artificially throttling the guest.
    memory_limit_mb = optional(number)
    # Allow vSphere to add memory while the guest is powered on when the selected
    # virtual hardware and guest OS support Memory Hot Add. The configured
    # memory_limit_mb must cover the intended future memory ceiling.
    memory_hot_add_enabled = optional(bool, false)

    # OS disk: null inherits the source template size; a value may only be >= template size.
    os_disk_size_gb = optional(number)

    # Additional data disks use stable names and explicit SCSI unit numbers.
    # A map prevents positional renumbering when one disk is removed from configuration.
    data_disks = optional(map(object({
      unit_number      = number
      size_gb          = number
      thin_provisioned = optional(bool, true)
      eagerly_scrub    = optional(bool, false)
      keep_on_remove   = optional(bool, false)
    })), {})
  }))
  nullable = false

  validation {
    condition     = length(var.virtual_machines) > 0
    error_message = "Define at least one VM in virtual_machines."
  }

  validation {
    condition = length(distinct([
      for key, vm in var.virtual_machines : coalesce(vm.name, key)
    ])) == length(var.virtual_machines)
    error_message = "Each VM must have a unique effective vSphere name."
  }

  validation {
    condition = length(distinct([
      for vm in values(var.virtual_machines) : vm.ip_address
    ])) == length(var.virtual_machines)
    error_message = "Every VM in this input map must have a unique static IPv4 address. This does not check IPs already in use outside Terraform."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      vm.cpu >= 1 && vm.cpu <= 128 && vm.cpu == floor(vm.cpu)
    ])
    error_message = "cpu must be a whole number between 1 and 128 for every VM."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      vm.cores_per_socket == null ? true : (
        vm.cores_per_socket >= 1 &&
        vm.cores_per_socket <= vm.cpu &&
        vm.cores_per_socket == floor(vm.cores_per_socket) &&
        vm.cpu % vm.cores_per_socket == 0
      )
    ])
    error_message = "cores_per_socket must be null (automatic/default selection) or a positive whole-number divisor of cpu. Do not set zero; zero is selected internally only when supported."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      vm.memory_mb >= 512 && vm.memory_mb == floor(vm.memory_mb)
    ])
    error_message = "memory_mb must be a whole number of at least 512 MB for every VM."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      vm.memory_limit_mb == null ? true : (
        vm.memory_limit_mb >= vm.memory_mb &&
        vm.memory_limit_mb == floor(vm.memory_limit_mb)
      )
    ])
    error_message = "memory_limit_mb must be omitted/null (defaults to memory_mb) or a whole number greater than or equal to memory_mb. A lower limit can throttle guest memory under host pressure."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      vm.prefix_length >= 1 && vm.prefix_length <= 32 && vm.prefix_length == floor(vm.prefix_length)
    ])
    error_message = "prefix_length must be an integer between 1 and 32."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      can(regex("^(\\d{1,3}\\.){3}\\d{1,3}$", vm.ip_address)) &&
      can(cidrhost("${vm.ip_address}/${vm.prefix_length}", 0))
    ])
    error_message = "ip_address must be a valid IPv4 address without a CIDR suffix."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      can(regex("^(\\d{1,3}\\.){3}\\d{1,3}$", vm.gateway)) &&
      can(cidrhost("${vm.gateway}/32", 0))
    ])
    error_message = "gateway must be a valid IPv4 address."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines : try(
        length(vm.dns_servers) > 0 && alltrue([
          for dns in vm.dns_servers :
          can(regex("^(\\d{1,3}\\.){3}\\d{1,3}$", dns)) && can(cidrhost("${dns}/32", 0))
        ]),
        false
      )
    ])
    error_message = "Each VM must define at least one valid IPv4 DNS server."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      (vm.name == null ? true : length(trimspace(vm.name)) > 0) &&
      (vm.hostname == null ? true : length(trimspace(vm.hostname)) > 0) &&
      length(trimspace(vm.domain)) > 0
    ])
    error_message = "VM name, hostname, and domain values must not be empty when provided."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      vm.os_disk_size_gb == null ? true : (
        vm.os_disk_size_gb >= 1 && vm.os_disk_size_gb == floor(vm.os_disk_size_gb)
      )
    ])
    error_message = "os_disk_size_gb must be null or a positive whole number of GiB. The module also checks that it is not smaller than the source template disk."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines : length(vm.data_disks) <= 14
    ])
    error_message = "A maximum of 14 additional data disks is supported on the first SCSI controller."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      length(distinct([for _, disk in vm.data_disks : disk.unit_number])) == length(vm.data_disks)
    ])
    error_message = "Each data disk must use a unique SCSI unit_number within its VM."
  }

  validation {
    condition = alltrue(flatten([
      for _, vm in var.virtual_machines : [
        for disk_name, disk in vm.data_disks : try(
          can(regex("^[a-z][a-z0-9_-]{0,39}$", disk_name)) &&
          disk.unit_number >= 1 &&
          disk.unit_number <= 15 &&
          disk.unit_number == floor(disk.unit_number) &&
          disk.unit_number != 7 &&
          disk.size_gb >= 1 &&
          disk.size_gb == floor(disk.size_gb) &&
          !(disk.thin_provisioned && disk.eagerly_scrub),
          false
        )
      ]
    ]))
    error_message = "Data disk names must start with a lowercase letter and contain only lowercase letters, digits, '_' or '-'. Each disk must use a unique SCSI unit_number from 1 to 15 (excluding reserved unit 7), a positive whole-number GiB size, and a valid provisioning combination."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      contains(["ubuntu-2404", "debian-13"], vm.os) && contains(keys(var.infrastructure.templates), vm.os)
    ])
    error_message = "Each VM os must be ubuntu-2404 or debian-13, and that OS alias must exist in infrastructure.templates."
  }

  validation {
    condition = alltrue([
      for _, vm in var.virtual_machines :
      vm.placement_profile == null ? true : (
        length(trimspace(vm.placement_profile)) > 0 &&
        contains(keys(var.infrastructure.placement_profiles), vm.placement_profile)
      )
    ])
    error_message = "placement_profile must be omitted/null (to use the default) or match a key defined in infrastructure.placement_profiles."
  }
}
