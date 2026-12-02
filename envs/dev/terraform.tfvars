# ---------------------------------------------------------------------------
# DEV - Shared development. Cheapest profile (spot nodes, single NAT); safe to destroy any time.
# Sizing comes from the "dev" profile in modules/platform/profiles.tf; override single
# fields with profile_overrides below.
#
# CIDR plan: 10.<env*10 + cloud>.0.0/16  (env: dev=1 sit=2 uat=3 prod=4;
#            cloud: aws=0 azure=1 gcp=2 tencentcloud=3) - no overlaps, so
#            clouds/environments can be peered or VPN-connected later.
# ---------------------------------------------------------------------------

project = "dojo"

# Declared clouds get a provider (credentials needed); ENABLED ones get resources.
#   add a cloud    : uncomment its block            -> tofu apply
#   remove a cloud : set enabled = false            -> tofu apply (destroys it)
#                    then delete/comment the block  -> tofu apply (drops provider)
clouds = {
  aws = {
    enabled      = true
    region       = "ap-southeast-1"
    network_cidr = "10.10.0.0/16"
    # account_id = "123456789012" # recommended: blocks applies to any other AWS account
  }

  # azure = {
  #   region       = "southeastasia"
  #   network_cidr = "10.11.0.0/16"
  #   account_id   = "00000000-0000-0000-0000-000000000000" # subscription ID (required when enabled)
  # }

  # gcp = {
  #   region       = "asia-southeast1"
  #   network_cidr = "10.12.0.0/16"
  #   account_id   = "my-gcp-project-dev" # project ID (required when enabled)
  # }

  # tencentcloud = {
  #   region             = "ap-bangkok"
  #   network_cidr       = "10.13.0.0/16"
  #   kubernetes_version = "1.32.2" # check: tccli tke DescribeVersions --region ap-bangkok
  # }
}

# Building blocks for every enabled cloud (override per cloud with
# clouds.<name>.features = { kubernetes = false }).
features = {
  nat_gateway   = true
  compute       = true
  load_balancer = true
  kubernetes    = true
  database      = false # optional extra - turn on when the app needs it
  registry      = false # optional extra - turn on when the app needs it
}

# Kubernetes API endpoints accept only these source CIDRs.
# 203.0.113.0/24 is a documentation range: REPLACE it with your office/VPN egress IP.
admin_cidrs = ["203.0.113.10/32"]

# profile_overrides = {
#   vm_count = 2
# }

tags = {
  owner       = "devops"
  cost_center = "platform"
}
