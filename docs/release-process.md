# Release process

Releases are manual and source-only. This repository does not run infrastructure
operations from GitHub Actions.

## Before a release

1. Update `CHANGELOG.md` with user-visible behavior and compatibility notes.
2. Run `terraform fmt -check -recursive`.
3. Run the Python resolver tests.
4. Run `terraform test -no-color` from `modules/vsphere-vm`.
5. Run `terraform validate` for both root examples.
6. Review the repository for credentials, state, plans, real inventory values,
   provider binaries, and generated caches.
7. Confirm both example lock files are intentional and current.

## Versioning

Use semantic version tags such as `v2.0.0`. Keep provider versions and Terraform
CLI constraints explicit in the code. A breaking input or state-identity change
requires a major version and a migration guide. Backward-compatible capability
additions use a minor version; fixes and documentation updates use a patch version.

## Publishing

Create the tag only after the checks pass and the release notes are ready. Do not
include private environment directories or saved plans in the release archive.
Consumers should reference a release tag or a reviewed commit, not an unpinned
default branch.
