# Current architecture

```mermaid
flowchart TD
    A[Administrator] --> E[environment.auto.tfvars]
    U[VM consumer] --> W[terraform.tfvars]
    O[Authorized operator] --> C[Private .env or runtime secret manager]
    E --> R[Selected Terraform root]
    W --> R
    C --> R
    C --> P[Python resolver]
    R --> M[Reusable VM fleet module]
    R --> V[vSphere provider]
    M --> X[External data source]
    X -->|Names and effective TLS flag only| P
    P -->|Network MOID| M
    M --> V
    V --> VC[(vCenter)]
    P -->|REST HTTPS| VC
```

Both root examples use the same child module and pin their own provider versions. The child selects atomic placement tuples, discovers only used inventory, checks host/cluster membership and template structure, then clones and customizes VMs. Map keys preserve VM identity.

The root resolves the TLS setting using normal Terraform precedence and passes the same effective boolean to the provider and child. The external query includes network name, datacenter name and TLS flag only. Credentials come from the process environment and remain outside query/result metadata. State and plan may still contain other sensitive attributes.

There is no central backend, service, web application, API, policy engine or RBAC layer. See [roadmap](../ROADMAP.md) for proposed future capabilities; [configuration model](configuration-model.md) for details.
