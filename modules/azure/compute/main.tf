# Azure compute: Ubuntu 24.04 Linux VMs (no public IPs) behind an NSG.
terraform {
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = ">= 4.0" }
    tls     = { source = "hashicorp/tls", version = ">= 4.0" }
  }
}

# Azure requires an SSH key on Linux VMs. When none is supplied we generate one;
# it is stored in state, so enable state encryption (see README) or pass your own.
resource "tls_private_key" "ssh" {
  count     = var.ssh_public_key == null ? 1 : 0
  algorithm = "RSA"
  rsa_bits  = 4096
}

locals {
  ssh_public_key = var.ssh_public_key != null ? var.ssh_public_key : tls_private_key.ssh[0].public_key_openssh
}

resource "azurerm_network_security_group" "vm" {
  name                = "${var.name}-vm-nsg"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  security_rule {
    name                       = "allow-app-from-lb-clients"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = tostring(var.app_port)
    source_address_prefixes    = var.allowed_cidrs
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_interface" "this" {
  count               = var.instance_count
  name                = "${var.name}-vm-${count.index + 1}-nic"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_network_interface_security_group_association" "this" {
  count                     = var.instance_count
  network_interface_id      = azurerm_network_interface.this[count.index].id
  network_security_group_id = azurerm_network_security_group.vm.id
}

# COST: billed per minute while running (deallocate to stop compute charges).
resource "azurerm_linux_virtual_machine" "this" {
  count                           = var.instance_count
  name                            = "${var.name}-vm-${count.index + 1}"
  location                        = var.location
  resource_group_name             = var.resource_group_name
  size                            = var.vm_size
  zone                            = length(var.zones) > 0 ? var.zones[count.index % length(var.zones)] : null
  admin_username                  = "azureuser"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.this[count.index].id]
  custom_data                     = base64encode(var.user_data)
  tags                            = var.tags

  admin_ssh_key {
    username   = "azureuser"
    public_key = local.ssh_public_key
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = var.disk_size_gb
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  lifecycle {
    ignore_changes = [custom_data]
  }
}
