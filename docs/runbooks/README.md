# Runbooks - provision and destroy per cloud

One runbook per cloud, each self-contained: **profile & login -> configure -> plan -> provision -> verify -> destroy -> prove it is clean**.

| Cloud | Runbook | Region | Phase 1 cost while it exists | Plan size (phase 1 / +K8s / +DB & registry) |
| --- | --- | --- | --- | --- |
| AWS | [aws.md](aws.md) | ap-southeast-1 | ~USD 0.13/h | 38 / +9 / +6 |
| Azure | [azure.md](azure.md) | southeastasia | ~USD 0.13/h | 23 / +5 / +9 |
| GCP | [gcp.md](gcp.md) | asia-southeast1 | ~USD 0.06/h | 18 / +10 / +11 |
| Tencent Cloud | [tencentcloud.md](tencentcloud.md) | ap-bangkok | ~USD 0.10-0.15/h | 18 / +7 / +9 |

Phase 1 = network + NAT + 1 VM + load balancer (Kubernetes, database and registry off). Phases 2 and 3 are optional and each runbook gives their extra cost and time.

```mermaid
flowchart LR
  prof["1 · Profile + login<br/>AWS_PROFILE · az account<br/>gcloud config + ADC · tccli profile"]
  cfg["2 · &lt;cloud&gt;.local.tfvars<br/>declares ONLY this cloud<br/>+ tofu workspace &lt;cloud&gt;"]
  plan["3 · make plan<br/>cost report"]
  apply["4-6 · make apply<br/>phase 1 → 2 → 3"]
  smoke["make smoke<br/>kubectl / outputs"]
  k8s["7.1 · delete k8s<br/>LoadBalancers + PVCs"]
  destroy["7.2 · make destroy"]
  ws["7.3 · state list empty<br/>workspace delete"]
  clean["7.4 · verify-clean.sh<br/>exit 0 = CLEAN"]

  prof --> cfg --> plan -->|"FREE until here"| apply --> smoke --> k8s --> destroy --> ws --> clean
  clean -.->|"exit 1: leftovers"| destroy

  class prof,cfg,plan,smoke,ws,clean edge
  class apply wa
  class destroy,k8s data
  classDef edge fill:#FFFFFF,stroke:#616161,color:#212121
  classDef data fill:#ECEFF1,stroke:#37474F,color:#102027
  classDef wa   fill:#FFFDE7,stroke:#F9A825,color:#4E342E,stroke-dasharray:6 3
%% source: docs/runbooks/*.md + scripts/verify-clean.sh in this repo, 2026-12-01, by Claude for iyu
```

## How the runbooks keep clouds and costs apart

- **One settings file per cloud**: `envs/dev/<cloud>.local.tfvars` declares only that cloud, so OpenTofu creates a provider - and asks for credentials - for that cloud only. The file is git-ignored (`*.local.tfvars`) and deleted at the end.
- **One workspace per cloud**: `tofu workspace select -or-create <cloud>` keeps each cloud's state in `envs/dev/terraform.tfstate.d/<cloud>/`, so running two runbooks never mixes state. `tofu workspace delete <cloud>` at the end refuses to run while anything is still in that state - a built-in "is it all gone?" check.
- **Nothing is billed before `make apply`**: steps 1-3 only read. `make apply` prints the hourly-billed resources and asks you to type the environment name.
- **`scripts/verify-clean.sh <cloud>`** is read-only and checks the cloud itself (not the state) for anything named `dojo-dev-<cloud>`, tagged by the env, or created by Kubernetes, plus idle public IPs / disks. Exit code `0` clean, `1` leftovers, `2` could not check.

## Golden rules

1. Use a **sandbox** account / subscription / project. Never Freshket prod.
2. Set a **budget alert** before the first apply (each runbook has the step).
3. **Destroy the same day.** A forgotten phase-1 stack costs roughly USD 45-110 per month.
4. Delete Kubernetes `LoadBalancer` services and PVCs **before** `make destroy` - they create cloud resources OpenTofu does not know about.
5. Finish only when `verify-clean.sh` prints `CLEAN`.

All prices are list prices checked in Nov 2026 where the runbook says "verified"; confirm with each cloud's pricing calculator before relying on them.
