# Runbook - GCP: provision and destroy (dev)

Builds the template's GCP stack in **asia-southeast1 (Singapore)** from a clean laptop, proves it works, then removes **everything** so nothing keeps billing.

| | |
| --- | --- |
| Time | ~45 min for phase 1 + destroy; +30 min per optional phase |
| Cost while it exists | phase 1 **~USD 0.06/h** · +GKE **~USD 0.02/h** (cluster fee covered by the GKE free tier) · +Cloud SQL/registry **~USD 0.02/h** (details in [Cost](#cost)) |
| State | local, in workspace `gcp` (`envs/dev/terraform.tfstate.d/gcp/`) |
| Use | a **dedicated sandbox project** with billing enabled - cleanup can then fall back to deleting the project |

Labels: **[FREE]** nothing is created · **[COSTS]** billing starts or continues · **[STOPS COST]** removes resources.
Run every command from the repo root unless the block starts with `cd`.

---

## 0. Tools (once)  [FREE]

```bash
brew install opentofu jq kubectl
brew install --cask google-cloud-sdk
gcloud components install gke-gcloud-auth-plugin    # needed for kubectl on GKE (phase 2)
tofu version    # >= 1.9
```

## 1. Profile and credentials  [FREE]

GCP's "profile" is a named **gcloud configuration**. OpenTofu does not read it - it uses **Application Default Credentials (ADC)**, which you log in to separately (and which are per machine, not per configuration).

### 1.1 (Recommended) create a dedicated sandbox project

```bash
gcloud auth login
gcloud projects create dojo-tofu-sandbox-$RANDOM --name="OpenTofu sandbox"   # add --folder=<id> if your org requires it
gcloud billing accounts list
gcloud billing projects link <project-id> --billing-account=<BILLING_ACCOUNT_ID>
```

### 1.2 Create the profile and log in

```bash
gcloud config configurations create dojo-sandbox     # creates + activates the profile
gcloud auth login                                    # browser; your user for gcloud
gcloud config set project <project-id>
gcloud config set compute/region asia-southeast1
gcloud auth application-default login                # credentials OpenTofu uses
gcloud auth application-default set-quota-project <project-id>
export GCP_PROJECT=$(gcloud config get-value project)
gcloud config configurations list                    # dojo-sandbox is ACTIVE
```

### 1.3 Check billing and your role  [FREE]

```bash
gcloud billing projects describe "$GCP_PROJECT" --format="value(billingEnabled)"     # True
gcloud projects get-iam-policy "$GCP_PROJECT" --flatten=bindings \
  --filter="bindings.members:user:$(gcloud config get-value account)" --format="value(bindings.role)"
# need roles/owner  (or roles/editor + roles/resourcemanager.projectIamAdmin + roles/serviceusage.serviceUsageAdmin)
```

### 1.4 Pre-flight  [FREE]

```bash
# Turn on the base APIs first (free) so the first apply does not race API propagation
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com compute.googleapis.com iam.googleapis.com
# Regional quotas for a new project (need CPUS >= 4, IN_USE_ADDRESSES >= 2)
gcloud compute regions describe asia-southeast1 --flatten=quotas \
  --format="table(quotas.metric,quotas.limit,quotas.usage)" | grep -E "^CPUS |IN_USE_ADDRESSES"
```

### 1.5 Budget alert (once per billing account, free)

```bash
gcloud billing budgets create --billing-account=<BILLING_ACCOUNT_ID> --display-name=opentofu-sandbox \
  --budget-amount=10USD --threshold-rule=percent=0.5 --threshold-rule=percent=1.0 \
  --filter-projects="projects/$GCP_PROJECT"
```

(or Console -> Billing -> Budgets & alerts). Needs the Billing Account Costs Manager role.

---

## 2. Configure this run  [FREE]

```bash
export MYIP=$(curl -s https://checkip.amazonaws.com)
cat > envs/dev/gcp.local.tfvars <<EOF
clouds = {
  gcp = {
    region       = "asia-southeast1"
    network_cidr = "10.12.0.0/16"
    account_id   = "${GCP_PROJECT}"   # project the provider will use
  }
}
features = {
  kubernetes = false   # phase 2: true
  database   = false   # phase 3: true
  registry   = false   # phase 3: true
}
admin_cidrs = ["${MYIP}/32"]
EOF
cat envs/dev/gcp.local.tfvars

cd envs/dev
tofu init
tofu workspace select -or-create gcp        # -> Switched to workspace "gcp"
cd ../..
```

## 3. Plan  [FREE]

```bash
make plan ENV=dev VARFILE=gcp.local.tfvars
```

Expected: `Plan: 18 to add, 0 to change, 0 to destroy.` and in the cost report:

```text
  [gcp]
     1 x google_compute_global_forwarding_rule (LB forwarding rule)
     1 x google_compute_instance (VM)
     1 x google_compute_router_nat (Cloud NAT)
=== Usage-based (small unless used) ===
    [gcp]  1 x google_compute_global_address (static IP (charged when unused))
```

## 4. Provision phase 1 - network + VM + load balancer  [COSTS]

```bash
make apply ENV=dev            # type "dev" to confirm
```

~3-5 min. Expected: `Apply complete! Resources: 18 added, 0 changed, 0 destroyed.` The global load balancer then needs **5-10 min** to start answering:

```bash
(cd envs/dev && tofu output endpoints)
SMOKE_TIMEOUT=900 make smoke ENV=dev
#   [gcp] PASS - <h1>dojo / dev / gcp</h1>
```

Shell on the VM (no public IP; goes through Identity-Aware Proxy + OS Login):

```bash
gcloud compute ssh dojo-dev-gcp-vm-1 --zone asia-southeast1-a --tunnel-through-iap
```

## 5. Phase 2 (optional) - Kubernetes (GKE)  [COSTS]

```bash
sed -i '' -E 's/(kubernetes)( *)= false/\1\2= true/' envs/dev/gcp.local.tfvars   # Linux: sed -i -E ...
make plan ENV=dev VARFILE=gcp.local.tfvars      # expect: Plan: 10 to add, 0 to change, 0 to destroy.
make apply ENV=dev                              # GKE ~6-10 min
gcloud container clusters get-credentials dojo-dev-gcp --location asia-southeast1-a
kubectl get nodes                               # 1 node Ready (spot e2-medium)
```

dev uses a **zonal** cluster: the USD 0.10/h cluster fee is covered by the GKE free tier (USD 74.40/month, one zonal cluster per billing account). If another zonal cluster already uses that credit, the fee applies. `Service type=LoadBalancer` and PVCs create forwarding rules / disks outside OpenTofu - delete them before destroying (step 7.1).

## 6. Phase 3 (optional) - database + registry  [COSTS]

```bash
sed -i '' -E 's/(database|registry)( *)= false/\1\2= true/' envs/dev/gcp.local.tfvars
make plan ENV=dev VARFILE=gcp.local.tfvars      # expect: Plan: 11 to add, 0 to change, 0 to destroy.
make apply ENV=dev                              # Cloud SQL ~10-15 min
(cd envs/dev && tofu output -json clouds | jq '.gcp.database, .gcp.registry')
(cd envs/dev && tofu output -json database_passwords | jq -r .gcp)
gcloud auth configure-docker asia-southeast1-docker.pkg.dev
```

---

## 7. Destroy - wipe everything  [STOPS COST]

### 7.1 Remove what Kubernetes created (only if you deployed something in phase 2)

```bash
kubectl get svc -A | grep LoadBalancer     # kubectl delete svc <name> -n <ns>
kubectl get pvc -A                         # kubectl delete pvc <name> -n <ns>
```

### 7.2 Destroy with OpenTofu

```bash
make destroy ENV=dev VARFILE=gcp.local.tfvars    # type "yes"
```

~5-15 min (Cloud SQL and GKE are the slow ones). Expected: `Destroy complete! Resources: 18 destroyed.` (28 after phase 2, 39 after phase 3).

If phase 3 ran and destroy fails on the **VPC network** or the `dojo-dev-gcp-psa` address with "in use", remove the Cloud SQL peering and destroy again:

```bash
gcloud compute networks peerings delete servicenetworking-googleapis-com --network=dojo-dev-gcp-vpc
make destroy ENV=dev VARFILE=gcp.local.tfvars
```

### 7.3 Prove the state is empty and remove the run's files

```bash
cd envs/dev
tofu state list                    # prints nothing ("No state file was found" also means empty)
tofu workspace select default
tofu workspace delete gcp          # refuses if anything is still in the state
rm -f gcp.local.tfvars tfplan plan.json
cd ../..
```

### 7.4 Prove the project is clean  [FREE]

```bash
bash scripts/verify-clean.sh gcp
```

Expected last line: `CLEAN - nothing from dojo-dev-gcp is left in gcp.` The APIs stay enabled (free) and the two service accounts are deleted with the stack.

### 7.5 Sign out

```bash
gcloud auth application-default revoke
gcloud auth revoke
gcloud config configurations activate default
gcloud config configurations delete dojo-sandbox
unset GCP_PROJECT MYIP
```

---

## If something is left

Re-run `make destroy ENV=dev VARFILE=gcp.local.tfvars` first. Otherwise delete directly (all **[STOPS COST]**):

| Leftover | Command |
| --- | --- |
| VM | `gcloud compute instances delete <name> --zone <zone>` |
| LB pieces | `gcloud compute forwarding-rules delete dojo-dev-gcp-http --global`, then the target proxy, URL map, backend service, health check (`gcloud compute <type> delete <name> --global`) |
| Static IP | `gcloud compute addresses delete <name> --global` |
| Cloud NAT | `gcloud compute routers delete dojo-dev-gcp-router --region asia-southeast1` |
| GKE | `gcloud container clusters delete dojo-dev-gcp --location asia-southeast1-a` |
| Cloud SQL | `gcloud sql instances delete <name>` (names end in a random suffix) |
| Disks from PVCs | `gcloud compute disks delete <name> --zone <zone>` |

**Last resort for a dedicated sandbox project:** `gcloud projects delete "$GCP_PROJECT"` shuts down every resource and stops all billing for that project at once (restorable for 30 days). Never do this on a shared project. Then drop the stale state: `cd envs/dev && tofu workspace select default && tofu workspace delete -force gcp`.

Re-run `bash scripts/verify-clean.sh gcp` afterwards.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `SERVICE_DISABLED` / `has not been used in project` on first apply | API enablement is still propagating - wait 1-2 min, `make plan ...` and `make apply` again |
| `Quota 'CPUS' exceeded` / `IN_USE_ADDRESSES` | request a quota increase or use another region |
| `quota project` warnings from ADC | `gcloud auth application-default set-quota-project "$GCP_PROJECT"` |
| `does not have permission ... setIamPolicy` (phase 2) | need roles/resourcemanager.projectIamAdmin (step 1.3) |
| Org policy violation (e.g. restricted regions / services) | ask the org admin, or use a project outside the restricted folder |
| Smoke test FAIL after 15 min | `gcloud compute instances get-serial-port-output dojo-dev-gcp-vm-1 --zone asia-southeast1-a | grep -i cloud-init`; check the backend health in Console -> Load balancing |

## Cost

Prices for asia-southeast1, checked Nov 2026 where marked (verified: Cloud NAT, NAT IP, forwarding rule, GKE fee and free tier). VM / disk / Cloud SQL figures are approximate - confirm with the [Google Cloud pricing calculator](https://cloud.google.com/products/calculator).

| Phase | Hourly-billed resources | ~USD/h |
| --- | --- | --- |
| 1 | Cloud NAT 0.0014 per VM (+0.045/GiB) · NAT IP 0.005 · forwarding rule 0.025 · e2-small ~0.02 · 20 GB pd-balanced ~0.003 | **~0.06** |
| 2 | GKE zonal fee 0.10 (covered by free tier credit) · 1 spot e2-medium + 50 GB pd-balanced | **+~0.02** (+0.10 without the credit) |
| 3 | Cloud SQL db-f1-micro + 10 GB SSD · Artifact Registry storage | **+~0.02** |
