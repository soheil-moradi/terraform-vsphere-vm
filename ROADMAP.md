# 🗺️ vSphere Infrastructure Provisioning — Development Roadmap

> **Status:** Proposed roadmap for maintainer review. This document is a planning artifact, not an implementation commitment. No infrastructure changes are authorized by it.
>
> **Baseline:** `soheil-moradi/terraform-vsphere-vm`, `main`, reviewed commit [`7938a6c`](https://github.com/soheil-moradi/terraform-vsphere-vm/commit/7938a6c00d6345a300ef8a87a99a83834e53916d), R10 changelog baseline. GitHub Actions run [`42482397034`](https://github.com/soheil-moradi/terraform-vsphere-vm/actions/runs/42482397034) reported success. Live vCenter acceptance was not independently verified in this review.

## 🎯 Vision

Evolve the existing reusable Terraform module into an easy-to-use vSphere provisioning toolkit and, only when justified by real user needs, a secure self-service infrastructure provisioning platform. Preserve Terraform as the infrastructure execution engine and avoid replacing functioning components unnecessarily.

**Immediate priority:** Make the current Terraform workflow easy enough for a first-time system administrator to use. Do not introduce a custom CLI, web application, API, database, or additional infrastructure in the current release.

**Long-term vision:** Users request infrastructure through a consistent CLI, web interface, or API; the platform validates requests, enforces policies and permissions, coordinates reviewed plans and approved applies, and exposes reliable lifecycle and inventory information.

## 1. 📍 Current baseline

| Area | Current capability / limitation |
| --- | --- |
| Terraform | Reusable `modules/vsphere-vm` module; `for_each` fleet identity |
| Compatibility | vCenter 7 and 8 example roots; pinned vSphere providers 2.14.2 and 2.17.1 respectively |
| Placement | Atomic datacenter/cluster/host/datastore/network profiles; host-cluster membership checked |
| Networking | Static IPv4, one NIC, exact-name network resolution with Python REST helper |
| Storage | OS disk inheritance/growth, named data disks with explicit SCSI units |
| Compute | CPU topology, CPU/Memory Hot Add, memory limits |
| Credentials | Runtime sensitive/ephemeral root variables; Python resolver reads `TF_VAR_*` |
| State | Separate working directories expected; no remote backend configured in the public repository |
| Quality | Formatting, both example validations, mocked Terraform tests, Python tests in CI; full real-vCenter acceptance not established by this review |
| Usability | Manual setup, relative module paths, separate inputs and scattered operational documentation |

### Current architecture (As-Is)

```mermaid
flowchart TD
    A[Infrastructure administrator] --> E[environment.auto.tfvars]
    B[VM consumer] --> F[terraform.tfvars]
    E --> R[Terraform root: vCenter 7 or 8]
    F --> R
    C[Runtime credentials: TF_VAR_*] --> R
    R --> M[Reusable VM fleet module]
    M --> V[vSphere provider: inventory and VM clone]
    M --> X[External data source]
    X --> P[Python network resolver]
    C --> P
    P -->|Network MOID| M
    V --> VC[(vCenter / ESXi)]
    P -->|HTTPS REST| VC
```

### Current first-time user journey

```mermaid
flowchart TD
    A[Clone repository] --> B[Read README and documentation]
    B --> C[Choose vCenter 7 or 8 profile]
    C --> D[Create private deployment directory]
    D --> E[Adjust relative module source path]
    E --> F[Configure runtime credentials]
    F --> G[Configure environment.auto.tfvars]
    G --> H[Configure terraform.tfvars]
    H --> I[Check vCenter CA and connectivity]
    I --> J[Terraform init and validate]
    J --> K[Terraform plan and review]
    K --> L[Explicit approval and apply]
    L --> M[Verify VM and guest configuration]
```

The steps are technically reasonable but require too much knowledge of the repository's internal layout. The first release should improve the path, not conceal Terraform or weaken safety.

## 2. 🪜 Maturity model

This is a project-specific planning model, not an industry-standard maturity scale or a requirement to reach every level.

| Level | Name | Defining capabilities | Project position |
| --- | --- | --- | --- |
| 1 | Terraform Script | Basic resource provisioning | Foundation |
| 2 | Structured Terraform Project | Variables, outputs, structured configuration | Established |
| 3 | Reusable Terraform Module | Modularity, validation, automated tests | **Current baseline** |
| 4 | Infrastructure Provisioning Toolkit | CLI, workspace setup, preflight, safe lifecycle workflows | Next maturity target |
| 5 | Infrastructure Provisioning Platform | Self-service, API, Web UI, RBAC, approvals, policy and governance | Long-term optional target |

```mermaid
flowchart BT
    L1[Level 1 - Terraform Script] --> L2[Level 2 - Structured Terraform Project]
    L2 --> L3[Level 3 - Reusable Terraform Module - CURRENT]
    L3 --> L4[Level 4 - Infrastructure Provisioning Toolkit]
    L4 --> L5[Level 5 - Infrastructure Provisioning Platform]
    classDef current fill:#d1fae5,stroke:#15803d,color:#14532d,stroke-width:2px;
    class L3 current;
```

## 3. 🚦 Development phases

```mermaid
flowchart LR
    P1[1. User experience] --> P2[2. Provisioning toolkit]
    P2 --> P3[3. Operational reliability]
    P3 --> P4[4. Infrastructure integration]
    P4 --> P5[5. Provisioning platform]
```

| Phase | Goal | Main deliverables | Status |
| --- | --- | --- | --- |
| 1 — User Experience | Make existing Terraform usable | Quick Start, role-based docs, connection config, TLS consistency, correct setup paths | Proposed immediate scope |
| 2 — Provisioning Toolkit | Reduce manual operational steps | Optional CLI, setup wizard, workspace handling, preflight checks | Planned / not approved |
| 3 — Operational Reliability | Make team operations safer | Remote state, locking, recovery, lifecycle controls, integration tests | Planned / not approved |
| 4 — Infrastructure Integration | Connect existing ecosystem | IPAM, Packer, Ansible, secrets, inventory, monitoring | Planned / not approved |
| 5 — Provisioning Platform | Provide governed self-service | Web UI, API, RBAC, policies, approvals, audit, execution service | Planned / not approved |

Phases are sequencing guidance rather than a promise of release dates. Safety prerequisites may move earlier with explicit approval; do not defer a mandatory control merely because it appears in a later phase. Every phase must produce a demonstrable outcome before expanding scope.

## 4. 📚 Phase 1 — User Experience (current release)

### Scope

- [ ] Reorganize `README.md` around a first-VM Quick Start and links to focused guides.
- [ ] Make vCenter 7/8 profile selection explicit, with known requirements and a tested copy/setup procedure.
- [ ] Add a tracked `.env.example` containing vCenter address, username, password placeholder and TLS setting. Put a template wherever necessary for a coherent private-workspace workflow, without committing real values.
- [ ] Document loading the private `.env` into a restricted shell session; retain runtime `TF_VAR_*` and ephemeral credentials. Do not parse passwords from Terraform state or pass them in the external query.
- [ ] Unify the effective TLS setting of the Terraform provider and Python resolver. Default to verification enabled; an explicit opt-in bypass must affect both paths. Ensure legacy `environment.auto.tfvars` cannot silently override the intended connection setting without clear migration guidance.
- [ ] Document the private-workspace layout, module source path, state ownership, saved plan and apply flow, and credential reloading in a new process.
- [ ] Fix outdated descriptions of network discovery, unsupported selectors, lock files, and the copied module path.
- [ ] Provide examples for a single VM and multi-VM workloads; explain common operations and risks (resize, disk removal, key rename, destroy).
- [ ] Add targeted regression tests for TLS default/opt-in behavior and config wiring; keep existing behavior and tests intact except for the explicitly approved TLS option.

The detailed immediate-release proposal is in `PHASE-1-PROPOSAL.md`. No new service, database, orchestration layer, or external integration is required.

### Documentation information architecture

These are proposed documentation entry points; reuse and reorganize existing guides instead of creating redundant content.

| Guide | Audience | Purpose |
| --- | --- | --- |
| README / Quick Start | First-time user | First VM with minimum steps; link to the right guide |
| Administrator Guide | Infrastructure administrator | vCenter, CA, templates, placement profiles and credentials |
| User Guide | VM consumer / operator | Define, provision, update and safely remove VMs |
| Configuration Reference | All users | Every input, default, constraint and worked example |
| Architecture | Maintainers | Data flow, provider profiles, module and network resolver |
| Operations Runbook | Operators | Plans, applies, verification, state, recovery and lifecycle |
| Troubleshooting | All users | TLS, credentials, network, clone, state and common errors |
| Developer Guide | Contributors | Tests, local development, release and contribution process |
| Roadmap | Maintainers / contributors | Maturity targets, sequencing and future features |

```mermaid
flowchart TD
    R[README] --> Q[Quick Start]
    R --> A[Administrator Guide]
    R --> U[User Guide]
    R --> C[Configuration Reference]
    R --> O[Operations and Troubleshooting]
    R --> D[Architecture and Developer Guide]
    R --> F[Roadmap]
```

### Proposed first-time workflow (without custom CLI)

```mermaid
flowchart TD
    A[Clone and select profile] --> B[Prepare private workspace]
    B --> C[Copy and edit connection config]
    B --> D[Administrator prepares environment config]
    D --> E[Consumer defines VM requirements]
    C --> F[Load runtime credentials]
    E --> F
    F --> G[Terraform init and validate]
    G --> H[Plan and review]
    H --> I{Explicit apply approval?}
    I -->|No| J[Stop or revise inputs]
    I -->|Yes| K[Apply saved plan]
    K --> L[Verify VM in vCenter and guest]
```

### Acceptance criteria

- A new operator with a prepared template, approved placement, valid credentials, and reachable vCenter can reach the first successful VM in a target of 15 minutes, subject to infrastructure clone time and dependency downloads. Measure actual time; do not claim the target until observed.
- No edits to reusable module source are needed for ordinary use. Any local module-reference adjustment must be deterministic and documented (or eliminated with an explicitly approved design).
- Credentials are not committed or included in external query/result, normal output, or saved plan/state via root ephemeral variables.
- TLS verification is on by default; intentional bypass is documented and consistent across both clients.
- Existing vCenter 7 and 8 roots validate; existing mocked and Python tests plus targeted regression tests pass.
- A disposable real-vCenter test verifies the documented first-VM workflow; without it, label the release static/unit-verified only.

## 5. 🛠️ Phase 2 — Infrastructure Provisioning Toolkit

### Optional CLI / setup wizard

Proposed name: `vmctl` (working name, not a finalized product name). Keep the direct Terraform workflow available. The CLI should be a thin, transparent orchestration layer, not an alternative state engine.

```bash
./vmctl init
./vmctl validate
./vmctl plan
./vmctl apply
./vmctl status
```

Illustrative interaction — not implemented:

```text
$ ./vmctl init

  vSphere Provisioning Toolkit
  Select vCenter version:
    1. vCenter 7
    2. vCenter 8
  Selection: 2
  Environment name: production
  Project name: database

  ✓ Provider profile selected
  ✓ Workspace created
  ✓ Configuration generated
  ✓ Module source configured

  Next: edit configuration, validate, plan and review.
```

- [ ] Define command contracts and safe, idempotent workspace initialization; never overwrite existing files without explicit approval.
- [ ] Create a setup wizard for interactive usage and non-interactive flags suitable for CI.
- [ ] Keep project/environment boundaries, module version and provider lock files visible.
- [ ] Add structured output, actionable errors, predictable exit codes and logs without secrets.
- [ ] Implement read-only preflight checks; separate pass, fail and unknown results. Do not claim a check passed when access or data is missing.
- [ ] Apply only explicitly approved reviewed plans; no hidden apply, destroy, OS package installation, network changes or security changes.

### Preflight concept

| Check | Illustrative result | Notes |
| --- | --- | --- |
| vCenter API connectivity | PASS | Check actual endpoint |
| TLS certificate | PASS | Explicit bypass is a warning, not certificate validation success |
| Credential validation | PASS | Do not log credentials |
| Cluster / ESXi compatibility | PASS | Verify actual target, including template hardware |
| Datastore accessibility | PASS | Host mount/access information |
| Available datastore capacity | PASS | Consider thin provisioning and concurrent workloads |
| Template compatibility | PASS | Hardware, NIC and disk contract, guest customization |
| Network accessibility | PASS | Verify host/network association |
| Static IP availability | FAIL | Requires authoritative IPAM/reservation for reliable assertion |
| Existing VM name conflict | PASS | Define proper inventory scope |

Illustrative outcome: `Provisioning blocked: IP conflict`. This is mock data, not a report from an actual environment.

```mermaid
flowchart TD
    A[Provisioning request] --> B[Validate schema]
    B --> C[Read-only infrastructure preflight]
    C --> D{Required checks pass?}
    D -->|No or unknown| E[Explain blocker; stop]
    D -->|Yes| F[Generate Terraform plan]
    F --> G{Plan approved?}
    G -->|No| E
    G -->|Yes| H[Apply approved plan]
```

### Acceptance gate

A new user can initialize and plan one VM without understanding module paths, and an operator can reproduce the same workflow non-interactively. No unauthorized side effects; failure paths are tested. Existing Terraform-only workflows remain usable.

## 6. 🔒 Phase 3 — Operational Reliability

- [ ] Define workspace/state ownership and environment boundaries; choose an approved remote backend with encryption, access control, locking, backups and tested recovery.
- [ ] Separate execution from approval; review replacement/destruction before any apply. Define last-VM removal behavior and resource identity migration.
- [ ] Handle stale plans, failed or partial applies, concurrent operations, state drift, import and recovery. Do not implement automatic rollback by deleting resources.
- [ ] Improve input validation (network/gateway consistency, strict unknown-field handling where useful, error messages), host/datastore/network compatibility, and capacity checks as supported by actual data.
- [ ] Add plan policy controls for destructive actions and sensitive changes; select the mechanism only after requirements are clear.
- [ ] Run mocked tests against both pinned provider profiles; add disposable-vCenter integration tests for create, resize, hot add, disk lifecycle, guest networking, update and explicit destroy.
- [ ] Define CI/CD workflow for private company deployments separately from the public module, including protected runners/secrets and restricted plan artifacts.

**Acceptance gate:** Demonstrate create/update/delete on a disposable lab with explicit approvals, recover state from backup, prove conflicting executions cannot mutate the same state simultaneously, and verify recovery from a failed apply.

## 7. 🔗 Phase 4 — Infrastructure Integration

| Integration | Purpose | Boundary |
| --- | --- | --- |
| NetBox / IPAM | Allocate and reserve unique addresses; track ownership | Use an authoritative source; ping is not proof of availability |
| Packer | Versioned golden images and template provenance | Separate image lifecycle; no implicit replacement of existing VMs |
| Ansible | Guest configuration, partitions/filesystems, application bootstrap | Separate post-provision workflow; no unapproved guest changes |
| Vault / approved secret manager | Runtime credential delivery and rotation | Never expose secrets in plan, logs, API results or Git |
| Inventory / CMDB | Resource ownership, relationships, reconciliation | Terraform state, vCenter and CMDB have distinct authorities |
| Monitoring | Health, provisioning events and alerts | Use approved observability systems; redact sensitive data |

- [ ] Evaluate existing tools before creating new components; integrate `packer-vsphere-golden-images` and existing Ansible projects only with separately approved scope.
- [ ] Define reservation and compensation behavior when an IPAM operation or provisioning fails.
- [ ] Build read-only inventory/reconciliation first; adopt resources through an explicit import process, not automatic state mutation.
- [ ] Evaluate multi-NIC, DHCP, shared datastore/DRS placement, broader OS catalog and multiple vCenter support based on requirements, not simply because they are absent today.

### Inventory concept (illustrative data)

| Virtual machines | Projects | vCenters |
| ---: | ---: | ---: |
| 24 | 6 | 2 |

| VM | Project | Status |
| --- | --- | --- |
| db-01 | Database | Managed |
| db-02 | Database | Managed |
| web-01 | Application | Drift |
| mon-01 | Monitoring | Managed |
| lb-01 | Network | Unmanaged |

Statuses require defined reconciliation rules, freshness indicators and an unknown state when sources are unavailable. A VM seen in vCenter is not automatically owned by this platform.

**Acceptance gate:** Demonstrate one approved end-to-end integration chain for a disposable VM (for example, IP reservation → provisioning → guest configuration → inventory), including failure and retry behavior.

## 8. 🏗️ Phase 5 — Infrastructure Provisioning Platform

This phase requires actual organizational/self-service demand and separate architecture approval. Do not build a bespoke platform if an existing approved orchestration product satisfies the needs.

### Future architecture (To-Be, conceptual)

```mermaid
flowchart TD
    CLI[CLI] --> API[Provisioning API]
    WEB[Web UI] --> API
    EXT[External API clients] --> API
    API --> AUTH[Authentication / RBAC / project scope]
    AUTH --> ORCH[Orchestration and request lifecycle]
    ORCH --> POL[Policy and approval workflow]
    POL --> EXEC[Isolated execution workers]
    ORCH --> DB[(Request metadata / audit history)]
    ORCH --> INV[Inventory / reconciliation]
    EXEC --> TF[Terraform engine]
    TF --> STATE[(Secured remote state)]
    TF --> VC[vCenter / ESXi]
    EXEC --> IPAM[NetBox / IPAM]
    EXEC --> SEC[Vault / secret manager]
    EXEC --> ANS[Ansible]
    PK[Packer / golden images] --> VC
    VC --> INV
    INV --> CMDB[CMDB / monitoring]
    ORCH --> OBS[Operational logs / metrics]
```

The diagram is illustrative: implementation language, API framework, database, queue, identity provider, state backend and deployment topology are intentionally undecided. Packer, Ansible and IPAM are integrations, not mandatory replacements for existing tooling.

### A. Self-service request model

Example conceptual YAML (not supported by current module, not an approved replacement for HCL):

```yaml
project: monitoring
environment: production
virtual_machines:
  - name: monitoring-01
    os: ubuntu-2404
    cpu: 4
    memory_mb: 8192
    os_disk_size_gb: 80
    placement_profile: general
```

A real request must provide networking directly or via an approved IPAM policy. The service validates input, resolves the approved environment, generates deterministic Terraform input, and creates a reviewed plan. Terraform remains the executor.

### B. Web UI and API

- [ ] User-facing VM request form with allowed OS/placement, sizing, validation and understandable status.
- [ ] Project/environment views, inventory, job progress, sanitized plan summaries, approvals and change history.
- [ ] Versioned API for create request, validate/plan, approve, execute, status and explicitly authorized lifecycle actions; authentication and authorization on every request.
- [ ] Idempotency, asynchronous job state, cancellation semantics, pagination, API rate limits and safe error responses.
- [ ] Keep backend API as the common contract for CLI, Web UI and external clients.

### C. RBAC and governance

Illustrative role model (not a finalized access policy):

| Role | Example capability |
| --- | --- |
| Platform administrator | Manage approved platform configuration and integrations |
| Infrastructure administrator | Maintain environment catalogs and approved placements |
| Project requester | Submit and view scoped requests |
| Approver | Review and approve scoped plans; separation of duties where required |
| Operator / executor | Execute approved scoped operations through controlled workers |
| Auditor / viewer | Read authorized inventory and audit history |

- [ ] Scope access by project/environment, deny by default, and enforce RBAC server-side rather than in the UI alone.
- [ ] Define approval separation, audit retention, sensitive information redaction and emergency access.
- [ ] Bind approvals to a specific reviewed plan/request revision and require a new approval if it changes.

### D. Policy engine

Conceptual policy example — not an implemented policy format:

```yaml
policies:
  development:
    max_cpu: 8
    max_memory_mb: 16384
    max_disk_gb: 200
    allowed_profiles:
      - development
  production:
    approval_required: true
    allowed_profiles:
      - production
      - database
```

Policy must define scope, units, aggregate quotas and disk semantics, enforce allowed templates/placement, protect destructive actions and fail safely when required policy evaluation is unavailable.

### E. Request lifecycle and execution

```mermaid
flowchart TD
    A[Submitted] --> B[Validated and preflight checked]
    B --> C[Plan generated]
    C --> D[Awaiting approval]
    D -->|Approved| E[Queued]
    D -->|Rejected| X[Rejected]
    E --> F[Applying in isolated worker]
    F -->|Success| G[Verifying]
    G -->|Pass| H[Completed]
    B -->|Failed| Y[Failed / needs review]
    F -->|Failed or partial| Y
    G -->|Failed| Y
    Y --> Z[Reconcile state and decide next action]
    Z -->|New reviewed request| A
```

No blind retry or automatic destroy after partial failure. Use explicit reconciliation, idempotency and state locking. Protect remote state, plans and credentials independently of application metadata.

**Acceptance gate:** Demonstrate a scoped requester submitting a VM request without direct vCenter credentials, a distinct approver reviewing a plan, isolated authorized execution, verified VM delivery, and an auditable history. Prove negative RBAC, cross-project isolation and unauthorized apply/destroy denial with tests.

## 9. 🧭 Engineering principles and scope controls

| Principle | Proposed decision |
| --- | --- |
| IaC execution | Keep Terraform and preserve the existing reusable module |
| Interface | CLI-first evolution; direct Terraform always available |
| UI/API | Future phase only; based on demonstrated demand |
| Database / job workers | No new service in current phase; choose in future design |
| Compatibility | Maintain existing VM keys, state addresses, disk identity and provider profiles unless a migration is explicitly approved |
| Security | Verified TLS by default, runtime secrets, least privilege, explicit approvals and sensitive artifact handling |
| Public repository | English docs, generic examples, no company inventory, credentials, IPs, state or internal logs |
| Company deployment | Private configuration, policies and CI/CD kept separate |
| Execution | Never apply, destroy, change infrastructure, or expand task scope without explicit authorization |
| Delivery | Demonstrate a smallest end-to-end workflow before adding new features |

## 10. ✅ Tracking and release discipline

Use GitHub milestones or issues only when the maintainer approves creating them. Each approved item should identify affected files, acceptance criteria, test evidence, risks, compatibility impact and rollback. Track status distinctly: **Proposed → Approved → Implemented → Unit-tested → Integration-tested → End-to-end verified**. Do not label a phase complete on the basis of code volume or mock tests alone.

Known backlog items include state safety, IP conflicts, host-local datastore and network checks, empty fleet handling, configuration strictness, duplicate validation, resolver session efficiency and documentation drift. Priorities are risk- and environment-dependent; this list does not authorize implementation. No calendar deadlines, mandatory integrations or architectural technology choices have been assumed.
