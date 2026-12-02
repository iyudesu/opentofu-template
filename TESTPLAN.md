# TESTPLAN - verify the template step by step

Work through the tiers **in order** and stop wherever you have seen enough. Every step is labelled:

| Label | Meaning |
| --- | --- |
| **[FREE - OFFLINE]** | Runs on your laptop only. No cloud account, no credentials, no API calls. |
| **[FREE - READ-ONLY]** | Calls cloud APIs with your login but only **reads**. Nothing is created, nothing is billed. |
| **[COSTS]** | Creates real resources. Billed **per hour while they exist**, until you destroy them. |

| Tier | What it proves | Label | Time |
| --- | --- | --- | --- |
| 0 | Tools installed, repo intact | FREE - OFFLINE | 5 min |
| 1 | Code is valid; all 4 clouds x 4 envs plan and apply correctly against mocks; every guardrail fires | FREE - OFFLINE | 3-5 min (first run downloads ~400 MB of providers) |
| 2 | Real plan against your cloud account; exact list of billable resources | FREE - READ-ONLY | 5 min |
| 3 | Minimal real deployment: AWS dev network + 1 VM + load balancer answers HTTP | **COSTS ~USD 0.13/h** | 30 min incl. destroy |
| 4 | Kubernetes, database, registry, other clouds | **COSTS more** | 1 h per cloud |

> Tiers 0-2 can never create anything. If you only want to know "does it work?", Tier 1 already exercises every module of every cloud.

---

## Tier 0 - Prerequisites  [FREE - OFFLINE]

1. Install the tools (macOS):

   ```bash
   # required
   brew install opentofu jq
   tofu --version
   jq --version
   # optional - check.sh uses them when present 
   brew install --cask terraform-linters/tap/tflint
   tflint --version
   brew install trivy
   trivy --version
   ```

   Check: `tofu version` must show **v1.9.0 or newer** (built and tested with 1.13.2). `python3` and `make` ship with macOS.

2. Share one provider download between all folders (saves ~3 GB):

   ```bash
   echo 'export TF_PLUGIN_CACHE_DIR="$HOME/.tofu.d/plugin-cache"' >> ~/.zshrc && source ~/.zshrc
   mkdir -p "$TF_PLUGIN_CACHE_DIR"
   ```

3. Put the folder under git so you can always revert experiments:

   ```bash
   cd opentofu-template && git init && git add . && git commit -m "OpenTofu multi-cloud template"
   ```

---

## Tier 1 - Zero-cost checks  [FREE - OFFLINE]

### 1.1 Run everything

Make sure no cloud login is needed - you can even run this with Wi-Fi off after the first provider download.

```bash
make check
```

Expected output (taken from the sandbox run that built this template):

```text
== 0. Tooling
  PASS OpenTofu 1.13.2
== 1. Formatting (tofu fmt -check)
  PASS all files formatted
== 2. Drift guards
  PASS modules/aws/stack/variables.tf matches the common interface
  PASS modules/azure/stack/variables.tf matches the common interface
  PASS modules/gcp/stack/variables.tf matches the common interface
  PASS modules/tencentcloud/stack/variables.tf matches the common interface
  PASS envs/{sit,uat,prod} shared files identical to envs/dev
  PASS no hard-coded cloud credentials
== 3. init + validate (offline backend, no credentials)
  PASS modules/platform
  PASS modules/aws/stack
  PASS modules/azure/stack
  PASS modules/gcp/stack
  PASS modules/tencentcloud/stack
  PASS envs/dev
  PASS envs/sit
  PASS envs/uat
  PASS envs/prod
== 4. Unit + integration tests (tofu test, all providers mocked)
  PASS modules/platform - 16 passed, 0 failed
  PASS modules/aws/stack - 4 passed, 0 failed
  PASS modules/azure/stack - 3 passed, 0 failed
  PASS modules/gcp/stack - 3 passed, 0 failed
  PASS modules/tencentcloud/stack - 3 passed, 0 failed
  PASS envs/dev - 3 passed, 0 failed
  PASS envs/sit - 3 passed, 0 failed
  PASS envs/uat - 3 passed, 0 failed
  PASS envs/prod - 3 passed, 0 failed
ALL CHECKS PASSED - nothing was created, nothing was billed.
```

