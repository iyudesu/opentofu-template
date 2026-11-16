# AWS compute: Ubuntu 24.04 EC2 instances in private subnets.
# No SSH from the internet; shell access goes through SSM Session Manager.
terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = ">= 6.0" }
  }
}

# Canonical publishes the latest Ubuntu AMI per region in SSM (free lookup).
data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

resource "aws_security_group" "vm" {
  name_prefix = "${var.name}-vm-"
  description = "App VMs: app port from inside the VPC (ALB), all egress"
  vpc_id      = var.vpc_id
  tags        = merge(var.tags, { Name = "${var.name}-vm" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "app" {
  security_group_id = aws_security_group.vm.id
  description       = "App port from inside the VPC (load balancer)"
  ip_protocol       = "tcp"
  from_port         = var.app_port
  to_port           = var.app_port
  cidr_ipv4         = var.vpc_cidr
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.vm.id
  description       = "All egress (package installs via NAT)"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ---- IAM: SSM Session Manager instead of SSH keys -------------------------
resource "aws_iam_role" "vm" {
  name_prefix = "${var.name}-vm-"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.vm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "vm" {
  name_prefix = "${var.name}-vm-"
  role        = aws_iam_role.vm.name
}

# ---- Instances (COST: billed per second while running) --------------------
resource "aws_instance" "this" {
  count = var.instance_count

  ami                    = data.aws_ssm_parameter.ubuntu.value
  instance_type          = var.instance_type
  subnet_id              = var.subnet_ids[count.index % length(var.subnet_ids)]
  vpc_security_group_ids = [aws_security_group.vm.id]
  iam_instance_profile   = aws_iam_instance_profile.vm.name
  user_data              = var.user_data
  monitoring             = false

  metadata_options {
    http_tokens   = "required" # IMDSv2 only
    http_endpoint = "enabled"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.disk_size_gb
    encrypted   = true
  }

  tags = merge(var.tags, { Name = "${var.name}-vm-${count.index + 1}" })

  lifecycle {
    ignore_changes = [ami] # new AMI releases must not silently replace VMs
  }
}
