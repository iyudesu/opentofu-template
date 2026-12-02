# Zero-cost unit tests for the AWS stack: every provider call is mocked,
# no credentials are needed and nothing is created in AWS.
#   cd modules/aws/stack && tofu init -backend=false && tofu test

# The AWS provider still validates ARN formats on mocked values, so resources
# whose ARNs feed other resources get well-formed fake ARNs.
mock_provider "aws" {
  mock_data "aws_ssm_parameter" {
    defaults = { value = "ami-0123456789abcdef0" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/mock-role" }
  }

  mock_resource "aws_lb" {
    defaults = {
      arn      = "arn:aws:elasticloadbalancing:ap-southeast-1:111111111111:loadbalancer/app/mock/0123456789abcdef"
      dns_name = "mock-alb.ap-southeast-1.elb.amazonaws.com"
    }
  }

  mock_resource "aws_lb_target_group" {
    defaults = { arn = "arn:aws:elasticloadbalancing:ap-southeast-1:111111111111:targetgroup/mock/0123456789abcdef" }
  }

  mock_resource "aws_eks_cluster" {
    defaults = {
      arn      = "arn:aws:eks:ap-southeast-1:111111111111:cluster/mock"
      endpoint = "https://MOCK.gr7.ap-southeast-1.eks.amazonaws.com"
    }
  }

  mock_resource "aws_ecr_repository" {
    defaults = { repository_url = "111111111111.dkr.ecr.ap-southeast-1.amazonaws.com/mock" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address = "mock-db.abcdefghij.ap-southeast-1.rds.amazonaws.com"
      port    = 5432
    }
  }
}

variables {
  name         = "dojo-dev-aws"
  environment  = "dev"
  region       = "ap-southeast-1"
  zones        = ["ap-southeast-1a", "ap-southeast-1b"]
  network_cidr = "10.10.0.0/16"
  user_data    = "#!/bin/bash\necho hello"
  admin_cidrs  = ["203.0.113.10/32"]
  features = {
    nat_gateway   = true
    compute       = true
    load_balancer = true
    kubernetes    = true
    database      = true
    registry      = true
  }
  profile = {
    vm_size               = "small"
    vm_count              = 2
    node_size             = "small"
    node_min              = 1
    node_max              = 2
    node_desired          = 1
    spot_nodes            = true
    db_size               = "small"
    db_storage_gb         = 20
    high_availability     = false
    deletion_protection   = false
    backup_retention_days = 1
  }
}

run "all_features_dev_profile" {
  command = apply

  assert {
    condition     = length(module.network.private_subnet_ids) == 2
    error_message = "Expected one private subnet per zone."
  }
  assert {
    condition     = length(module.network.nat_public_ips) == 1
    error_message = "Non-HA profile must use a single NAT gateway."
  }
  assert {
    condition     = length(module.compute[0].instance_ids) == 2
    error_message = "vm_count not honoured."
  }
  assert {
    condition     = output.summary.sizes.vm == "t3.small" && output.summary.sizes.db == "db.t4g.micro"
    error_message = "t-shirt size mapping is wrong."
  }
  assert {
    condition     = output.summary.load_balancer.url == "http://mock-alb.ap-southeast-1.elb.amazonaws.com"
    error_message = "LB URL output is wrong."
  }
  assert {
    condition     = module.kubernetes[0].kubeconfig_command == "aws eks update-kubeconfig --region ap-southeast-1 --name dojo-dev-aws"
    error_message = "kubeconfig command is wrong."
  }
  assert {
    condition     = output.summary.registry.url == "111111111111.dkr.ecr.ap-southeast-1.amazonaws.com"
    error_message = "Registry host output is wrong."
  }
}

run "prod_profile_is_highly_available_and_protected" {
  command = plan

  variables {
    zones = ["ap-southeast-1a", "ap-southeast-1b", "ap-southeast-1c"]
    profile = {
      vm_size               = "medium"
      vm_count              = 2
      node_size             = "large"
      node_min              = 3
      node_max              = 6
      node_desired          = 3
      spot_nodes            = false
      db_size               = "large"
      db_storage_gb         = 100
      high_availability     = true
      deletion_protection   = true
      backup_retention_days = 7
    }
  }

  assert {
    condition     = length(module.network.nat_public_ips) == 3
    error_message = "HA profile must create one NAT gateway per AZ."
  }
  assert {
    condition     = module.database[0] != null && output.summary.sizes.db == "db.m6g.large"
    error_message = "Prod DB size mapping is wrong."
  }
}

run "core_only_without_optional_blocks" {
  command = plan

  variables {
    features = {
      nat_gateway   = false
      compute       = false
      load_balancer = false
      kubernetes    = false
      database      = false
      registry      = false
    }
  }

  assert {
    condition     = output.summary.compute == null && output.summary.kubernetes == null && output.summary.database == null
    error_message = "Disabled features must not create anything."
  }
  assert {
    condition     = length(module.network.nat_public_ips) == 0
    error_message = "nat_gateway=false must not create NAT gateways."
  }
}

run "sku_overrides_win" {
  command = plan

  variables {
    instance_types = { vm = "t3a.micro" }
  }

  assert {
    condition     = output.summary.sizes.vm == "t3a.micro"
    error_message = "instance_types override ignored."
  }
}
