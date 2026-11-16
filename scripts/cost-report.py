#!/usr/bin/env python3
"""
Summarise what a plan would CREATE that costs money - BEFORE you apply.

  cd envs/dev
  tofu plan -out=tfplan && tofu show -json tfplan > plan.json
  python3 ../../scripts/cost-report.py plan.json

Reading a plan is free; this script makes no API calls. It classifies every
resource the plan would create / replace by how it is billed. It deliberately
does not print prices (they change and differ per region/account) - use the
cloud pricing calculators or `infracost breakdown --path .` for numbers.
"""
import json
import sys
from collections import Counter, defaultdict

HOURLY = {  # billed per hour/second while the resource EXISTS (even idle)
    "aws_instance": "EC2 VM", "aws_nat_gateway": "NAT gateway", "aws_lb": "ALB",
    "aws_eks_cluster": "EKS control plane", "aws_eks_node_group": "EKS nodes",
    "aws_db_instance": "RDS instance", "aws_eip": "public IPv4",
    "azurerm_linux_virtual_machine": "VM", "azurerm_nat_gateway": "NAT gateway",
    "azurerm_lb": "Standard LB", "azurerm_public_ip": "public IP",
    "azurerm_kubernetes_cluster": "AKS (nodes; Standard tier also control plane)",
    "azurerm_postgresql_flexible_server": "PostgreSQL server",
    "azurerm_container_registry": "ACR (daily fee)",
    "google_compute_instance": "VM", "google_compute_router_nat": "Cloud NAT",
    "google_compute_global_forwarding_rule": "LB forwarding rule",
    "google_container_cluster": "GKE cluster fee", "google_container_node_pool": "GKE nodes",
    "google_sql_database_instance": "Cloud SQL instance",
    "tencentcloud_instance": "CVM", "tencentcloud_nat_gateway": "NAT gateway",
    "tencentcloud_eip": "EIP", "tencentcloud_clb_instance": "CLB",
    "tencentcloud_kubernetes_cluster": "TKE management fee",
    "tencentcloud_kubernetes_node_pool": "TKE nodes",
    "tencentcloud_postgresql_instance": "PostgreSQL instance",
    "tencentcloud_tcr_instance": "TCR Enterprise",
}
USAGE = {  # billed by usage (storage, requests, data) - near zero when empty
    "aws_ecr_repository": "image storage", "google_artifact_registry_repository": "image storage",
    "tencentcloud_tcr_namespace": "image storage", "google_compute_global_address": "static IP (charged when unused)",
}


def main(path: str) -> int:
    plan = json.load(open(path))
    hourly, usage, free = defaultdict(Counter), defaultdict(Counter), Counter()
    deletes = []
    for rc in plan.get("resource_changes", []):
        actions = rc["change"]["actions"]
        if "delete" in actions:
            deletes.append(rc["address"])
        if "create" not in actions:
            continue
        cloud = rc["address"].split(".")[1].split("[")[0] if rc["address"].startswith("module.") else "-"
        t = rc["type"]
        if t in HOURLY:
            hourly[cloud][f"{t} ({HOURLY[t]})"] += 1
        elif t in USAGE:
            usage[cloud][f"{t} ({USAGE[t]})"] += 1
        else:
            free[t] += 1

    print("\n=== Billable while it EXISTS (hourly) - destroy when done testing ===")
    if not hourly:
        print("  none")
    for cloud, items in hourly.items():
        print(f"  [{cloud}]")
        for k, n in sorted(items.items()):
            print(f"    {n:>2} x {k}")
    print("\n=== Usage-based (small unless used) ===")
    if not usage:
        print("  none")
    for cloud, items in usage.items():
        for k, n in sorted(items.items()):
            print(f"    [{cloud}] {n:>2} x {k}")
    print(f"\n=== Free / config-only resources: {sum(free.values())} (VPCs, subnets, routes, SGs, IAM, ...) ===")
    if deletes:
        print("\n!!! This plan DESTROYS or REPLACES:")
        for d in deletes:
            print(f"    - {d}")
    total = sum(sum(c.values()) for c in hourly.values())
    print(f"\n{total} hourly-billed resource(s) will start costing money on apply.")
    print("Estimate with the cloud pricing calculators or: infracost breakdown --path .")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print(__doc__)
        sys.exit(2)
    sys.exit(main(sys.argv[1]))
