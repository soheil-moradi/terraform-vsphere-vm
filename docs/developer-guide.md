# Developer guide

Keep changes narrowly scoped, preserve stable VM resource addresses and provider pins, and document compatibility. See [contributing](../CONTRIBUTING.md) and [release process](release-process.md).

From a clean source checkout with no real configuration:

```bash
terraform fmt -check -recursive
python3 -m unittest discover -s modules/vsphere-vm/scripts/tests -v
terraform -chdir=modules/vsphere-vm init -backend=false -input=false -lockfile=readonly
terraform -chdir=modules/vsphere-vm test -no-color
terraform -chdir=examples/vcenter-7 init -backend=false -input=false -lockfile=readonly
terraform -chdir=examples/vcenter-7 validate -no-color
terraform -chdir=examples/vcenter-8 init -backend=false -input=false -lockfile=readonly
terraform -chdir=examples/vcenter-8 validate -no-color
```

The module tests mock both providers; Python tests mock network calls. CI validates both roots but module tests use the module lock-file provider version. CI does not run a live apply. Do not supply real credentials to these tests. Real integration and guest verification require a separately approved disposable lab.

TLS regressions cover default verification, explicit bypass, malformed input, same context for session/list/cleanup and contradictory environment flags. Terraform tests verify that only non-secret query fields are sent and explicit TLS opt-in reaches the resolver. Root-to-module wiring is explicit in both main.tf files.
