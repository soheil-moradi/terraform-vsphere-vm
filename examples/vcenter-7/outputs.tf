output "vm_names" {
  description = "Created VM names keyed by the Terraform VM key."
  value       = module.vm_fleet.vm_names
}

output "vm_ip_addresses" {
  description = "Configured static guest IP addresses. Treat as internal infrastructure data."
  value       = module.vm_fleet.vm_ip_addresses
  sensitive   = true
}

output "vm_detected_ip_addresses" {
  description = "Guest IP addresses reported by VMware Tools."
  value       = module.vm_fleet.vm_detected_ip_addresses
  sensitive   = true
}

output "vm_ids" {
  description = "vSphere managed object IDs."
  value       = module.vm_fleet.vm_ids
  sensitive   = true
}

output "vm_uuids" {
  description = "vSphere VM UUIDs."
  value       = module.vm_fleet.vm_uuids
  sensitive   = true
}

output "vm_template_hardware_versions" {
  description = "Virtual hardware version of each source template."
  value       = module.vm_fleet.vm_template_hardware_versions
}

output "vm_effective_cores_per_socket" {
  description = "Resolved CPU topology configuration for each VM."
  value       = module.vm_fleet.vm_effective_cores_per_socket
}