You will also see `Warning: Argument is deprecated ... remove_default_node_pool` from the Google provider. That is expected (see README "Before production").

**Pass criteria:** last line is `ALL CHECKS PASSED`.

### 1.2 What those 41 tests prove

All tests use `mock_provider`: OpenTofu loads the real provider schemas (so wrong argument names, types and many provider-side validations are caught) but returns fake values instead of calling the cloud. Runs with `command = apply` go through a full create-and-destroy lifecycle in memory.

| Suite | Runs | What it checks |
| --- | --- | --- |
| `modules/platform/tests` | 16 | One stack per enabled cloud (the `for_each` input); zone names per cloud; naming; tags; default user-data; dev/uat/prod profiles; overrides; **and that each guardrail rejects bad input**: unknown env, bad project code, unknown cloud, overlapping CIDRs, CIDR smaller than /20, Azure without subscription, feature typo, `0.0.0.0/0` admin CIDR, Kubernetes without `admin_cidrs`, prod without deletion protection |
| `modules/aws/stack/tests` | 4 | All 6 blocks with the dev profile (mocked apply); prod profile gives one NAT per AZ and large SKUs; everything off creates nothing billable; SKU override wins |
| `modules/azure/stack/tests` | 3 | All blocks (mocked apply incl. AKS identities, ACR pull grant, DB private DNS); prod sizes; everything off |
| `modules/gcp/stack/tests` | 3 | All blocks (mocked apply); per-zone instance groups; label sanitising; zonal GKE for dev vs regional for prod; only the APIs a feature needs |
| `modules/tencentcloud/stack/tests` | 3 | All blocks (mocked apply); NAT EIP and CLB outputs; prod sizes; everything off |
| `envs/<env>/tests` (x4) | 3 each | Plans the env **exactly as `terraform.tfvars` says**; profile safety matches the env (only prod is HA + protected); mocked apply of **all four clouds with all features** through provider `for_each`; decommissioning one cloud |

### 1.3 Run a single suite by hand (optional)

```bash
cd modules/aws/stack && tofu init -backend=false && tofu test     # one cloud
cd envs/uat && tofu init -backend=false && tofu test             # one environment
tofu test -verbose                                               # print the mocked plans
```

### 1.4 Prove the guardrails yourself (optional, 5 min)

Each experiment should **fail**. Undo with `git checkout .` afterwards.

| Try this | Run | Expected failure |
| --- | --- | --- |
| In `envs/dev/terraform.tfvars` set `admin_cidrs = ["0.0.0.0/0"]` | `make test ENV=dev` | `admin_cidrs must be valid CIDRs and must not be 0.0.0.0/0` |
| In `envs/dev/terraform.tfvars` add `gcp = { region = "asia-southeast1", network_cidr = "10.10.0.0/16" }` to `clouds` | `make test ENV=dev` | overlapping `network_cidr` **and** missing GCP project ID |
| `echo "# drift" >> envs/prod/main.tf` | `make quick` | `envs/prod/main.tf differs from envs/dev/main.tf` |
| `echo 'variable "x" {}' >> modules/gcp/stack/variables.tf` | `make quick` | interface drift + env validate failures |

---

## Tier 2 - Real plan  [FREE - READ-ONLY]

`tofu plan` reads from the cloud and prints what *would* change. It never creates anything.

**Precautions**

- Use a **dev / sandbox account**, never the production account, for first runs.
- Only clouds declared in `clouds` ask for credentials. The shipped `terraform.tfvars` declares AWS only.
- `plan.json` contains plan values in clear text. It is git-ignored; delete it when done.

**Steps (AWS, dev)**

1. Log in and confirm the account:

   ```bash
   aws sso login --profile <your-dev-profile> && export AWS_PROFILE=<your-dev-profile>
   aws sts get-caller-identity --query Account --output text
   ```

2. Edit `envs/dev/terraform.tfvars`:
   - `clouds.aws.account_id = "<the account ID above>"` - OpenTofu then refuses to run against any other account;
   - `admin_cidrs = ["<your public IP>/32"]` - find it with `curl -s https://checkip.amazonaws.com`.

