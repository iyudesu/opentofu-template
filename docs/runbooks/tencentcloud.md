# Runbook - Tencent Cloud: provision and destroy (dev)

Builds the template's Tencent Cloud stack in **ap-bangkok** from a clean laptop, proves it works, then removes **everything** so nothing keeps billing.

| | |
| --- | --- |
| Time | ~45 min for phase 1 + destroy; +30-40 min per optional phase |
| Cost while it exists | phase 1 **~USD 0.10-0.15/h** (Standard NAT alone USD 0.043/h) · TKE / PostgreSQL / TCR extra (details in [Cost](#cost)) |
| State | local, in workspace `tencentcloud` (`envs/dev/terraform.tfstate.d/tencentcloud/`) |
| Use | a sandbox account or sub-account - **not** the account behind `dojo-tke-prod` / `dojo-tfstate-prod-*` |

Labels: **[FREE]** nothing is created · **[COSTS]** billing starts or continues · **[STOPS COST]** removes resources.
Run every command from the repo root unless the block starts with `cd`.

---

## 0. Tools (once)  [FREE]

```bash
brew install opentofu jq pipx kubectl
pipx install tccli            # Tencent Cloud CLI
tofu version                  # >= 1.9
tccli --version
```

## 1. Profile and credentials  [FREE]

### 1.1 Create an API key for a sub-user (console, once)

CAM console -> **Users** -> create a sub-user with **programmatic access**, and attach either `AdministratorAccess` (sandbox account only) or a scoped set such as `QcloudVPCFullAccess`, `QcloudCVMFullAccess`, `QcloudCLBFullAccess`, `QcloudTKEFullAccess`, `QcloudPostgreSQLFullAccess`, `QcloudTCRFullAccess`, `QcloudTagReadOnlyAccess`. Copy the **SecretId / SecretKey** (shown once).

### 1.2 Authorize the service roles (console, once per account)

Open the **TKE** console once and accept the prompt that authorizes the `TKE_QCSRole` service role (needed for phase 2). Do the same in the **TCR** console before phase 3. Without this, the cluster / registry creation fails with an authorization error.

### 1.3 Create a named tccli profile

```bash
tccli configure --profile dojo-sandbox
#   TENCENTCLOUD_SECRET_ID : <SecretId>
#   TENCENTCLOUD_SECRET_KEY: <SecretKey>      (typed here, so it never lands in shell history)
#   region                 : ap-bangkok
#   output                 : json
export TENCENTCLOUD_PROFILE=dojo-sandbox      # OpenTofu reads ~/.tccli/dojo-sandbox.* through this
tccli sts GetCallerIdentity --profile dojo-sandbox     # shows the account / sub-user you are using
```

Note: `tccli` itself ignores `TENCENTCLOUD_PROFILE` - always pass `--profile dojo-sandbox` to `tccli` commands.

### 1.4 Pre-flight checks  [FREE]

```bash
# Are the instance types the template uses sold in Bangkok? (want Status = SELL)
tccli cvm DescribeZoneInstanceConfigInfos --region ap-bangkok --profile dojo-sandbox \
  --Filters '[{"Name":"instance-type","Values":["S5.SMALL2","S5.MEDIUM4"]}]' \
  | jq -r '.InstanceTypeQuotaSet[] | "\(.Zone)  \(.InstanceType)  \(.Status)"'

# Is there an Ubuntu 24.04 public image? (the VM module picks the newest match)
tccli cvm DescribeImages --region ap-bangkok --profile dojo-sandbox --Limit 100 \
  --Filters '[{"Name":"image-type","Values":["PUBLIC_IMAGE"]}]' \
  | jq -r '.ImageSet[] | select(.ImageName | test("^Ubuntu Server 24.04")) | "\(.ImageId)  \(.ImageName)"'

# Which TKE versions can be created? (phase 2 - pick one for kubernetes_version)
tccli tke DescribeVersions --region ap-bangkok --profile dojo-sandbox | jq -r '.VersionInstanceSet[].Version'
```

If `S5.*` is not sold, choose types that are and set them in step 2 with `instance_types = { vm = "<type>", node = "<type>" }`.

### 1.5 Budget alert (once per account, free)

Billing Center -> **Budget management** -> create a monthly budget (e.g. USD 10) with an email alert at 50 %.

---

## 2. Configure this run  [FREE]

```bash
export MYIP=$(curl -s https://checkip.amazonaws.com)
cat > envs/dev/tencentcloud.local.tfvars <<EOF
clouds = {
  tencentcloud = {
    region             = "ap-bangkok"
    network_cidr       = "10.13.0.0/16"
    kubernetes_version = "1.32.2"   # one of the versions from step 1.4
    # instance_types   = { vm = "S5.SMALL2", node = "S5.MEDIUM4" }
  }
}
features = {
  kubernetes = false   # phase 2: true
  database   = false   # phase 3: true
  registry   = false   # phase 3: true
}
admin_cidrs = ["${MYIP}/32"]
EOF
cat envs/dev/tencentcloud.local.tfvars

cd envs/dev
tofu init
tofu workspace select -or-create tencentcloud   # -> Switched to workspace "tencentcloud"
cd ../..
```

## 3. Plan  [FREE]

```bash
make plan ENV=dev VARFILE=tencentcloud.local.tfvars
```

Expected: `Plan: 18 to add, 0 to change, 0 to destroy.` and in the cost report:

```text
  [tencentcloud]
     1 x tencentcloud_clb_instance (CLB)
     1 x tencentcloud_eip (EIP)
     1 x tencentcloud_instance (CVM)
     1 x tencentcloud_nat_gateway (NAT gateway)
```

The NAT gateway is created as a **Standard** NAT gateway (`nat_product_version = 2`, ~USD 0.043/h) - about a third of the provider's default Classic type.

## 4. Provision phase 1 - network + VM + load balancer  [COSTS]

```bash
make apply ENV=dev            # type "dev" to confirm
```

~3-6 min. Expected: `Apply complete! Resources: 18 added, 0 changed, 0 destroyed.`

```bash
(cd envs/dev && tofu output endpoints)
make smoke ENV=dev
#   [tencentcloud] PASS - <h1>dojo / dev / tencentcloud</h1>
```

The CVM has no public IP and no key pair; to look inside, use **OrcaTerm / VNC login** from the CVM console (reset the password there if needed).

## 5. Phase 2 (optional) - Kubernetes (TKE)  [COSTS]

```bash
sed -i '' -E 's/(kubernetes)( *)= false/\1\2= true/' envs/dev/tencentcloud.local.tfvars   # Linux: sed -i -E ...
make plan ENV=dev VARFILE=tencentcloud.local.tfvars   # expect: Plan: 7 to add, 0 to change, 0 to destroy.
make apply ENV=dev                                    # TKE ~10-15 min (cluster, node pool, endpoints)
CLUSTER_ID=$(tccli tke DescribeClusters --region ap-bangkok --profile dojo-sandbox \
  | jq -r '.Clusters[] | select(.ClusterName=="dojo-dev-tc") | .ClusterId')
tccli tke DescribeClusterKubeconfig --region ap-bangkok --profile dojo-sandbox \
  --ClusterId "$CLUSTER_ID" --IsExtranet true | jq -r .Kubeconfig > ~/.kube/dojo-dev-tc.yaml
KUBECONFIG=~/.kube/dojo-dev-tc.yaml kubectl get nodes     # 1 node Ready (spot S5.MEDIUM4)
```

`Service type=LoadBalancer` / Ingress (qcloud) and PVCs create **CLBs and CBS disks outside OpenTofu** - delete them before destroying (step 7.1).

## 6. Phase 3 (optional) - database + registry  [COSTS]

```bash
sed -i '' -E 's/(database|registry)( *)= false/\1\2= true/' envs/dev/tencentcloud.local.tfvars
make plan ENV=dev VARFILE=tencentcloud.local.tfvars   # expect: Plan: 9 to add, 0 to change, 0 to destroy.
make apply ENV=dev                                    # PostgreSQL ~10-15 min, TCR ~5 min
(cd envs/dev && tofu output -json clouds | jq '.tencentcloud.database, .tencentcloud.registry')
(cd envs/dev && tofu output -json database_passwords | jq -r .tencentcloud)
```

TCR public access is opened only for `admin_cidrs`; log in with `docker login <registry url>` using a TCR access token from the console.

---

## 7. Destroy - wipe everything  [STOPS COST]

### 7.1 Remove what Kubernetes created (only if you deployed something in phase 2)

```bash
export KUBECONFIG=~/.kube/dojo-dev-tc.yaml
kubectl get svc,ingress -A | grep -iE "LoadBalancer|qcloud"   # kubectl delete svc|ingress <name> -n <ns>
kubectl get pvc -A                                            # kubectl delete pvc <name> -n <ns>
unset KUBECONFIG
```

### 7.2 Destroy with OpenTofu

```bash
make destroy ENV=dev VARFILE=tencentcloud.local.tfvars    # type "yes"
```

~5-15 min (TKE and PostgreSQL are the slow ones). Expected: `Destroy complete! Resources: 18 destroyed.` (25 after phase 2, 34 after phase 3). The EIP is released, the TCR COS bucket is deleted, and pay-as-you-go CVMs are terminated (they do not go to the recycle bin).

### 7.3 Prove the state is empty and remove the run's files

```bash
cd envs/dev
tofu state list                          # prints nothing ("No state file was found" also means empty)
tofu workspace select default
tofu workspace delete tencentcloud       # refuses if anything is still in the state
rm -f tencentcloud.local.tfvars tfplan plan.json
cd ../..
rm -f ~/.kube/dojo-dev-tc.yaml
```

### 7.4 Prove the account is clean  [FREE]

```bash
bash scripts/verify-clean.sh tencentcloud     # uses TENCENTCLOUD_PROFILE
```

Expected last line: `CLEAN - nothing from dojo-dev-tc is left in tencentcloud.` Pay attention to `WARN Unbound EIPs` - an EIP that is not bound to anything **keeps billing**.

### 7.5 Sign out

```bash
rm -f ~/.tccli/dojo-sandbox.credential ~/.tccli/dojo-sandbox.configure
unset TENCENTCLOUD_PROFILE MYIP CLUSTER_ID
```

Then disable or delete the sub-user's API key in the CAM console if it was created only for this test.

---

## If something is left

Re-run `make destroy ENV=dev VARFILE=tencentcloud.local.tfvars` first. Otherwise delete directly (all **[STOPS COST]**, add `--region ap-bangkok --profile dojo-sandbox` to each):

| Leftover | Command |
| --- | --- |
| CLB (ours or created by TKE) | `tccli clb DeleteLoadBalancer --LoadBalancerIds '["lb-xxxx"]'` |
| NAT gateway | `tccli vpc DeleteNatGateway --NatGatewayId nat-xxxx` |
| Unbound EIP | `tccli vpc ReleaseAddresses --AddressIds '["eip-xxxx"]'` |
| CVM | `tccli cvm TerminateInstances --InstanceIds '["ins-xxxx"]'` |
| TKE cluster | `tccli tke DeleteCluster --ClusterId cls-xxxx --InstanceDeleteMode terminate` |
| PostgreSQL | isolate then delete in the PostgreSQL console (pay-as-you-go instances stop billing once isolated) |
| TCR / VPC | delete in the console once nothing above remains |

If you removed things outside OpenTofu, drop the stale state: `cd envs/dev && tofu workspace select default && tofu workspace delete -force tencentcloud`. Then re-run `bash scripts/verify-clean.sh tencentcloud`.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `Please set your secret_id and secret_key` | `TENCENTCLOUD_PROFILE` not exported in this shell (step 1.3) |
| `AuthFailure.UnauthorizedOperation` | the sub-user lacks a policy (step 1.1) |
| TKE / TCR create fails with a role / authorization error | authorize `TKE_QCSRole` / TCR service role in the console (step 1.2) |
| `ResourceInsufficient` / `InvalidParameterValue ... InstanceType` | the type is sold out or not offered - pick another from step 1.4 and set `instance_types` |
| `index out of range` on `images` | no Ubuntu 24.04 public image matched - check step 1.4 |
| TKE `cluster version not supported` | use a version printed by `tccli tke DescribeVersions` |
| Smoke test FAIL | open the CVM console -> VNC, run `cloud-init status --long; systemctl status nginx` |

## Cost

Tencent prices depend on account type (bill-by-IP vs bill-by-CVM) and promotions. Verified for Bangkok (Nov 2026): **Standard NAT gateway USD 0.043/h instance fee + USD 0.043 per CU** (list; website price 0.0365). Everything else below is a rough estimate - confirm with the [Tencent Cloud pricing calculator](https://buy.tencentcloud.com/price).

| Phase | Hourly-billed resources | ~USD/h |
| --- | --- | --- |
| 1 | Standard NAT 0.043 + CU · EIP (traffic) · CLB instance fee · CVM S5.SMALL2 · 50 GB premium disk | **~0.10-0.15** |
| 2 | TKE management fee (cluster level L5) · 1 spot S5.MEDIUM4 node + 50 GB disk | **+~0.05-0.10** |
| 3 | PostgreSQL 2 GB / 20 GB · TCR Enterprise basic (hourly) | **+~0.10** |
