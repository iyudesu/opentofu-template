# Runbook - AWS: provision and destroy (dev)

Builds the template's AWS stack in **ap-southeast-1 (Singapore)** from a clean laptop, proves it works, then removes **everything** so nothing keeps billing.

| | |
| --- | --- |
| Time | ~45 min for phase 1 + destroy; +30 min per optional phase |
| Cost while it exists | phase 1 **~USD 0.13/h** · +EKS **~USD 0.13/h** · +RDS/ECR **~USD 0.03/h** (details in [Cost](#cost)) |
| State | local, in workspace `aws` (`envs/dev/terraform.tfstate.d/aws/`) |
| Never use | Freshket prod **991538176548**; ask before using shared nonprod **457426870433** - use a sandbox account |

Labels: **[FREE]** nothing is created · **[COSTS]** billing starts or continues · **[STOPS COST]** removes resources.
Run every command from the repo root unless the block starts with `cd`.

---

## 0. Tools (once)  [FREE]

```bash
brew install opentofu jq awscli kubectl
brew install --cask session-manager-plugin   # optional: shell into the VM without SSH
tofu version    # >= 1.9
aws --version   # must be aws-cli/2.x
```

## 1. Profile and credentials  [FREE]

### 1.1 Create a named profile

**Option A - IAM Identity Center / SSO (recommended):**

```bash
aws configure sso --profile dojo-sandbox
#   SSO session name     : dojo
#   SSO start URL        : https://<your-org>.awsapps.com/start
#   SSO region           : ap-southeast-1
#   -> browser login, then pick the SANDBOX account and a role with admin rights
#   CLI default region   : ap-southeast-1
#   CLI output format    : json
aws sso login --profile dojo-sandbox
```

**Option B - IAM user keys** (only if SSO is not available; delete the key when done):

```bash
aws configure --profile dojo-sandbox     # paste Access key ID / Secret, region ap-southeast-1, output json
```

### 1.2 Use it and confirm the account

```bash
export AWS_PROFILE=dojo-sandbox
aws sts get-caller-identity
#   "Account": "<12 digits>"  <- must be the sandbox account, NOT 991538176548 (prod)
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
```

**Permissions needed:** `AdministratorAccess` on the sandbox account, or `PowerUserAccess` **plus** IAM rights to create roles, policy attachments and instance profiles (the template creates IAM roles for the VM, EKS and its nodes).

### 1.3 Pre-flight checks  [FREE]

```bash
# vCPU quota for on-demand standard instances (needs >= 4 for VM + EKS node)
aws service-quotas get-service-quota --service-code ec2 --quota-code L-1216C47A --query 'Quota.Value'
# Elastic IP quota (template uses 1)
aws service-quotas get-service-quota --service-code ec2 --quota-code L-0263D0A3 --query 'Quota.Value'
```

### 1.4 Budget alert (once per account, free)  [FREE]

```bash
aws budgets create-budget --account-id "$ACCOUNT_ID" \
  --budget '{"BudgetName":"opentofu-sandbox","BudgetLimit":{"Amount":"10","Unit":"USD"},"TimeUnit":"MONTHLY","BudgetType":"COST"}' \
  --notifications-with-subscribers '[{"Notification":{"NotificationType":"ACTUAL","ComparisonOperator":"GREATER_THAN","Threshold":50,"ThresholdType":"PERCENTAGE"},"Subscribers":[{"SubscriptionType":"EMAIL","Address":"<your-email>"}]}]'
```

---

## 2. Configure this run  [FREE]

A per-cloud settings file (git-ignored by `*.local.tfvars`) declares **only AWS**, so no other cloud asks for credentials. A dedicated **workspace** keeps this state apart from other clouds.

```bash
export MYIP=$(curl -s https://checkip.amazonaws.com)
cat > envs/dev/aws.local.tfvars <<EOF
clouds = {
  aws = {
    region       = "ap-southeast-1"
    network_cidr = "10.10.0.0/16"
    account_id   = "${ACCOUNT_ID}"   # OpenTofu refuses to touch any other account
  }
}
features = {
  kubernetes = false   # phase 2: true
  database   = false   # phase 3: true
  registry   = false   # phase 3: true
}
admin_cidrs = ["${MYIP}/32"]
EOF
cat envs/dev/aws.local.tfvars          # check the account ID and your IP

cd envs/dev
tofu init                                   # downloads providers the first time
tofu workspace select -or-create aws        # -> Switched to workspace "aws"
cd ../..
```

## 3. Plan  [FREE]

```bash
make plan ENV=dev VARFILE=aws.local.tfvars
```

Expected: `Plan: 38 to add, 0 to change, 0 to destroy.` and this cost report:

```text
=== Billable while it EXISTS (hourly) - destroy when done testing ===
  [aws]
     1 x aws_eip (public IPv4)
     1 x aws_instance (EC2 VM)
     1 x aws_lb (ALB)
     1 x aws_nat_gateway (NAT gateway)
```

Stop here if the plan shows anything to **destroy** or a different account.

## 4. Provision phase 1 - network + VM + load balancer  [COSTS]

```bash
make apply ENV=dev            # shows the cost report again; type "dev" to confirm
```

~4-6 min (the NAT gateway is slowest). Expected: `Apply complete! Resources: 38 added, 0 changed, 0 destroyed.`

```bash
(cd envs/dev && tofu output endpoints)
make smoke ENV=dev            # waits until the ALB serves the hello page
#   [aws] PASS - <h1>dojo / dev / aws</h1>
```

Optional shell on the VM (no SSH, no open port):

```bash
aws ssm start-session --target "$(cd envs/dev && tofu output -json clouds | jq -r '.aws.compute.instance_ids[0]')"
```

## 5. Phase 2 (optional) - Kubernetes (EKS)  [COSTS]

```bash
sed -i '' -E 's/(kubernetes)( *)= false/\1\2= true/' envs/dev/aws.local.tfvars   # Linux: sed -i -E ...
make plan ENV=dev VARFILE=aws.local.tfvars     # expect: Plan: 9 to add, 0 to change, 0 to destroy.
make apply ENV=dev                             # EKS ~10-15 min + node group ~3-5 min
aws eks update-kubeconfig --region ap-southeast-1 --name dojo-dev-aws
kubectl get nodes                              # 1 node Ready (spot t3.medium)
```

If you deploy anything yourself, note that `Service type=LoadBalancer` and PVCs create AWS resources **outside** OpenTofu - delete them before destroying (step 7.1).

## 6. Phase 3 (optional) - database + registry  [COSTS]

```bash
sed -i '' -E 's/(database|registry)( *)= false/\1\2= true/' envs/dev/aws.local.tfvars
make plan ENV=dev VARFILE=aws.local.tfvars     # expect: Plan: 6 to add, 0 to change, 0 to destroy.
make apply ENV=dev                             # RDS ~5-10 min
(cd envs/dev && tofu output -json clouds | jq '.aws.database, .aws.registry')
# DB password lives in Secrets Manager:
aws secretsmanager get-secret-value --secret-id "$(cd envs/dev && tofu output -json clouds | jq -r .aws.database.password_reference)" --query SecretString --output text
```

---

## 7. Destroy - wipe everything  [STOPS COST]

### 7.1 Remove what Kubernetes created (only if you ran phase 2 and deployed something)

```bash
kubectl get svc -A | grep LoadBalancer     # delete each:  kubectl delete svc <name> -n <ns>
kubectl get pvc -A                         # delete each:  kubectl delete pvc <name> -n <ns>
```

### 7.2 Destroy with OpenTofu

```bash
make destroy ENV=dev VARFILE=aws.local.tfvars    # review the list, type "yes"
```

~5-10 min (15+ with EKS/RDS). Expected: `Destroy complete! Resources: 38 destroyed.` (47 after phase 2, 53 after phase 3).

### 7.3 Prove the state is empty and remove the run's files

```bash
cd envs/dev
tofu state list                    # prints nothing ("No state file was found" also means empty)
tofu workspace select default
tofu workspace delete aws          # refuses if anything is still in the state
rm -f aws.local.tfvars tfplan plan.json
cd ../..
```

### 7.4 Prove the account is clean  [FREE]

```bash
bash scripts/verify-clean.sh aws
```

Expected last line: `CLEAN - nothing from dojo-dev-aws is left in aws.` `WARN` lines list idle EIPs / volumes that may belong to someone else - check, do not delete blindly.

### 7.5 Sign out

```bash
aws sso logout          # or, for Option B: delete the access key in IAM
unset AWS_PROFILE ACCOUNT_ID MYIP
```

---

## If something is left

Run `make destroy ENV=dev VARFILE=aws.local.tfvars` once more first - most leftovers are a timeout or a dependency that has cleared since. If the state is gone but resources remain, remove them directly (all **[STOPS COST]**):

| Leftover | Command |
| --- | --- |
| NAT gateway | `aws ec2 delete-nat-gateway --nat-gateway-id <nat-...>` (wait ~1 min, then release its EIP) |
| Elastic IP | `aws ec2 release-address --allocation-id <eipalloc-...>` |
| ALB / LB created by EKS | `aws elbv2 delete-load-balancer --load-balancer-arn <arn>` · classic: `aws elb delete-load-balancer --load-balancer-name <name>` |
| EC2 instance | `aws ec2 terminate-instances --instance-ids <i-...>` |
| EKS cluster | delete node group first: `aws eks delete-nodegroup --cluster-name dojo-dev-aws --nodegroup-name default`, then `aws eks delete-cluster --name dojo-dev-aws` |
| RDS instance | `aws rds delete-db-instance --db-instance-identifier <id> --skip-final-snapshot` |
| VPC | delete it in the VPC console (it removes subnets/routes/IGW with it) once nothing above remains |

Then re-run `bash scripts/verify-clean.sh aws`.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `AWS account ID not allowed` | `AWS_PROFILE` points at another account - re-check step 1.2 |
| `ExpiredToken` / `SSO session has expired` mid-run | `aws sso login --profile dojo-sandbox`, then re-run the same `make` command (state is safe) |
| `VcpuLimitExceeded` / `AddressLimitExceeded` | raise the quota (step 1.3) or destroy other test resources |
| `UnsupportedAvailabilityZoneException` (EKS) | pin zones: add `zones = ["ap-southeast-1a", "ap-southeast-1b"]` inside `clouds.aws` |
| `DependencyViolation` deleting subnet/VPC | something outside OpenTofu (EKS load balancer, ENI) is still attached - step 7.1, wait 2-3 min, destroy again |
| Smoke test FAIL | `aws ec2 get-console-output --instance-id <id> --latest` - check cloud-init / nginx |

## Cost

Approximate on-demand list prices, Singapore, checked Nov 2026 (EKS, NAT, public IPv4, t3.small verified; ALB approximate). Confirm with the [AWS Pricing Calculator](https://calculator.aws/).

| Phase | Hourly-billed resources | ~USD/h |
| --- | --- | --- |
| 1 | NAT gateway 0.059 (+0.045/GB) · 3 public IPv4 0.015 · ALB ~0.025 + LCU · t3.small 0.0264 · 20 GB gp3 ~0.003 | **~0.13** |
| 2 | EKS control plane 0.10 · 1 spot t3.medium node + 50 GB gp3 | **+~0.13** |
| 3 | RDS db.t4g.micro + 20 GB gp3 · ECR storage (cents/GB-month) | **+~0.03** |
