#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# READ-ONLY leftover check after `tofu destroy`. Creates and deletes nothing.
#
#   bash scripts/verify-clean.sh <aws|azure|gcp|tencentcloud> [env]
#
# Looks for anything this template creates (names start with
# <project>-<env>-<cloud>, e.g. dojo-dev-aws) plus the classic "still billing"
# orphans (unattached public IPs, Kubernetes-created load balancers, ...).
#
# Uses the same login as the runbook:
#   aws          AWS_PROFILE                      REGION default ap-southeast-1
#   azure        current `az account`             (whole subscription)
#   gcp          GCP_PROJECT or gcloud config     REGION default asia-southeast1
#   tencentcloud TENCENTCLOUD_PROFILE (tccli)     REGION default ap-bangkok
#
# Exit code: 0 = clean, 1 = leftovers found, 2 = some checks could not run.
# ---------------------------------------------------------------------------
set -uo pipefail

CLOUD="${1:-}"
ENV="${2:-dev}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="${PROJECT:-$(sed -nE 's/^project *= *"([a-z0-9]+)".*/\1/p' "$ROOT/envs/$ENV/terraform.tfvars" 2>/dev/null | head -1)}"
PROJECT="${PROJECT:-dojo}"

case "$CLOUD" in
  aws) SHORT=aws; REGION="${REGION:-ap-southeast-1}" ;;
  azure) SHORT=az ;;
  gcp) SHORT=gcp; REGION="${REGION:-asia-southeast1}" ;;
  tencentcloud) SHORT=tc; REGION="${REGION:-ap-bangkok}" ;;
  *) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
PREFIX="$PROJECT-$ENV-$SHORT"

LEFT=0; UNKNOWN=0
ERR="$(mktemp)"; trap 'rm -f "$ERR"' EXIT

# check <label> <function>: the function prints one leftover per line (nothing = clean).
check() {
  local label="$1"; shift
  local out rc
  out="$("$@" 2>"$ERR")"; rc=$?
  out="$(printf '%s\n' "$out" | tr '\t' '\n' | sed '/^[[:space:]]*$/d;/^None$/d')"
  if [ $rc -ne 0 ] || grep -qE 'did not succeed|^ERROR' "$ERR"; then
    printf '  \033[33m??\033[0m %-44s could not check: %s\n' "$label" "$(grep -vE 'Warning|ANSI_CSI_RE|^\s*$' "$ERR" | head -1 | cut -c1-110)"
    UNKNOWN=1
  elif [ -n "$out" ]; then
    printf '  \033[31mLEFT\033[0m %-42s\n' "$label"; printf '%s\n' "$out" | sed 's/^/         - /'
    LEFT=1
  else
    printf '  \033[32mOK\033[0m   %s\n' "$label"
  fi
}
# warn <label> <function>: same, but only informational (may not be ours).
warn() {
  local label="$1"; shift
  local out
  out="$("$@" 2>/dev/null | tr '\t' '\n' | sed '/^[[:space:]]*$/d;/^None$/d')"
  if [ -n "$out" ]; then
    printf '  \033[33mWARN\033[0m %-42s (billable if idle - confirm they are not yours to delete)\n' "$label"
    printf '%s\n' "$out" | sed 's/^/         - /'
  fi
}

