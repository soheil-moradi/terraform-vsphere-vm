# Security policy

Do not report or commit credentials, vCenter URLs, internal DNS names, private IP
ranges, Terraform state, saved plans, or real inventory values in a public issue.

For a suspected secret exposure, remove access to the affected credential first,
then contact the repository owner privately through GitHub with the affected path
and commit. Do not paste the secret into the report.

The public examples intentionally use documentation-only inventory names and IP
addresses. Runtime credentials must come from an approved secret mechanism such
as environment variables or a secret manager.