3. Plan and read the billable-resource report:

   ```bash
   make plan ENV=dev
   ```

   Expected: `Plan: 47 to add, 0 to change, 0 to destroy.` followed by

   ```text
   === Billable while it EXISTS (hourly) - destroy when done testing ===
     [aws]
        1 x aws_eip (public IPv4)
        1 x aws_eks_cluster (EKS control plane)
        1 x aws_eks_node_group (EKS nodes)
        1 x aws_instance (EC2 VM)
        1 x aws_lb (ALB)
        1 x aws_nat_gateway (NAT gateway)
   ```

4. (Optional) plan other clouds the same way: uncomment the block in `clouds`, fill `account_id` (Azure subscription / GCP project), log in (`az login`, `gcloud auth application-default login`, or export `TENCENTCLOUD_SECRET_ID/KEY`), `make plan ENV=dev`. A plan for Azure can register resource providers on the subscription (a free, one-off write); GCP needs a project with billing enabled.

5. Clean up the plan files: `rm -f envs/dev/tfplan envs/dev/plan.json`.

**Pass criteria:** the plan completes with only additions, the report lists what you expect, nothing to change/destroy.

---

## Tier 3 - Minimal smoke deployment  [COSTS]

> Per-cloud versions of Tiers 3-4, including profile setup and a verified clean-up, are in [docs/runbooks](docs/runbooks/README.md). The AWS steps below are the short form.

Smallest real end-to-end test: AWS dev, network + NAT + 1 VM + ALB, **Kubernetes off**. Proves cloud-init, private subnets, NAT egress, security groups, the load balancer and its health checks with real resources.

### Before you start

- [ ] Use the **dev / sandbox** account (Tier 2 step 1-2 done, `account_id` set).
- [ ] Create a budget alert once (AWS Budgets: first two budgets are free): Billing -> Budgets -> Monthly cost budget, e.g. USD 10, email alert.
- [ ] Block 30 minutes and set a reminder to destroy today.

### Cost while it exists (AWS Singapore, on-demand list prices, verified Nov 2026)

| Resource | Count | Approx. USD / hour |
| --- | --- | --- |
| NAT gateway | 1 | 0.059 (+ USD 0.045 per GB processed) |
| Public IPv4 (NAT EIP + ALB in 2 AZs) | 3 | 0.015 |
| Application Load Balancer | 1 | ~0.025 + LCU usage (near zero idle) |
| EC2 t3.small | 1 | 0.0264 |
| EBS gp3 20 GB | 1 | ~0.003 |
| **Total** | | **~0.13 per hour (~USD 3 per day, ~USD 95 per month if forgotten)** |

