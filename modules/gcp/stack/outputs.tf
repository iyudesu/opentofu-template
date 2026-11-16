# Common stack outputs - same shape for every cloud.
output "summary" {
  value = {
    cloud  = "gcp"
    region = var.region
    zones  = var.zones
    sizes  = { vm = local.vm_type, node = local.node_type, db = local.db_type }
    network = {
      id                  = module.network.network_id
      cidr                = module.network.cidr
      public_subnet_ids   = []
      private_subnet_ids  = [module.network.private_subnet_id]
      database_subnet_ids = []
      egress_ips          = [] # Cloud NAT AUTO_ONLY allocates IPs dynamically
    }
    compute = var.features.compute ? {
      instance_ids = module.compute[0].instance_ids
      private_ips  = module.compute[0].private_ips
    } : null
    load_balancer = var.features.load_balancer ? {
      address = module.load_balancer[0].address
      url     = module.load_balancer[0].url
    } : null
    kubernetes = var.features.kubernetes ? {
      name               = module.kubernetes[0].name
      endpoint           = module.kubernetes[0].endpoint
      kubeconfig_command = module.kubernetes[0].kubeconfig_command
    } : null
    database = var.features.database ? {
      endpoint           = module.database[0].endpoint
      port               = module.database[0].port
      username           = module.database[0].username
      password_reference = "tofu output -json database_passwords | jq -r .gcp"
    } : null
    registry = var.features.registry ? {
      url          = module.registry[0].url
      repositories = module.registry[0].repository_urls
    } : null
  }
}

output "database_password" {
  value     = var.features.database ? module.database[0].password : null
  sensitive = true
}
