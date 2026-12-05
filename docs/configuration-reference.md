# Configuration reference

All actual values stay in the private workspace. See [configuration model](configuration-model.md) for complete HCL examples.

## Connection and root options

| Terraform variable | Default | Meaning |
| --- | --- | --- |
| vsphere_server | Required | vCenter hostname/IP; TF_VAR_vsphere_server |
| vsphere_user | Required | Runtime account; TF_VAR_vsphere_user |
| vsphere_password | Required | Runtime secret; TF_VAR_vsphere_password |
| allow_unverified_ssl | false | Effective TLS bypass for both clients |
| api_timeout | 10 | API timeout in minutes, positive integer |
| clone_timeout | 30 | Clone timeout in minutes, positive integer |
| customization_timeout | 20 | Guest customization timeout in minutes, positive integer |
| wait_for_guest_net_timeout | 5 | Network waiter minutes; 0 disables |

The first three inputs are sensitive and ephemeral; supply as runtime environment variables because the Python helper also reads them. Terraform variable precedence applies to TLS; do not duplicate connection values in tfvars. See [security](security-and-state.md).

## Infrastructure catalog

infrastructure.default_placement_profile must name a defined profile. infrastructure.placement_profiles is a map of atomic tuples with required datacenter, cluster, host, datastore and port_group strings; optional folder defaults to null. infrastructure.templates maps supported OS aliases (ubuntu-2404, debian-13) to actual template names. Only selected profiles are queried. See [placement](placement-profiles.md).

## VM map

| Field | Default | Notes |
| --- | --- | --- |
| os | ubuntu-2404 | Must be mapped in infrastructure.templates |
| placement_profile | null | Uses the default profile |
| name | map key | Unique effective VM name |
| hostname | name or key | Guest hostname |
| domain | example.test | Linux guest domain |
| ip_address | Required | Unique IPv4 within input map |
| prefix_length | 24 | Integer 1–32 |
| gateway | Required | IPv4 |
| dns_servers | Required | Nonempty IPv4 list |
| dns_suffixes | [] | Optional search suffixes |
| cpu | 2 | Integer 1–128 |
| cores_per_socket | null | Manual positive divisor of cpu, or module policy |
| cpu_hot_add_enabled | false | Requires guest/hardware compatibility |
| memory_mb | 2048 | Integer at least 512 MB |
| memory_limit_mb | null | Defaults to memory_mb; override >= memory_mb |
| memory_hot_add_enabled | false | Requires guest/hardware compatibility |
| os_disk_size_gb | null | Inherit template; only grow |
| data_disks | {} | Named map, stable SCSI unit |

Data disk fields: required unit_number (1–6 or 8–15, unique per VM), size_gb (positive integer), thin_provisioned (true), eagerly_scrub (false), keep_on_remove (false). Thin and eager scrub cannot both be true.

| Provisioning type | `thin_provisioned` | `eagerly_scrub` |
| --- | --- | --- |
| Thin Provision (default) | `true` | `false` |
| Thick Provision Lazy Zeroed | `false` | `false` |
| Thick Provision Eager Zeroed | `false` | `true` |
| Invalid (rejected by module validation) | `true` | `true` |

The OS disk inherits its template's flags. See [storage and provisioning examples](storage.md#disk-provisioning-types) for lifecycle precautions.

The child module's provider_supports_automatic_cpu_topology is a root capability flag, not a consumer setting. The root also forwards allow_unverified_ssl to the child (default false). Resource addresses and workload schema are unchanged by Phase 1.

## Outputs

vm_names, vm_ip_addresses, vm_detected_ip_addresses, vm_ids, vm_uuids, vm_template_hardware_versions and vm_effective_cores_per_socket. IPs and IDs are sensitive; do not publish output JSON.
