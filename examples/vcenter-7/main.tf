module "vm_fleet" {
  source = "../../modules/vsphere-vm"

  # Environment-wide defaults are managed separately from consumer VM inputs.
  infrastructure = var.infrastructure

  # Both the provider and external network resolver use the effective TLS policy.
  allow_unverified_ssl = var.allow_unverified_ssl

  clone_timeout              = var.clone_timeout
  customization_timeout      = var.customization_timeout
  wait_for_guest_net_timeout = var.wait_for_guest_net_timeout

  # Capability is tied to this profile's pinned provider version.
  provider_supports_automatic_cpu_topology = false

  virtual_machines = var.virtual_machines
}
