# OpenTofu multi-cloud platform template

A ready-to-use [OpenTofu](https://opentofu.org) template that stands up everything an application needs - **network, VMs, load balancer, Kubernetes, and optionally a managed PostgreSQL and a container registry** - on **AWS, Azure, GCP and Tencent Cloud**, for four environments: **dev, sit, uat, prod**.

One configuration drives every cloud. Which clouds exist in an environment is decided by OpenTofu `for_each` over a `clouds` map in that environment's `terraform.tfvars`:

```hcl
clouds = {
  aws          = { region = "ap-southeast-1", network_cidr = "10.10.0.0/16" }
  tencentcloud = { region = "ap-bangkok",     network_cidr = "10.13.0.0/16" }
}
```

Add a key and `tofu apply` builds a full stack in that cloud; remove it and the stack is destroyed.

> **Cost safety:** everything in [TESTPLAN.md](TESTPLAN.md) Tiers 0-2 is free and needs no cloud account for Tiers 0-1. `make check` runs 41 mocked tests across all four clouds with **no credentials and no API calls**. Only `tofu apply` costs money; see [Cost & safety](#cost--safety).

---

## Contents

- [Quick start](#quick-start)
- [Architecture](#architecture)
  - [How multi-cloud `for_each` works](#how-multi-cloud-for_each-works)
  - [What one cloud stack creates](#what-one-cloud-stack-creates)
  - [Environments](#environments)
- [Repository layout](#repository-layout)
- [Configuration reference](#configuration-reference)
- [Common tasks](#common-tasks)
- [Cost & safety](#cost--safety)
- [Testing](#testing)
- [Before production](#before-production)
- [Versions](#versions)

---

## Quick start

```bash
# 0. tools (macOS) - see TESTPLAN.md step 0 for details
brew install opentofu jq

# 1. FREE: format, drift guards, validate and 41 mocked tests. No credentials needed.
make check

# 2. FREE (read-only API calls): real plan for dev + billable-resource report
#    -> log in to the cloud first, put your IP in envs/dev/terraform.tfvars (admin_cidrs)
make plan ENV=dev

# 3. COSTS MONEY: apply, smoke-test, destroy
make apply   ENV=dev     # asks you to type "dev" after showing what is billable
make smoke   ENV=dev     # curls every load balancer until the hello page answers
make destroy ENV=dev
```

Run `make help` for every target. `[FREE]` targets never create resources.

**Step-by-step per cloud** (profile setup -> provision -> destroy -> verify nothing is left): [docs/runbooks](docs/runbooks/README.md) - [AWS](docs/runbooks/aws.md) · [Azure](docs/runbooks/azure.md) · [GCP](docs/runbooks/gcp.md) · [Tencent Cloud](docs/runbooks/tencentcloud.md).

---

## Architecture

### How multi-cloud `for_each` works

```mermaid
flowchart LR
  tfvars["envs/dev/terraform.tfvars<br/>clouds · features · admin_cidrs"]
  root["envs/dev/main.tf<br/>env = folder name"]
  platform["modules/platform<br/>validate · profile · derive<br/>(no providers)"]
  prov["provider × for_each<br/>clouds DECLARED<br/>alias by_cloud"]
  mods["module × for_each<br/>clouds ENABLED"]

  subgraph aws_acct ["AWS · ap-southeast-1"]
    aws_stack["modules/aws/stack<br/>VPC 10.10.0.0/16"]
  end
  subgraph tc_acct ["Tencent Cloud · ap-bangkok"]
    tc_stack["modules/tencentcloud/stack<br/>VPC 10.13.0.0/16"]
  end
  subgraph az_sub ["Azure · southeastasia"]
    az_stack["modules/azure/stack<br/>VNet 10.11.0.0/16"]
  end
  subgraph gcp_proj ["GCP · asia-southeast1"]
    gcp_stack["modules/gcp/stack<br/>VPC 10.12.0.0/16"]
  end

  tfvars --> root --> platform
  root --> prov
  platform -->|"stacks map"| mods
  prov -.->|"credentials per cloud"| mods
  mods --> aws_stack
  mods --> tc_stack
  mods --> az_stack
  mods --> gcp_stack
  aws_stack -.-|"NOT created: VPN / CCN / TGW<br/>(CIDRs never overlap, so it can be added)"| tc_stack

  class tfvars,root,platform,prov,mods edge
  class aws_stack aws
  class tc_stack tencent
  class az_stack azure
  class gcp_stack gcp
  %% ---- Freshket theme (+ azure/gcp for this template) ----
  classDef aws     fill:#FFF3E0,stroke:#E65100,color:#3E2723
  classDef tencent fill:#E3F2FD,stroke:#0D47A1,color:#0D1B2A
  classDef azure   fill:#E0F7FA,stroke:#006064,color:#002B30
  classDef gcp     fill:#FCE4EC,stroke:#AD1457,color:#3A0A1F
  classDef data    fill:#ECEFF1,stroke:#37474F,color:#102027
  classDef edge    fill:#FFFFFF,stroke:#616161,color:#212121
  classDef prod    stroke:#B71C1C,stroke-width:3px
  classDef wa      fill:#FFFDE7,stroke:#F9A825,color:#4E342E,stroke-dasharray:6 3
%% source: envs/dev/main.tf + modules/platform/main.tf in this repo, 2026-11-15, by Claude for iyu
```
*Source: `envs/dev/main.tf`, `modules/platform/main.tf` (2026-11-15). The template creates no link between clouds; the CIDR plan keeps them non-overlapping so a VPN/CCN/TGW can be added later.*

Each `envs/<env>/main.tf` uses **two levels of `for_each`**:

| Level | Iterates over | Why |
| --- | --- | --- |
| `provider "<cloud>" { alias = "by_cloud", for_each = ... }` | clouds **declared** in `clouds` | A cloud that is not declared gets **no provider instance**, so it never asks for credentials. An AWS-only env needs only AWS credentials. (Provider `for_each` is an OpenTofu >= 1.9 feature.) |
| `module "<cloud>" { for_each = ... }` | clouds **enabled** (`enabled = true`, the default) | Creates the resources. A declared-but-disabled cloud keeps its provider alive so its resources can still be destroyed cleanly. |

`modules/platform` has **no providers at all**: it validates the inputs, picks the environment profile and derives, per enabled cloud, the name (`dojo-dev-aws`), zones, effective features, tags and VM first-boot script. That map is what the module `for_each` iterates over.

All four cloud stacks share **one input/output interface** (`modules/_interface/variables.tf`, copied into each `modules/<cloud>/stack/`), which is what makes them interchangeable.

### What one cloud stack creates

```mermaid
flowchart LR
  users(["Internet clients<br/>lb_allowed_cidrs"])
  admins(["Admins / CI<br/>admin_cidrs"])

  subgraph vpc ["One cloud stack · one environment (e.g. DEV)"]
    subgraph pub ["public subnets · index 0-3"]
      lb["Load balancer<br/>HTTP :80"]
    end
    subgraph priv ["private subnets · index 4-7"]
      vm["VMs × vm_count<br/>Ubuntu 24.04 + nginx :app_port"]
      k8s["Kubernetes<br/>managed control plane<br/>+ autoscaling node pool"]
    end
    subgraph dbnet ["database subnets · index 8-11"]
      db[("PostgreSQL 16<br/>private endpoint :5432")]
    end
    reg["Container registry<br/>private repos"]
    nat["NAT gateway<br/>(public subnet) egress only"]
  end
  internet(["Internet<br/>apt · images"])

  users -->|"HTTP 80"| lb -->|"app_port · health check /"| vm
  vm -->|":5432"| db
  vm --> nat
  admins -->|"HTTPS 443 · API allowlist"| k8s
  k8s -->|":5432"| db
  k8s -->|"image pull"| reg
  k8s --> nat
  nat --> internet

  class users,admins,internet edge
  class lb,nat,vm,k8s,reg edge
  class db data
  %% ---- Freshket theme (+ azure/gcp for this template) ----
  classDef aws     fill:#FFF3E0,stroke:#E65100,color:#3E2723
  classDef tencent fill:#E3F2FD,stroke:#0D47A1,color:#0D1B2A
  classDef azure   fill:#E0F7FA,stroke:#006064,color:#002B30
  classDef gcp     fill:#FCE4EC,stroke:#AD1457,color:#3A0A1F
  classDef data    fill:#ECEFF1,stroke:#37474F,color:#102027
  classDef edge    fill:#FFFFFF,stroke:#616161,color:#212121
  classDef prod    stroke:#B71C1C,stroke-width:3px
  classDef wa      fill:#FFFDE7,stroke:#F9A825,color:#4E342E,stroke-dasharray:6 3
%% source: modules/<cloud>/{network,compute,loadbalancer,kubernetes,database,registry} in this repo, 2026-11-15, by Claude for iyu
```
*Source: `modules/<cloud>/{network,compute,loadbalancer,kubernetes,database,registry}` (2026-11-15). Subnet indexes are `/20` blocks of the `/16` network CIDR.*

Every block can be switched off with `features` (globally or per cloud). How the same concept maps to each cloud:

| Building block | AWS | Azure | GCP | Tencent Cloud |
| --- | --- | --- | --- | --- |
| Network | VPC, 3 subnet tiers per AZ, IGW, route tables | Resource group, VNet, 4 subnets (public, private, aks, database) | Custom VPC, 1 regional subnet + pods/services ranges | VPC, 3 subnet tiers per zone, route table |
| Egress (`nat_gateway`) | NAT gateway (1, or 1 per AZ in prod) + EIP | NAT gateway + public IP | Cloud Router + Cloud NAT | Standard NAT gateway + EIP |
| VMs (`compute`) | EC2 Ubuntu 24.04, IMDSv2, SSM access, encrypted gp3 | Linux VM Ubuntu 24.04, NSG, SSH key | Compute Engine Ubuntu 24.04, shielded VM, OS Login + IAP | CVM Ubuntu 24.04 (pay-as-you-go) |
| Load balancer (`load_balancer`) | ALB HTTP :80 -> target group | Standard LB TCP :80 + HTTP probe | Global external Application LB HTTP :80 | CLB TCP :80 + HTTP health check |
| Kubernetes (`kubernetes`) | EKS (access entries) + managed node group | AKS (Azure CNI overlay, workload identity) | GKE Standard, private nodes, Workload Identity | TKE managed cluster (GR) + node pool |
| Database (`database`, off by default) | RDS PostgreSQL 16, password in Secrets Manager | PostgreSQL Flexible Server (VNet-injected) | Cloud SQL PostgreSQL 16, private IP only | TencentDB for PostgreSQL 16 |
| Registry (`registry`, off by default) | ECR (immutable tags, scan on push) | ACR + AcrPull for AKS | Artifact Registry (Docker, cleanup policy) | TCR Enterprise + namespace + VPC attachment |
| Admin access | SSM Session Manager (no SSH) | SSH key (generated if not given) | `gcloud compute ssh --tunnel-through-iap` | Tencent console / key pair |

T-shirt sizes (`small`/`medium`/`large`) are translated to SKUs inside each stack (`local.vm_types`, `node_types`, `db_types`) and can be overridden per cloud with `clouds.<name>.instance_types`.

### Environments

```mermaid
flowchart LR
  dev["DEV<br/>small · 1 VM · spot nodes 1-2<br/>single NAT · no locks"]
  sit["SIT<br/>small · 1 VM · spot nodes 1-3<br/>backups 3d"]
  uat["UAT<br/>medium · 2 VMs · nodes 2-4<br/>prod-like sizes, no HA"]
  prod["PROD<br/>large nodes 3-6 · 3 AZs<br/>HA NAT/DB/control plane<br/>deletion protection ON"]

  dev -->|"same code, folder = env"| sit --> uat -->|"ALLOW_PROD=yes"| prod

  class dev,sit,uat edge
  class prod edge
  class prod prod
  %% ---- Freshket theme (+ azure/gcp for this template) ----
  classDef aws     fill:#FFF3E0,stroke:#E65100,color:#3E2723
  classDef tencent fill:#E3F2FD,stroke:#0D47A1,color:#0D1B2A
  classDef azure   fill:#E0F7FA,stroke:#006064,color:#002B30
  classDef gcp     fill:#FCE4EC,stroke:#AD1457,color:#3A0A1F
  classDef data    fill:#ECEFF1,stroke:#37474F,color:#102027
  classDef edge    fill:#FFFFFF,stroke:#616161,color:#212121
  classDef prod    stroke:#B71C1C,stroke-width:3px
  classDef wa      fill:#FFFDE7,stroke:#F9A825,color:#4E342E,stroke-dasharray:6 3
%% source: modules/platform/profiles.tf in this repo, 2026-11-15, by Claude for iyu
```
*Source: `modules/platform/profiles.tf` (2026-11-15).*

The environment name is **the folder name** (`envs/uat` -> `uat`), so a copied tfvars file can never deploy the wrong sizing. Profiles are the only place the environments differ in size and safety:

| Profile field | dev | sit | uat | prod |
| --- | --- | --- | --- | --- |
| VM size x count | small x 1 | small x 1 | medium x 2 | medium x 2 |
| K8s nodes (min-max), size | 1-2 small, **spot** | 1-3 small, **spot** | 2-4 medium | 3-6 large |
| Database size / storage | small / 20 GB | small / 20 GB | medium / 50 GB | large / 100 GB |
| Zones used | 2 | 2 | 2 | 3 (capped by what the region has) |
| High availability (NAT per AZ, DB standby, regional control plane) | no | no | no | **yes** |
| Deletion protection / locks | no | no | no | **yes (enforced)** |
| Backup retention (days) | 1 | 3 | 7 | 14 |

Override single fields per environment with `profile_overrides = { vm_count = 3 }`.

---

## Repository layout

```text
.
├── envs/                      # one root module per environment (run tofu here)
│   ├── dev/
│   │   ├── main.tf            # providers (for_each) + platform + 4 cloud stacks (for_each)   [shared]
│   │   ├── variables.tf       # thin pass-through                                            [shared]
│   │   ├── outputs.tf         # endpoints, clouds, profile, database_passwords               [shared]
│   │   ├── tests/env.tftest.hcl  # mocked tests of this env                                  [shared]
│   │   ├── backend.tf         # state location (local by default; S3/COS/GCS/azurerm examples)
│   │   └── terraform.tfvars   # which clouds, regions, CIDRs, features, admin_cidrs
│   ├── sit/  uat/  prod/      # same files; only backend.tf + terraform.tfvars differ
├── modules/
│   ├── platform/              # pure logic: validation, profiles.tf, naming, zones, user-data
│   ├── _interface/            # the common stack interface (variables.tf)
│   ├── aws/                   # stack/ + network, compute, loadbalancer, kubernetes, database, registry
│   ├── azure/                 #   same building blocks per cloud
│   ├── gcp/
│   └── tencentcloud/
├── scripts/
│   ├── check.sh               # zero-cost verification (used by make check and CI)
│   ├── verify-clean.sh        # read-only "is anything left / still billing?" check per cloud
│   ├── cost-report.py         # lists billable resources in a plan before you apply
│   └── smoke-test.sh          # post-apply HTTP check of every load balancer
├── docs/runbooks/             # per-cloud provision + destroy runbooks
├── .github/workflows/tofu-ci.yml  # runs check.sh on every PR (no cloud credentials)
├── Makefile
├── README.md
└── TESTPLAN.md
```

`[shared]` files are identical in all four environments. Edit them in `envs/dev`, then `make sync-envs`; `make check` fails if they drift. Likewise edit `modules/_interface/variables.tf` and run `make sync-interface`.

---

## Configuration reference

All per-environment settings live in `envs/<env>/terraform.tfvars`. Full types and validation rules: `modules/platform/variables.tf`.

| Variable | Default | Meaning |
| --- | --- | --- |
| `project` | - | 2-8 lowercase chars, prefix of every name (`dojo` -> `dojo-dev-aws-alb`). |
| `clouds` | - | Map keyed by `aws`, `azure`, `gcp`, `tencentcloud`. Per entry: `region`, `network_cidr` (required); `enabled` (true), `account_id`, `zones`, `kubernetes_version`, `features`, `instance_types` (optional). |
| `features` | nat, compute, LB, K8s on; database, registry off | Building blocks for every enabled cloud. |
| `admin_cidrs` | `[]` | Who may reach Kubernetes APIs (and TCR push). Required when Kubernetes is on; `0.0.0.0/0` is rejected. |
| `lb_allowed_cidrs` | `["0.0.0.0/0"]` | Who may reach the public load balancers. |
| `profile_overrides` | `{}` | Override fields of the environment profile. |
| `app_port` | `80` | Port the app listens on in the VMs. |
| `user_data` | nginx hello page | Your own first-boot script for the VMs. |
| `ssh_public_key` | `null` | Optional; Azure generates a key when unset (stored in state). |
| `registry_repositories` | `["app"]` | Repositories to create / prepare. |
| `tags` | `{}` | Extra tags/labels; defaults are `project`, `environment`, `managed_by`, `cloud`. |

`account_id` means: AWS account ID (optional, sets `allowed_account_ids` so a wrong login can never touch another account), Azure subscription ID (required), GCP project ID (required), unused on Tencent.

**IP plan** - `10.<env*10 + cloud>.0.0/16` (env: dev=1, sit=2, uat=3, prod=4; cloud: aws=0, azure=1, gcp=2, tencentcloud=3). Inside a `/16`: `/20` blocks 0-3 public, 4-7 private, 8-11 database (GCP: 8 = Cloud SQL peering, 11 = GKE services, 12-15 = GKE pods). Kubernetes overlay ranges default to `192.168.0.0/16` (AKS pods), `172.16.0.0/16` (AKS services) and `172.20.0.0/16` (TKE pods) - change them if they clash with your networks.

---

## Common tasks

**Credentials** (never in code): AWS `aws sso login` / `AWS_PROFILE`; Azure `az login`; GCP `gcloud auth application-default login`; Tencent `TENCENTCLOUD_SECRET_ID` + `TENCENTCLOUD_SECRET_KEY`.

**Permissions the deploying identity needs**: AWS - create VPC/EC2/ELB/EKS/RDS/ECR and IAM roles. Azure - **Owner** (or Contributor + User Access Administrator) on the subscription, because the template creates role assignments (AKS network/kubelet, AcrPull) and, in prod, delete locks. GCP - Editor + Project IAM Admin (+ Service Usage Admin to enable APIs). Tencent - VPC/CVM/CLB/TKE/PostgreSQL/TCR permissions.

**Add a cloud to an environment** - uncomment its block in `clouds`, fill `account_id` where required, `make plan ENV=<env>`, check the cost report, `make apply`.

**Remove a cloud** (two steps, so the provider outlives the resources):
1. set `enabled = false` on the entry -> `make plan` / `make apply` destroys that cloud's stack;
2. delete or comment out the entry -> `make apply` drops the now-empty provider.

**Turn on the database / registry** - `features = { database = true }` (all clouds) or `clouds.aws.features = { database = true }` (one cloud). DB passwords: AWS keeps them in Secrets Manager (`clouds.aws.database.password_reference`); the others: `tofu output -json database_passwords`.

**Different size in one cloud** - `clouds.aws.instance_types = { vm = "t3a.small", node = "t3a.large" }`.

**Add another environment** (e.g. `perf`) - add a `perf` entry to `local.profiles` in `modules/platform/profiles.tf` and to the `environment` validation in `modules/platform/variables.tf`, then `cp -r envs/uat envs/perf` and edit its `backend.tf` / `terraform.tfvars`.

**State & secrets** - `backend.tf` defaults to a local state file. For team use switch to one of the commented remote backends (S3 with native locking, COS, GCS, azurerm) and run `tofu init -migrate-state`. State contains generated DB passwords; enable OpenTofu state encryption, e.g. without editing code:

```bash
export TF_ENCRYPTION='key_provider "pbkdf2" "main" { passphrase = "<from your secret manager, 16+ chars>" }
method "aes_gcm" "main" { keys = key_provider.pbkdf2.main }
state { method = method.aes_gcm.main }
plan  { method = method.aes_gcm.main }'
```

**Lock provider checksums** - after the first `tofu init`, commit `.terraform.lock.hcl` and add other platforms your team uses: `tofu providers lock -platform=darwin_arm64 -platform=linux_amd64`.

---

## Cost & safety

| Action | Cost |
| --- | --- |
| `make check`, `tofu fmt/validate/test`, CI workflow | **Free** - mocked providers, no credentials, no API calls |
| `tofu init`, `tofu plan`, `make plan`, `make cost` | **Free** - plan only reads from cloud APIs |
| `tofu apply`, `make apply` | **Billed** from the moment resources exist, until destroyed |
| `tofu destroy`, `make destroy` | Stops the bill (verify afterwards with `bash scripts/verify-clean.sh <cloud>`) |

Built-in guardrails:

- `make apply` shows every **hourly-billed resource** in the plan and asks you to type the environment name; `prod` additionally needs `ALLOW_PROD=yes`.
- Plan-time validation rejects unknown clouds/environments, overlapping or tiny CIDRs, missing Azure/GCP IDs, feature-name typos, an open `0.0.0.0/0` admin CIDR, Kubernetes without `admin_cidrs`, and `prod` without deletion protection.
- dev/sit use spot Kubernetes nodes and a single NAT; databases and registries are off by default.
- `prod` turns on deletion protection (ALB, RDS, EKS, GKE, Cloud SQL, CLB, TKE, TCR, CVM) and Azure `CanNotDelete` locks.
- AWS `allowed_account_ids` (set `account_id`) stops a plan run against the wrong account.

Biggest cost drivers, roughly: Kubernetes control planes (EKS and GKE USD 0.10/h each; AKS Free tier USD 0; one zonal GKE cluster is covered by the GKE free-tier credit), NAT gateways (AWS Singapore USD 0.059/h each, plus data), databases, and every VM/node. Prices change - confirm with each cloud's pricing calculator or `infracost breakdown --path envs/dev`.

---

## Testing

```mermaid
flowchart LR
  t0["Tier 0 · static<br/>fmt · drift guards · validate<br/>FREE · offline · no credentials"]
  t1["Tier 1 · mocked tests<br/>tofu test (41 runs, all clouds mocked)<br/>FREE · no credentials"]
  t2["Tier 2 · real plan<br/>tofu plan + cost report<br/>FREE · read-only API calls · credentials"]
  t3["Tier 3 · smoke apply<br/>DEV · AWS · net+VM+LB<br/>COSTS ~USD 0.13/h"]
  t4["Tier 4 · full apply<br/>+ K8s / DB / registry<br/>COSTS MORE"]

  t0 --> t1 --> t2 --> t3 --> t4

  class t0,t1,t2 edge
  class t3,t4 wa
  class t4 prod
  %% ---- Freshket theme (+ azure/gcp for this template) ----
  classDef aws     fill:#FFF3E0,stroke:#E65100,color:#3E2723
  classDef tencent fill:#E3F2FD,stroke:#0D47A1,color:#0D1B2A
  classDef azure   fill:#E0F7FA,stroke:#006064,color:#002B30
  classDef gcp     fill:#FCE4EC,stroke:#AD1457,color:#3A0A1F
  classDef data    fill:#ECEFF1,stroke:#37474F,color:#102027
  classDef edge    fill:#FFFFFF,stroke:#616161,color:#212121
  classDef prod    stroke:#B71C1C,stroke-width:3px
  classDef wa      fill:#FFFDE7,stroke:#F9A825,color:#4E342E,stroke-dasharray:6 3
%% source: scripts/check.sh, TESTPLAN.md in this repo, 2026-11-15, by Claude for iyu
```

[TESTPLAN.md](TESTPLAN.md) walks through each tier step by step, with the expected output and the cost of every paid step. What was verified while building this template:

- `tofu fmt`, `tofu validate` on all 9 roots/modules against the current providers (AWS 6.73, AzureRM 5.14, Google 8.11, TencentCloud 1.83.42) on OpenTofu 1.13.2;
- 41 `tofu test` runs: every cloud stack with all features, HA prod profile, everything off and SKU overrides; the platform logic (16 runs incl. every guardrail); each of the 4 environments planned from its own tfvars plus a mocked apply of all clouds with all features, and a cloud decommission;
- a real `tofu plan` without credentials confirmed that an AWS-only env asks only for AWS credentials;
- the guards themselves were tested by introducing formatting, interface and env drift (all caught).

Not verifiable without real accounts (TESTPLAN Tiers 3-4): quotas, regional SKU availability (especially Tencent instance families), organization policies and the time each cloud takes to create resources.

---

## Before production

This template gives you a correct, secure-by-default skeleton. Before real traffic, add what your org needs:

- **TLS**: HTTPS listeners with ACM / Key Vault / Google-managed / SSL certificates, HTTP->HTTPS redirect, WAF (AWS WAF, Front Door, Cloud Armor, Tencent WAF).
- **Kubernetes add-ons**: EKS needs Cluster Autoscaler or Karpenter to act on the node group's min/max (AKS, GKE and TKE autoscale natively); an ingress/Gateway controller; ArgoCD or your GitOps tool.
- **Observability**: log/metric shipping and alerts (budgets per cloud account too).
- **Connectivity**: VPN/CCN/TGW or peering between clouds and to on-prem - the CIDR plan already avoids overlaps.
- **Pin `kubernetes_version`** per cloud in prod, and review provider major upgrades (`~> 6.0`, `~> 5.0`, `~> 8.0`, `~> 1.83`) in a dev env first.
- **Remote state + state encryption + CI apply** with approval for uat/prod.

Known warning: Google provider 8.x marks `remove_default_node_pool` as deprecated. It is kept on purpose because the replacement only works on GKE >= 1.36.4; see the comment in `modules/gcp/kubernetes/main.tf`.

---

## Versions

| Component | Constraint | Tested with |
| --- | --- | --- |
| OpenTofu | `>= 1.9.0` (provider `for_each`; `tofu test` mocks) | 1.13.2 |
| hashicorp/aws | `~> 6.0` | 6.73.0 |
| hashicorp/azurerm | `~> 5.0` | 5.14.0 |
| hashicorp/google | `~> 8.0` | 8.11.0 |
| tencentcloudstack/tencentcloud | `~> 1.83` | 1.83.42 |
| hashicorp/random, hashicorp/tls | `~> 3.6`, `~> 4.0` | 3.9.1, 4.4.2 |
