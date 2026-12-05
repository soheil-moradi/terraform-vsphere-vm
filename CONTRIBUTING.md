# Contributing

This is a generic public Terraform module. Contributions must remain free of
company inventory values, credentials, private IP ranges, state files, plans,
and provider binaries.

## Local checks

```bash
terraform fmt -check -recursive
python3 -m unittest discover -s modules/vsphere-vm/scripts/tests -v
cd modules/vsphere-vm
terraform init -backend=false -input=false
terraform test -no-color
cd ../../
terraform -chdir=examples/vcenter-7 init -backend=false -input=false -lockfile=readonly
terraform -chdir=examples/vcenter-7 validate -no-color
terraform -chdir=examples/vcenter-8 init -backend=false -input=false -lockfile=readonly
terraform -chdir=examples/vcenter-8 validate -no-color
```

Run tests with mocked providers only. Never point the public examples at a real
environment or include real `terraform.tfvars`, state, or plan files in a pull
request.

## Change guidance

- Preserve the template contract and stable Terraform map keys.
- Add a focused regression test for behavior changes.
- Update the relevant documentation and `CHANGELOG.md`.
- Keep lifecycle operations manual; do not add automatic apply or destroy jobs.
- Add comments for provider quirks, invariants, and safety boundaries rather than
  narrating obvious HCL expressions.
