###############################################################################
# vCenter connection credentials
#
# Supply credentials at runtime through TF_VAR_* (optionally from a private .env)
# or an approved secret manager.
# Never place credentials in either environment.auto.tfvars or terraform.tfvars.
###############################################################################

variable "vsphere_user" {
  description = "vSphere API username; provide at runtime through TF_VAR_vsphere_user."
  type        = string
  sensitive   = true
  ephemeral   = true
  nullable    = false
}

variable "vsphere_password" {
  description = "vSphere API password; provide at runtime through TF_VAR_vsphere_password."
  type        = string
  sensitive   = true
  ephemeral   = true
  nullable    = false
}

variable "vsphere_server" {
  description = "vCenter FQDN or IP; provide at runtime through TF_VAR_vsphere_server."
  type        = string
  sensitive   = true
  ephemeral   = true
  nullable    = false
}

###############################################################################
# Provider connection settings (owned by the environment administrator).
###############################################################################

variable "allow_unverified_ssl" {
  description = "Disable TLS certificate validation for the provider and network resolver. Keep false and trust the vCenter CA certificate."
  type        = bool
  default     = false
}

variable "api_timeout" {
  description = "vSphere API operation timeout in minutes."
  type        = number
  default     = 10

  validation {
    condition     = var.api_timeout >= 1 && var.api_timeout == floor(var.api_timeout)
    error_message = "api_timeout must be a positive whole number of minutes."
  }
}

###############################################################################
# Environment profile (configured once by the infrastructure administrator).
# Consumers normally do not edit or need to know these vCenter inventory names.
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
        can(regex("^[a-z][a-z0-9_-]{0,39}$", os_key)) && try(length(trimspace(template_name)) > 0, false)
      ])
    )
    error_message = "infrastructure must define a valid default_placement_profile, at least one placement profile with non-empty datacenter/cluster/host/datastore/port_group values, and at least one valid OS template mapping. Profile keys must use lowercase letters, digits, underscore, or hyphen. Network names are resolved automatically by exact name within the selected datacenter."
  }
}

###############################################################################
# Workload input (normally maintained by the VM consumer).
###############################################################################

variable "virtual_machines" {
  description = "Map of VM workload definitions. Consumers choose an OS alias and VM settings, not vCenter inventory names."
  type        = any
  nullable    = false
}

###############################################################################
# Operation timeouts. Defaults are suitable for ordinary template clones.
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
