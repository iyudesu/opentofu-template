# Runbook - Azure: provision and destroy (dev)

Builds the template's Azure stack in **southeastasia (Singapore)** from a clean laptop, proves it works, then removes **everything** so nothing keeps billing.

| | |
| --- | --- |
| Time | ~45 min for phase 1 + destroy; +30 min per optional phase |
| Cost while it exists | phase 1 **~USD 0.13/h** · +AKS nodes **~USD 0.10/h** · +PostgreSQL/ACR **~USD 0.03/h** (details in [Cost](#cost)) |
| State | local, in workspace `azure` (`envs/dev/terraform.tfstate.d/azure/`) |
| Everything lands in | resource group **`dojo-dev-az-rg`** (+ AKS node group `MC_dojo-dev-az-rg_*` in phase 2) |
| Use | a sandbox subscription you can delete things in |

Labels: **[FREE]** nothing is created · **[COSTS]** billing starts or continues · **[STOPS COST]** removes resources.
Run every command from the repo root unless the block starts with `cd`.

---

## 0. Tools (once)  [FREE]

```bash
brew install opentofu jq azure-cli kubectl
tofu version    # >= 1.9
az version
```

## 1. Profile and credentials  [FREE]

Azure has no named "profiles": the CLI login **plus the selected subscription** is the profile, and OpenTofu reuses that login.

### 1.1 Log in and pick the sandbox subscription

```bash
az login                                   # browser; add --tenant <tenant-id> if you belong to several tenants
az account list -o table                   # find the sandbox subscription
az account set --subscription "<sandbox subscription name or id>"
az account show -o table                   # confirm: right name, State = Enabled
export SUB_ID=$(az account show --query id -o tsv)
```

### 1.2 Check your role  [FREE]

The template creates **role assignments** (AKS network + kubelet identity, ACR pull) and, in prod, delete locks, so **Contributor alone is not enough**.

```bash
az role assignment list --assignee "$(az ad signed-in-user show --query id -o tsv)" \
  --scope "/subscriptions/$SUB_ID" --include-inherited --query "[].roleDefinitionName" -o tsv
# need: Owner   (or Contributor + User Access Administrator / Role Based Access Control Administrator)
```

### 1.3 Pre-flight checks  [FREE]

```bash
# Register the resource providers the template uses (one-off, free)
for ns in Microsoft.Network Microsoft.Compute Microsoft.ContainerService \
          Microsoft.ManagedIdentity Microsoft.DBforPostgreSQL Microsoft.ContainerRegistry; do
  az provider register --namespace "$ns"
done
az provider show --namespace Microsoft.ContainerService --query registrationState -o tsv   # Registered

# VM sizes offered to your subscription in the region (restrictions must be [])
az vm list-skus --location southeastasia --size Standard_B2 --query "[].{size:name, restrictions:restrictions[].reasonCode}" -o table
# vCPU quota (phase 1 uses 2, phase 2 adds 2)
az vm list-usage --location southeastasia -o table | grep -iE "Total Regional vCPUs|Standard BS Family"
```

### 1.4 Budget alert (once per subscription, free)

Portal -> **Cost Management** -> **Budgets** -> **Add**: scope = the sandbox subscription, monthly, USD 10, alert at 50 % actual to your email.

---

## 2. Configure this run  [FREE]

```bash
export MYIP=$(curl -s https://checkip.amazonaws.com)
cat > envs/dev/azure.local.tfvars <<EOF
clouds = {
  azure = {
    region       = "southeastasia"
    network_cidr = "10.11.0.0/16"
    account_id   = "${SUB_ID}"   # subscription the provider will use
  }
}
features = {
  kubernetes = false   # phase 2: true
  database   = false   # phase 3: true
  registry   = false   # phase 3: true
}
admin_cidrs = ["${MYIP}/32"]
EOF
cat envs/dev/azure.local.tfvars

cd envs/dev
tofu init
tofu workspace select -or-create azure      # -> Switched to workspace "azure"
cd ../..
```

## 3. Plan  [FREE]

```bash
make plan ENV=dev VARFILE=azure.local.tfvars
```

Expected: `Plan: 23 to add, 0 to change, 0 to destroy.` and in the cost report:

```text
  [azure]
     1 x azurerm_lb (Standard LB)
     1 x azurerm_linux_virtual_machine (VM)
     1 x azurerm_nat_gateway (NAT gateway)
     2 x azurerm_public_ip (public IP)
```

## 4. Provision phase 1 - network + VM + load balancer  [COSTS]

```bash
make apply ENV=dev            # type "dev" to confirm, if error mismatch -> delete terraform.tfvars temporarily
```

~5-8 min. Expected: `Apply complete! Resources: 23 added, 0 changed, 0 destroyed.`

```bash
(cd envs/dev && tofu output endpoints)
make smoke ENV=dev
#   [azure] PASS - <h1>dojo / dev / azure</h1>
```

Look inside the VM without SSH or a public IP:

```bash
az vm run-command invoke --resource-group dojo-dev-az-rg --name dojo-dev-az-vm-1 \
  --command-id RunShellScript --scripts "systemctl is-active nginx; curl -s localhost | head -3"
```

The template generated an SSH key for the VM (no `ssh_public_key` given); it is in the state - another reason to destroy the state with the run.

## 5. Phase 2 (optional) - Kubernetes (AKS)  [COSTS]

```bash
sed -i '' -E 's/(kubernetes)( *)= false/\1\2= true/' envs/dev/azure.local.tfvars   # Linux: sed -i -E ...
make plan ENV=dev VARFILE=azure.local.tfvars    # expect: Plan: 5 to add, 0 to change, 0 to destroy.
make apply ENV=dev                              # AKS ~6-10 min
az aks get-credentials --resource-group dojo-dev-az-rg --name dojo-dev-az-aks
kubectl get nodes                               # 1 node Ready
```

AKS runs on the **Free tier** in dev (no control-plane fee); you pay for the node VM. `Service type=LoadBalancer` and PVCs create public IPs / disks in `MC_dojo-dev-az-rg_*` - delete them before destroying (step 7.1).

## 6. Phase 3 (optional) - database + registry  [COSTS]

```bash
sed -i '' -E 's/(database|registry)( *)= false/\1\2= true/' envs/dev/azure.local.tfvars
make plan ENV=dev VARFILE=azure.local.tfvars    # expect: Plan: 9 to add, 0 to change, 0 to destroy.
make apply ENV=dev                              # PostgreSQL Flexible Server ~10-15 min
(cd envs/dev && tofu output -json clouds | jq '.azure.database, .azure.registry')
(cd envs/dev && tofu output -json database_passwords | jq -r .azure)
az acr login --name "$(cd envs/dev && tofu output -json clouds | jq -r '.azure.registry.url' | cut -d. -f1)"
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
make destroy ENV=dev VARFILE=azure.local.tfvars    # type "yes"
```

~8-15 min (AKS and PostgreSQL are the slow ones). Expected: `Destroy complete! Resources: 23 destroyed.` (28 after phase 2, 37 after phase 3). Deleting the resource group also removes the AKS `MC_*` group.

### 7.3 Prove the state is empty and remove the run's files

```bash
cd envs/dev
tofu state list                    # prints nothing ("No state file was found" also means empty)
tofu workspace select default
tofu workspace delete azure        # refuses if anything is still in the state
rm -f azure.local.tfvars tfplan plan.json
cd ../..
```

### 7.4 Prove the subscription is clean  [FREE]

```bash
bash scripts/verify-clean.sh azure
```

Expected last line: `CLEAN - nothing from dojo-dev-az is left in azure.` The auto-created `NetworkWatcherRG` is free and shared - leave it.

### 7.5 Sign out

```bash
az logout
unset SUB_ID MYIP
```

---

## If something is left

Everything the template creates is inside `dojo-dev-az-rg` (and AKS's `MC_*` group), so the reliable wipe is deleting the groups (**[STOPS COST]**, irreversible):

```bash
az group delete --name dojo-dev-az-rg --yes
for g in $(az group list --query "[?starts_with(name, 'MC_dojo-dev-az-rg')].name" -o tsv); do az group delete --yes --name "$g"; done
```

If a lock blocks it (only prod creates locks): `az lock list --resource-group dojo-dev-az-rg -o table`, then `az lock delete --name <lock> --resource-group dojo-dev-az-rg`.
If you deleted things outside OpenTofu, drop the stale state with `cd envs/dev && tofu workspace select default && tofu workspace delete -force azure`.
Then re-run `bash scripts/verify-clean.sh azure`.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `AuthorizationFailed ... roleAssignments/write` | You are only Contributor - see step 1.2 |
| `MissingSubscriptionRegistration` | Run the provider registration loop (step 1.3) and wait until `Registered` |
| `SkuNotAvailable` / `QuotaExceeded` | Pick another size: add `instance_types = { vm = "Standard_B2ls_v2", node = "Standard_D2s_v5" }` inside `clouds.azure`, or another region |
| PostgreSQL create fails with a location / offer restriction | Some subscription types cannot create Flexible Server in every region - destroy, set `region = "eastasia"` in the settings file, start again |
| `az login` token expired mid-run | `az login` again, then re-run the same `make` command |
| Smoke test FAIL | `az vm run-command invoke ... --scripts "cloud-init status --long; systemctl status nginx --no-pager"` |

## Cost

Approximate Azure list prices for southeastasia (Azure's pricing pages render prices client-side, so these could not be re-verified on the day this was written - confirm with the [Azure pricing calculator](https://azure.microsoft.com/pricing/calculator/)).

| Phase | Hourly-billed resources | ~USD/h |
| --- | --- | --- |
| 1 | NAT gateway ~0.045 (+~0.045/GB) · 2 Standard public IPs ~0.01 · Standard LB ~0.025 · VM Standard_B2s ~0.05 · 30 GB StandardSSD | **~0.13** |
| 2 | AKS Free tier 0 · 1 node Standard_B2ms + 64 GB OS disk | **+~0.10** |
| 3 | PostgreSQL B_Standard_B1ms + 32 GB · ACR Basic (~USD 0.17/day) | **+~0.03** |
