# Troubleshooting

## Provider initialization

If `terraform init` cannot reach the registry, check DNS, proxy, firewall, and
the provider cache on the runner. Do not fabricate lock-file checksums. Retry
with the same pinned versions after restoring registry access.


### Registry access through an approved SOCKS5 proxy

If initialization reports `Invalid provider registry host` for
`registry.terraform.io`, the registry discovery response may be blocked or
modified by the network. This happens before vCenter provisioning; it does
not by itself indicate a provider or VM configuration error.

On a Bash/Linux runner with an approved SOCKS5 proxy, replace the example
hostname and port below with your own proxy address. These are placeholders,
not project defaults. First check discovery:

```bash
curl -fsSL \
  --proxy socks5h://proxy.example.com:1080 \
  --noproxy "" \
  --max-time 30 \
  https://registry.terraform.io/.well-known/terraform.json
```

Expect valid JSON containing a `providers.v1` service entry, not an HTML
block page, login page, or proxy error. The `socks5h` scheme lets the proxy
resolve destination names. A working discovery endpoint alone does not
guarantee access to provider release downloads.

For a new **local-state** deployment, run initialization in a temporary
subshell so the proxy settings are not left exported:

```bash
(
  export HTTP_PROXY="socks5h://proxy.example.com:1080"
  export HTTPS_PROXY="$HTTP_PROXY"
  export http_proxy="$HTTP_PROXY"
  export https_proxy="$HTTPS_PROXY"
  unset NO_PROXY no_proxy
  terraform init -input=false -lockfile=readonly
)
```

Do not load vCenter credentials for this provider-installation step. Keep
the pinned provider versions and lock file; do not disable registry TLS
verification or use untrusted provider binaries to work around network errors.
Use only a network path approved by your organization.

After initialization, load your private vCenter credentials and run
`terraform validate` and `terraform plan` as in [Quick Start](quick-start.md).
The temporary proxy exports above will not carry over into those commands.
If your parent shell already has proxy settings, ensure the internal vCenter
hostname/IP is excluded with the appropriate `NO_PROXY` and `no_proxy`
settings, or use an approved direct connection. For existing deployments
with remote state, preserve the approved backend configuration and its
network route; do not blindly proxy backend traffic.

If initialization still fails, check proxy connectivity, DNS, registry TLS
trust, access to provider release hosts, and any approved Terraform CLI
provider mirror configuration. An approved provider mirror is an alternative
for restricted environments; see [Terraform CLI configuration](https://developer.hashicorp.com/terraform/cli/config/config-file).
No system-wide proxy, firewall, certificate, or Terraform CLI configuration
changes are required by this example.

See also [Terraform service discovery](https://developer.hashicorp.com/terraform/internals/remote-service-discovery).

## Network resolver failures

- **Missing runtime credentials:** export `TF_VAR_vsphere_user`,
  `TF_VAR_vsphere_password`, and `TF_VAR_vsphere_server` for the Terraform process.
- **TLS error:** trust the vCenter CA for both clients; Python also supports SSL_CERT_FILE. Verification defaults to enabled. If an authorized lab uses explicit bypass, check legacy tfvars overrides and confirm the private root forwards allow_unverified_ssl to the child. Do not disable verification merely to silence an unexplained certificate error.
- **.env not loaded:** Terraform does not auto-source .env; use the subshell in [Quick Start](quick-start.md). Do not print passwords or enable tracing.
- **Unreadable module directory:** check the private root's relative module source path against the actual checkout location.
- **No network match:** check the exact display name and Datacenter scope.
- **Ambiguous match:** rename the duplicate network objects so one exact name
  resolves safely.
- **HTTP 403:** grant the account read permission on the Datacenter and network
  inventory parents.

## Template and placement failures

- A template with more than one OS disk or NIC fails the module preconditions.
- A requested OS disk smaller than the source disk is rejected; vSphere cannot
  shrink an existing VMDK.
- A host/cluster mismatch means the selected host is not in the configured cluster.
- The provider cannot prove local datastore mount membership at plan time; verify
  every host/datastore pairing manually in vCenter.

## Guest customization failures

Confirm VMware Tools is installed and running, the source template supports Linux
guest customization, and the guest has one NIC. Check the customization timeout
and inspect the guest's installer and cloud-init logs. Do not let a retained
cloud-init network configuration overwrite the vSphere customization policy.

## Hot Add failures

Check [CPU and Memory Hot Add](hot-add.md). The guest OS and virtual hardware must
support the feature, at least one apply is required before use, and changing the
Hot Add flags can require a reboot. Memory Hot Add also needs a sufficient
`memory_limit_mb` ceiling.
