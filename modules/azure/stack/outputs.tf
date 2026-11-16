# Common stack outputs - same shape for every cloud.
output "summary" {
  value = {
    cloud  = "azure"
    region = var.region
    zones  = var.zones
    sizes  = { vm = local.vm_type, node = local.node_type, db = local.db_type }
    network = {
      id                  = module.network.vnet_id
      cidr                = module.network.vnet_cidr
      public_subnet_ids   = [module.network.subnet_ids["public"]]
      private_subnet_ids  = [module.network.subnet_ids["private"], module.network.subnet_ids["aks"]]
      database_subnet_ids = [module.network.subnet_ids["database"]]
      egress_ips          = module.network.nat_public_ips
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
      password_reference = "tofu output -json database_passwords | jq -r .azure"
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
