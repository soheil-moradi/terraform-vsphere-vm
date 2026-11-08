output "vm_names" {
  description = "vSphere VM names keyed by the Terraform VM key."
  value       = { for key, vm in vsphere_virtual_machine.this : key => vm.name }
}

output "vm_ip_addresses" {
  description = "Configured static IPv4 addresses keyed by the Terraform VM key; treat as internal data."
  value       = { for key, vm in var.virtual_machines : key => vm.ip_address }
  sensitive   = true
}

output "vm_detected_ip_addresses" {
  description = "Guest IP addresses reported by VMware Tools; may be empty when Tools/networking is unavailable."
  value       = { for key, vm in vsphere_virtual_machine.this : key => vm.default_ip_address }
  sensitive   = true
}

output "vm_ids" {
  description = "vSphere managed object IDs keyed by the Terraform VM key."
  value       = { for key, vm in vsphere_virtual_machine.this : key => vm.id }
  sensitive   = true
}

output "vm_uuids" {
  description = "vSphere VM UUIDs keyed by the Terraform VM key."
  value       = { for key, vm in vsphere_virtual_machine.this : key => vm.uuid }
  sensitive   = true
}

output "vm_template_hardware_versions" {
  description = "Virtual hardware versions of the source templates used by each VM."
  value       = { for key, template in data.vsphere_virtual_machine.template : key => template.hardware_version }
}

output "vm_effective_cores_per_socket" {
  description = "Resolved cores-per-socket setting. Zero means automatic assignment at power-on when supported by the provider/API profile."
  value       = local.vm_effective_cores_per_socket
}
