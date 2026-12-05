# Security, repository boundaries, credentials, and Terraform state

This repository is intended for public GitHub use and must contain generic examples only.

## Never commit

- vCenter usernames, passwords, tokens, or private keys;
- real vCenter FQDNs/IPs, internal DNS zones, or internal IP ranges;
- company datacenter, cluster, host, datastore, port-group, folder, or template names;
- `terraform.tfvars`, `.env` files, state files, saved plan files, `.terraform/` caches, provider binaries;
- logs or screenshots that disclose private inventory information.

## vCenter credentials

Both example profiles declare `vsphere_user`, `vsphere_password`, and `vsphere_server` as:

- `sensitive = true`: redact the values from normal Terraform CLI output.
- `ephemeral = true`: make values available at runtime without persisting them in plan or state files.

Terraform supports ephemeral variables in provider configuration starting with Terraform 1.10. The project currently requires Terraform 1.16.7 or later, so the feature is available in the supported CLI range.

Supply values at runtime using `TF_VAR_vsphere_user`, `TF_VAR_vsphere_password`, and `TF_VAR_vsphere_server`, or retrieve them from an approved secret manager. For production prefer a secret manager or interactive prompt. For trusted local use, the optional private .env file is plaintext and must be mode 0600 in a private directory. Load it only as trusted Bash syntax in a subshell using the [Quick Start](quick-start.md). Never commit it, source an untrusted file, use command-line `-var` credentials, shell history, shell profiles or shell tracing. Do not override connection credentials in tfvars because the resolver reads them from the process environment.

Example:

```bash
(
  set +x
  umask 077

  read -r -p "vCenter username: " TF_VAR_vsphere_user
  read -r -s -p "vCenter password: " TF_VAR_vsphere_password
  printf '\n'
  read -r -p "vCenter server: " TF_VAR_vsphere_server

  export TF_VAR_vsphere_user TF_VAR_vsphere_password TF_VAR_vsphere_server
  terraform plan -input=false
)
```

Ephemeral variables prevent Terraform from writing those variable values into saved plan and state files. They do not protect credentials from a compromised workstation, root access, same-user process inspection, shell tracing, memory inspection, or provider/debug logs. Do not enable `TF_LOG` or trace logging during routine operations. A separate Terraform process for `apply` must receive credentials again.

## State and saved plans

Ephemeral provider credentials do not make the entire Terraform state or plan non-sensitive. Resource attributes, inventory names, IP addresses, guest customization data, and other values may still be sensitive.

- Keep each environment in its own working directory and state.
- Keep local state and saved plan files outside the public repository.
- Use a secured remote backend with encryption, access controls, backups, and locking for team workflows.
- Restrict access to state and plan artifacts; do not publish them as unrestricted CI artifacts.

## TLS

TLS certificate validation is enabled by default in both the vSphere provider and REST resolver. Trust the vCenter CA certificate on the runner; Python can also use SSL_CERT_FILE. Explicit allow_unverified_ssl=true disables peer authentication in both clients and may expose credentials/API traffic to a man-in-the-middle. Use only in an authorized environment. The effective root Terraform boolean is forwarded as a non-secret string in the external query; Python does not independently read the environment flag. Existing .auto.tfvars and CLI overrides take precedence over TF_VAR_allow_unverified_ssl. Remove legacy TLS assignments only if .env should own the setting. Old private root module blocks must forward the variable; see [upgrade instructions](quick-start.md#existing-deployments). Re-plan after TLS or target changes; saved plans retain the non-ephemeral TLS setting. No automatic CA or OS security changes are performed.

## CI/CD

For a future GitLab deployment, inject credentials from protected CI/CD variables or an approved secret manager. Restrict protected variables to protected branches/tags and trusted runners. Masking/hidden settings reduce accidental disclosure but do not replace runner isolation, access control, or safe logging practices.


## Environment and workload configuration files

`environment.auto.tfvars` contains real vCenter inventory names and is private administrator-owned configuration. `terraform.tfvars` contains workload inputs and may also contain internal IP addresses and hostnames. Both are ignored by `.gitignore`; commit only the generic `.example` files. Never copy real values into public examples or CI logs.