# ---------------------------------------------------------------- AWS ------
aws_q() { aws --region "$REGION" --output text "$@"; }
aws_vpcs()     { aws_q ec2 describe-vpcs --filters "Name=tag:project,Values=$PROJECT" "Name=tag:environment,Values=$ENV" "Name=tag:cloud,Values=aws" --query 'Vpcs[].VpcId'; }
aws_nat()      { aws_q ec2 describe-nat-gateways --filter "Name=tag:project,Values=$PROJECT" "Name=tag:environment,Values=$ENV" "Name=state,Values=pending,available" --query 'NatGateways[].NatGatewayId'; }
aws_eips()     { aws_q ec2 describe-addresses --filters "Name=tag:project,Values=$PROJECT" "Name=tag:environment,Values=$ENV" --query 'Addresses[].PublicIp'; }
aws_alb()      { aws_q elbv2 describe-load-balancers --query "LoadBalancers[?starts_with(LoadBalancerName, '$PREFIX')].LoadBalancerName"; }
aws_ec2()      { aws_q ec2 describe-instances --filters "Name=tag:project,Values=$PROJECT" "Name=tag:environment,Values=$ENV" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[].Instances[].InstanceId'; }
aws_eks()      { aws_q eks list-clusters --query "clusters[?starts_with(@, '$PREFIX')]"; }
aws_rds()      { aws_q rds describe-db-instances --query "DBInstances[?starts_with(DBInstanceIdentifier, '$PREFIX')].DBInstanceIdentifier"; }
aws_ecr()      { aws_q ecr describe-repositories --query "repositories[?starts_with(repositoryName, '$PREFIX/')].repositoryName"; }
aws_k8s_owned(){ aws_q resourcegroupstaggingapi get-resources --tag-filters "Key=kubernetes.io/cluster/$PREFIX" --query 'ResourceTagMappingList[].ResourceARN'; }
aws_tagged()   { aws_q resourcegroupstaggingapi get-resources --tag-filters "Key=project,Values=$PROJECT" "Key=environment,Values=$ENV" "Key=cloud,Values=aws" --query 'ResourceTagMappingList[].ResourceARN'; }
aws_idle_eips(){ aws_q ec2 describe-addresses --query 'Addresses[?AssociationId==null].PublicIp'; }
aws_idle_vols(){ aws_q ec2 describe-volumes --filters Name=status,Values=available --query 'Volumes[].VolumeId'; }

# -------------------------------------------------------------- Azure ------
az_rg()      { [ "$(az group exists --name "$PREFIX-rg" -o tsv)" = "true" ] && echo "$PREFIX-rg"; return 0; }
az_mc()      { az group list --query "[?starts_with(name, 'MC_$PREFIX-rg')].name" -o tsv; }
az_tagged()  { az resource list --tag "project=$PROJECT" --query "[?tags.environment=='$ENV' && tags.cloud=='azure'].id" -o tsv; }
az_locks()   { az lock list --query "[?contains(id, '/resourceGroups/$PREFIX-rg/')].name" -o tsv; }
az_idle_ips(){ az network public-ip list --query "[?ipConfiguration==null].join('/', [resourceGroup, name])" -o tsv; }

# ---------------------------------------------------------------- GCP ------
gc() { gcloud --project "$GCP_PROJECT" "$@"; }
gcp_net()    { gc compute networks list --filter="name~^$PREFIX" --format='value(name)'; }
gcp_vm()     { gc compute instances list --filter="name~^$PREFIX OR labels.goog-k8s-cluster-name=$PREFIX" --format='value(name)'; }
gcp_fr()     { gc compute forwarding-rules list --filter="name~^$PREFIX" --format='value(name)'; }
gcp_addr()   { gc compute addresses list --filter="name~^$PREFIX" --format='value(name)'; }
gcp_nat()    { gc compute routers list --filter="name~^$PREFIX" --format='value(name)'; }
gcp_gke()    { gc container clusters list --filter="name~^$PREFIX" --format='value(name)'; }
gcp_sql()    { gc sql instances list --filter="name~^$PREFIX" --format='value(name)'; }
gcp_ar()     { gc artifacts repositories list --location="$REGION" --filter="name~$PREFIX" --format='value(name)'; }
gcp_disks()  { gc compute disks list --filter="-users:* AND (name~^$PREFIX OR labels.goog-k8s-cluster-name=$PREFIX)" --format='value(name)'; }
gcp_idle_ip(){ gc compute addresses list --filter="status=RESERVED" --format='value(name,region)'; }

# ------------------------------------------------------- Tencent Cloud ------
tc() { tccli "$@" --region "$REGION" ${TENCENTCLOUD_PROFILE:+--profile "$TENCENTCLOUD_PROFILE"}; }
tc_name() { # <service> <action> <array> <name-field>
  tc "$1" "$2" --Limit 100 | jq -r --arg p "$PREFIX" ".$3[]? | select((.$4 // \"\") | startswith(\$p)) | .$4"; }
tc_cvm()  { tc_name cvm DescribeInstances InstanceSet InstanceName; }
tc_nat()  { tc_name vpc DescribeNatGateways NatGatewaySet NatGatewayName; }
tc_eip()  { tc_name vpc DescribeAddresses AddressSet AddressName; }
tc_clb()  { tc_name clb DescribeLoadBalancers LoadBalancerSet LoadBalancerName; }
tc_tke()  { tc_name tke DescribeClusters Clusters ClusterName; }
tc_pg()   { tc_name postgres DescribeDBInstances DBInstanceSet DBInstanceName; }
tc_tcr()  { tc_name tcr DescribeInstances Registries RegistryName; }
tc_vpc()  { tc_name vpc DescribeVpcs VpcSet VpcName; }
tc_tagged() {
  tc tag DescribeResourcesByTags --Limit 100 \
    --TagFilters "[{\"TagKey\":\"project\",\"TagValue\":[\"$PROJECT\"]},{\"TagKey\":\"environment\",\"TagValue\":[\"$ENV\"]},{\"TagKey\":\"cloud\",\"TagValue\":[\"tencentcloud\"]}]" \
    | jq -r '.Rows[]? | "\(.ServiceType) \(.ResourceId)"'; }
tc_idle_eip()  { tc vpc DescribeAddresses --Limit 100 | jq -r '.AddressSet[]? | select(.AddressStatus=="UNBIND") | "\(.AddressIp) \(.AddressName // "")"'; }
tc_idle_disk() { tc cbs DescribeDisks --Limit 100 | jq -r '.DiskSet[]? | select(.DiskState=="UNATTACHED") | "\(.DiskId) \(.DiskName // "")"'; }

# ---------------------------------------------------------------------------
printf '\n\033[1mLeftover check: cloud=%s env=%s prefix=%s\033[0m\n' "$CLOUD" "$ENV" "$PREFIX"
case "$CLOUD" in
  aws)
    command -v aws >/dev/null || { echo "aws CLI not found"; exit 2; }
    echo "  account: $(aws sts get-caller-identity --query Account --output text 2>/dev/null || echo '?')  region: $REGION"
    check "EC2 instances"                   aws_ec2
    check "NAT gateways"                    aws_nat
    check "Elastic IPs (tagged)"            aws_eips
    check "Application load balancers"      aws_alb
    check "EKS clusters"                    aws_eks
    check "RDS instances"                   aws_rds
    check "ECR repositories"                aws_ecr
    check "VPCs"                            aws_vpcs
    check "Kubernetes-created LBs/volumes"  aws_k8s_owned
    check "Anything tagged by this env*"    aws_tagged
    warn  "Unassociated Elastic IPs (any)"  aws_idle_eips
    warn  "Unattached EBS volumes (any)"    aws_idle_vols
    echo "  * the tagging API can list just-deleted resources for a few minutes - re-run if only this line fails."
    ;;
  azure)
    command -v az >/dev/null || { echo "az CLI not found"; exit 2; }
    echo "  subscription: $(az account show --query '[name, id]' -o tsv 2>/dev/null | tr '\t' ' ' || echo '?')"
    check "Resource group $PREFIX-rg"       az_rg
    check "AKS node resource group (MC_*)"  az_mc
    check "Resources tagged by this env"    az_tagged
    check "Management locks"                az_locks
    warn  "Unattached public IPs (any)"     az_idle_ips
    ;;
  gcp)
    command -v gcloud >/dev/null || { echo "gcloud CLI not found"; exit 2; }
    GCP_PROJECT="${GCP_PROJECT:-$(gcloud config get-value project 2>/dev/null || true)}"
    [ -n "$GCP_PROJECT" ] || { echo "set GCP_PROJECT or 'gcloud config set project <id>'"; exit 2; }
    echo "  project: $GCP_PROJECT  region: $REGION"
    check "VM instances (incl. GKE nodes)"  gcp_vm
    check "GKE clusters"                    gcp_gke
    check "Cloud SQL instances"             gcp_sql
    check "Forwarding rules (LB)"           gcp_fr
    check "Static addresses"                gcp_addr
    check "Cloud Routers / NAT"             gcp_nat
    check "Artifact Registry repositories"  gcp_ar
    check "Unattached disks (ours / GKE)"   gcp_disks
    check "VPC networks"                    gcp_net
    warn  "Reserved but unused IPs (any)"   gcp_idle_ip
    ;;
  tencentcloud)
    command -v tccli >/dev/null || { echo "tccli not found"; exit 2; }
    command -v jq >/dev/null || { echo "jq not found"; exit 2; }
    echo "  tccli profile: ${TENCENTCLOUD_PROFILE:-default}  region: $REGION"
    check "CVM instances"                   tc_cvm
    check "NAT gateways"                    tc_nat
    check "EIPs (ours)"                     tc_eip
    check "CLB instances"                   tc_clb
    check "TKE clusters"                    tc_tke
    check "PostgreSQL instances"            tc_pg
    check "TCR instances"                   tc_tcr
    check "VPCs"                            tc_vpc
    check "Anything tagged by this env"     tc_tagged
    warn  "Unbound EIPs (any)"              tc_idle_eip
    warn  "Unattached cloud disks (any)"    tc_idle_disk
    ;;
esac

echo
if [ $UNKNOWN -ne 0 ]; then printf '\033[33mSome checks could not run (login / permissions?) - fix and re-run.\033[0m\n'; exit 2; fi
if [ $LEFT -ne 0 ]; then printf '\033[31mLEFTOVERS FOUND - see the runbook "If something is left" section.\033[0m\n'; exit 1; fi
printf '\033[32mCLEAN - nothing from %s is left in %s.\033[0m\n' "$PREFIX" "$CLOUD"
