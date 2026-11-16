# Common stack outputs - same shape for every cloud.
output "summary" {
  value = {
    cloud  = "aws"
    region = var.region
    zones  = var.zones
    sizes  = { vm = local.vm_type, node = local.node_type, db = local.db_type }
    network = {
      id                  = module.network.vpc_id
      cidr                = module.network.vpc_cidr
      public_subnet_ids   = module.network.public_subnet_ids
      private_subnet_ids  = module.network.private_subnet_ids
      database_subnet_ids = module.network.database_subnet_ids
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
      password_reference = module.database[0].password_reference
    } : null
    registry = var.features.registry ? {
      url          = module.registry[0].url
      repositories = module.registry[0].repository_urls
    } : null
  }
}

output "database_password" {
  description = "AWS keeps the password in Secrets Manager (see summary.database.password_reference)."
  value       = null
  sensitive   = true
}