A 1-hour test costs roughly USD 0.15. Confirm with the [AWS Pricing Calculator](https://calculator.aws/) if exact numbers matter.

### Steps

1. Create a local override file (git-ignored by `*.local.tfvars`):

   ```bash
   cat > envs/dev/smoke.local.tfvars <<'EOF'
   features = { kubernetes = false }
   EOF
   ```

2. Plan with it and check the report  **[FREE - READ-ONLY]**:

   ```bash
   make plan ENV=dev VARFILE=smoke.local.tfvars
   ```

   Expected: `Plan: 38 to add, 0 to change, 0 to destroy.` and hourly-billed items: `aws_eip`, `aws_instance`, `aws_lb`, `aws_nat_gateway` (no EKS).

3. Apply  **[COSTS - billing starts here]**:

   ```bash
   make apply ENV=dev            # shows the report again, type "dev" to confirm
   ```

   Takes ~3-5 minutes (the NAT gateway is the slowest). At the end:

   ```bash
   cd envs/dev && tofu output endpoints && cd ../..
   # { "aws" = { "app_url" = "http://dojo-dev-aws-alb-....elb.amazonaws.com", "kubeconfig" = null } }
   ```

4. Smoke test  **[FREE]** - the VM installs nginx on first boot, then the ALB health check must pass:

   ```bash
   make smoke ENV=dev
   ```

   Expected within ~2-6 minutes:

   ```text
   [aws] waiting for http://dojo-dev-aws-alb-....elb.amazonaws.com (up to 600s)...
   [aws] PASS - <h1>dojo / dev / aws</h1>
   ```

   Optional: open a shell on the VM without SSH (needs the AWS Session Manager plugin):
   `aws ssm start-session --target $(cd envs/dev && tofu output -json clouds | jq -r '.aws.compute.instance_ids[0]')`

5. Destroy  **[stops the cost]**:

   ```bash
   make destroy ENV=dev VARFILE=smoke.local.tfvars     # review, type "yes"
   ```

   Takes ~3-5 minutes. Expected: `Destroy complete! Resources: 38 destroyed.`

6. Verify nothing is left  **[FREE - READ-ONLY]** - `bash scripts/verify-clean.sh aws` runs all of these (and more) in one go, or by hand:

   ```bash
   cd envs/dev && tofu state list | wc -l          # 0
   aws ec2 describe-nat-gateways --region ap-southeast-1 \
     --filter Name=tag:project,Values=dojo Name=state,Values=available,pending --query 'NatGateways[].NatGatewayId'   # []
   aws ec2 describe-addresses --region ap-southeast-1 --filters Name=tag:project,Values=dojo --query 'Addresses[].PublicIp'   # []  (unattached EIPs keep billing!)
   aws elbv2 describe-load-balancers --region ap-southeast-1 --query "LoadBalancers[?starts_with(LoadBalancerName,'dojo-dev')].LoadBalancerName"   # []
   aws ec2 describe-instances --region ap-southeast-1 --filters Name=tag:project,Values=dojo Name=instance-state-name,Values=running,pending,stopped --query 'Reservations[].Instances[].InstanceId'   # []
   ```

**Pass criteria:** smoke test prints `PASS`, destroy completes, all five checks are empty.

---

## Tier 4 - Feature and multi-cloud tests  [COSTS]

Run each block on its own and destroy before starting the next. Keep `admin_cidrs` set to your **current** public IP (the Kubernetes APIs only accept it).

### 4a. Kubernetes (AWS EKS)

1. Remove `envs/dev/smoke.local.tfvars` (or set `kubernetes = true`), then `make plan ENV=dev` -> expect **47 to add**, including `aws_eks_cluster` and `aws_eks_node_group`.
2. `make apply ENV=dev` - EKS takes ~10-15 min, the node group ~3-5 min more.
3. Verify:

   ```bash
   $(cd envs/dev && tofu output -json endpoints | jq -r .aws.kubeconfig)
   kubectl get nodes                  # 1 node Ready (spot t3.medium in dev)
   kubectl get pods -A                # coredns, aws-node, kube-proxy Running
   ```

4. `make destroy ENV=dev`.

Extra cost on top of Tier 3: EKS control plane **USD 0.10/h** + one spot t3.medium node + 50 GB gp3 -> roughly **+USD 0.13/h**. EKS does not scale the node group by itself; install Cluster Autoscaler or Karpenter before relying on `node_max`.

### 4b. Database and registry (AWS)

1. `features = { database = true, registry = true }` in a local tfvars file -> `make plan ... ` -> **53 to add** (adds `aws_db_instance`, `aws_db_subnet_group`, `aws_ecr_repository`, a DB security group).
2. Apply (RDS takes ~5-10 min). Verify:
   - `tofu output -json clouds | jq .aws.database` -> endpoint, port 5432, `password_reference` = a Secrets Manager ARN; read it with `aws secretsmanager get-secret-value --secret-id <arn>`.
   - Connect from the VM (Tier 3 step 4 shell): `sudo apt-get install -y postgresql-client && psql "host=<endpoint> user=app_admin dbname=app sslmode=require"`.
   - `aws ecr get-login-password | docker login --username AWS --password-stdin <registry url>`; push any image to `<url>/dojo-dev-aws/app:test`.
3. Destroy. In dev the DB is deleted without a final snapshot and ECR repositories are force-deleted (prod keeps both).

Extra cost: db.t4g.micro instance + 20 GB storage + ECR storage (cents per GB-month).

### 4c. Other clouds - one at a time

Declare **only** the cloud under test in `clouds` (comment out `aws` to avoid paying for it again), follow Tier 3 steps 2-6 (`smoke.local.tfvars` with `kubernetes = false` first), then 4a.

| Cloud | Login + IDs | Specific checks | Cost notes | Leftover check |
| --- | --- | --- | --- | --- |
| **Azure** | `az login`; `account_id` = subscription ID; your identity needs **Owner** (role assignments) | `make smoke`; AKS: `az aks get-credentials ...` then `kubectl get nodes` | AKS Free tier = no control-plane fee (Standard only in prod); NAT gateway, Standard LB, public IPs and VMs bill hourly; PostgreSQL B1ms when DB on | `az group list --tag project=dojo -o table` -> empty (also the `MC_*` AKS node group) |
| **GCP** | `gcloud auth application-default login`; `account_id` = project ID (billing enabled) | First apply enables APIs (takes 1-2 min); `make smoke` (global LB needs ~5-10 min to propagate); GKE: `gcloud container clusters get-credentials ...` | One zonal GKE cluster per billing account is covered by the GKE free-tier credit (USD 74.40/month); Cloud NAT, forwarding rule, VMs, Cloud SQL bill | `gcloud compute instances list`, `gcloud container clusters list`, `gcloud sql instances list` -> empty |
| **Tencent** | `export TENCENTCLOUD_SECRET_ID=... TENCENTCLOUD_SECRET_KEY=...` | Check instance families exist in Bangkok first: `tccli cvm DescribeZoneInstanceConfigInfos --region ap-bangkok` and override `clouds.tencentcloud.instance_types` if `S5.*` is not offered; TKE version: `tccli tke DescribeVersions --region ap-bangkok` | NAT gateway, EIP, CLB, CVM pay-as-you-go hourly; TKE management fee by cluster level; TCR Enterprise billed hourly | `tccli cvm DescribeInstances --region ap-bangkok`, `tccli vpc DescribeNatGateways --region ap-bangkok` -> no `dojo-` items |

### 4d. Promote through environments

Repeat Tier 2 (plan only) for `sit` and `uat` - same code, different profile. Do **not** apply `prod` from a laptop: `make apply ENV=prod` refuses without `ALLOW_PROD=yes`, and prod should be applied by CI with approval once a remote backend is configured.

---

## Cost safety checklist

- [ ] Budget alerts exist in every cloud account you test in.
- [ ] You tested in dev/sandbox accounts, never production.
- [ ] Every `make apply` was followed by `make destroy` the same day, and the Tier 3 step 6 leftover checks are empty.
- [ ] No unattached public IPs / EIPs remain (they bill while idle).
- [ ] `envs/*/terraform.tfstate*`, `tfplan`, `plan.json` and `*.local.tfvars` were not committed (they are git-ignored).

Things that intentionally survive a destroy and cost nothing: enabled GCP APIs, the Azure `NetworkWatcherRG`, Tencent default VPC objects, CloudWatch/Activity logs already written.

---

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `No valid credential sources found` / `please run az login` during plan | That cloud is declared in `clouds` | Log in, or comment the cloud out of `clouds` |
| `Unable to compute static value` at init | `terraform.tfvars` missing or `clouds` uses a value only known at apply | Provider `for_each` reads `var.clouds` at init: keep it literal in tfvars |
| `Provider instance not present` when removing a cloud | Entry deleted while its resources still exist | Put the entry back with `enabled = false`, apply, then delete it (README "Remove a cloud") |
| `Set admin_cidrs ...` precondition | Kubernetes on, no admin CIDR | Add your egress IP /32 |
| `kubectl` times out | Your IP changed (VPN, Wi-Fi) | Update `admin_cidrs`, `make plan`, `make apply` |
| Smoke test FAIL after 10 min | VM could not install nginx (no NAT egress) or health check port mismatch | Check `features.nat_gateway`, `app_port`; read the VM boot log (`aws ec2 get-console-output --instance-id ...`) |
| `InvalidParameterValue ... instance type not supported` (Tencent/Azure) | SKU not offered in that region/zone | Override `clouds.<cloud>.instance_types` or `zones` |
| Destroy blocked in prod | Deletion protection / Azure locks are working as designed | Decommissioning prod needs a reviewed code change, not a flag |
| Azure `AuthorizationFailed ... roleAssignments/write` | Deployer is only Contributor | Grant Owner or User Access Administrator on the subscription |
| GCP `SERVICE_DISABLED` on first apply | API enablement still propagating | Wait 1-2 min and re-run `make plan && make apply` |
