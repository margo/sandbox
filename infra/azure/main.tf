############################
# Resource group
############################

resource "azurerm_resource_group" "this" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

############################
# Virtual network and subnets
#
#   AzureBastionSubnet  Bastion (the only entry point, reached via the Azure portal)
#   snet-wfm            WFM VM      - outbound internet through the NAT gateway
#   snet-mgmt           Windows VM  - no internet in or out
#   snet-device         Device VM   - outbound internet through the NAT gateway
############################

resource "azurerm_virtual_network" "this" {
  name                = "vnet-${var.name_prefix}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  address_space       = [var.vnet_address_space]
  tags                = var.tags
}

# The name must be exactly "AzureBastionSubnet". No NSG is attached to it on purpose:
# Azure Bastion needs a specific set of rules there and is only reachable through the
# Azure portal (443) in this setup.
resource "azurerm_subnet" "bastion" {
  name                 = "AzureBastionSubnet"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [var.bastion_subnet_prefix]
}

resource "azurerm_subnet" "wfm" {
  name                            = "snet-wfm"
  resource_group_name             = azurerm_resource_group.this.name
  virtual_network_name            = azurerm_virtual_network.this.name
  address_prefixes                = [var.wfm_subnet_prefix]
  default_outbound_access_enabled = false
}

resource "azurerm_subnet" "mgmt" {
  name                            = "snet-mgmt"
  resource_group_name             = azurerm_resource_group.this.name
  virtual_network_name            = azurerm_virtual_network.this.name
  address_prefixes                = [var.mgmt_subnet_prefix]
  default_outbound_access_enabled = false
}

resource "azurerm_subnet" "device" {
  name                            = "snet-device"
  resource_group_name             = azurerm_resource_group.this.name
  virtual_network_name            = azurerm_virtual_network.this.name
  address_prefixes                = [var.device_subnet_prefix]
  default_outbound_access_enabled = false
}

############################
# NAT gateway: outbound-only internet for the WFM and Device subnets
############################

resource "azurerm_public_ip" "nat" {
  name                = "pip-${var.name_prefix}-nat"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway" "this" {
  name                = "nat-${var.name_prefix}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  sku_name            = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway_public_ip_association" "this" {
  nat_gateway_id       = azurerm_nat_gateway.this.id
  public_ip_address_id = azurerm_public_ip.nat.id
}

resource "azurerm_subnet_nat_gateway_association" "wfm" {
  subnet_id      = azurerm_subnet.wfm.id
  nat_gateway_id = azurerm_nat_gateway.this.id
}

resource "azurerm_subnet_nat_gateway_association" "device" {
  subnet_id      = azurerm_subnet.device.id
  nat_gateway_id = azurerm_nat_gateway.this.id
}

############################
# Network security groups
#
# Azure's default rules allow all traffic inside the VNet, so every NSG ends with an
# explicit deny (priority 4000) that beats those defaults.
############################

locals {
  deny_all_inbound = {
    name        = "DenyAllInbound"
    priority    = 4000
    direction   = "Inbound"
    access      = "Deny"
    protocol    = "*"
    source      = "*"
    destination = "*"
    ports       = ["*"]
  }

  # WFM VM
  wfm_rules = [
    {
      name        = "AllowSshFromBastion"
      priority    = 100
      direction   = "Inbound"
      access      = "Allow"
      protocol    = "Tcp"
      source      = var.bastion_subnet_prefix
      destination = "*"
      ports       = ["22"]
    },
    {
      # Grafana 32000, Jaeger 32500, Prometheus 30900, Harbor 8443
      name        = "AllowUiFromWindowsVm"
      priority    = 110
      direction   = "Inbound"
      access      = "Allow"
      protocol    = "Tcp"
      source      = var.mgmt_subnet_prefix
      destination = "*"
      ports       = [for p in [32000, 32500, 30900, 8443] : tostring(p)]
    },
    {
      # Device to WFM: SSH 22 (the setup guide copies certificates with scp/ssh),
      # Symphony 8082 (NBI) and 8084 (Margo Management Interface), Harbor 8443, MIS, Jaeger collector 30417,
      # Prometheus remote-write 30909, Loki 32100
      name        = "AllowDevicePushToWfm"
      priority    = 120
      direction   = "Inbound"
      access      = "Allow"
      protocol    = "Tcp"
      source      = var.device_subnet_prefix
      destination = "*"
      ports       = [for p in [22, 8082, 8084, 8443, var.mis_port, 30417, 30909, 32100] : tostring(p)]
    },
    local.deny_all_inbound,
  ]

  # Windows VM: RDP from Bastion only, and no route to the internet.
  mgmt_rules = [
    {
      name        = "AllowRdpFromBastion"
      priority    = 100
      direction   = "Inbound"
      access      = "Allow"
      protocol    = "Tcp"
      source      = var.bastion_subnet_prefix
      destination = "*"
      ports       = ["3389"]
    },
    local.deny_all_inbound,
    {
      name        = "DenyInternetOutbound"
      priority    = 4000
      direction   = "Outbound"
      access      = "Deny"
      protocol    = "*"
      source      = "*"
      destination = "Internet"
      ports       = ["*"]
    },
  ]

  # Device VM: SSH from Bastion only.
  device_rules = [
    {
      name        = "AllowSshFromBastion"
      priority    = 100
      direction   = "Inbound"
      access      = "Allow"
      protocol    = "Tcp"
      source      = var.bastion_subnet_prefix
      destination = "*"
      ports       = ["22"]
    },
    local.deny_all_inbound,
  ]
}

resource "azurerm_network_security_group" "wfm" {
  name                = "nsg-${var.name_prefix}-wfm"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags

  dynamic "security_rule" {
    for_each = local.wfm_rules
    content {
      name                       = security_rule.value.name
      priority                   = security_rule.value.priority
      direction                  = security_rule.value.direction
      access                     = security_rule.value.access
      protocol                   = security_rule.value.protocol
      source_port_range          = "*"
      destination_port_range     = contains(security_rule.value.ports, "*") ? "*" : null
      destination_port_ranges    = contains(security_rule.value.ports, "*") ? null : security_rule.value.ports
      source_address_prefix      = security_rule.value.source
      destination_address_prefix = security_rule.value.destination
    }
  }
}

resource "azurerm_network_security_group" "mgmt" {
  name                = "nsg-${var.name_prefix}-mgmt"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags

  dynamic "security_rule" {
    for_each = local.mgmt_rules
    content {
      name                       = security_rule.value.name
      priority                   = security_rule.value.priority
      direction                  = security_rule.value.direction
      access                     = security_rule.value.access
      protocol                   = security_rule.value.protocol
      source_port_range          = "*"
      destination_port_range     = contains(security_rule.value.ports, "*") ? "*" : null
      destination_port_ranges    = contains(security_rule.value.ports, "*") ? null : security_rule.value.ports
      source_address_prefix      = security_rule.value.source
      destination_address_prefix = security_rule.value.destination
    }
  }
}

resource "azurerm_network_security_group" "device" {
  name                = "nsg-${var.name_prefix}-device"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags

  dynamic "security_rule" {
    for_each = local.device_rules
    content {
      name                       = security_rule.value.name
      priority                   = security_rule.value.priority
      direction                  = security_rule.value.direction
      access                     = security_rule.value.access
      protocol                   = security_rule.value.protocol
      source_port_range          = "*"
      destination_port_range     = contains(security_rule.value.ports, "*") ? "*" : null
      destination_port_ranges    = contains(security_rule.value.ports, "*") ? null : security_rule.value.ports
      source_address_prefix      = security_rule.value.source
      destination_address_prefix = security_rule.value.destination
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "wfm" {
  subnet_id                 = azurerm_subnet.wfm.id
  network_security_group_id = azurerm_network_security_group.wfm.id
}

resource "azurerm_subnet_network_security_group_association" "mgmt" {
  subnet_id                 = azurerm_subnet.mgmt.id
  network_security_group_id = azurerm_network_security_group.mgmt.id
}

resource "azurerm_subnet_network_security_group_association" "device" {
  subnet_id                 = azurerm_subnet.device.id
  network_security_group_id = azurerm_network_security_group.device.id
}

############################
# Azure Bastion: the only thing with a public IP that accepts inbound traffic
############################

resource "azurerm_public_ip" "bastion" {
  name                = "pip-${var.name_prefix}-bastion"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_bastion_host" "this" {
  name                = "bas-${var.name_prefix}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  sku                 = var.bastion_sku
  tags                = var.tags

  ip_configuration {
    name                 = "configuration"
    subnet_id            = azurerm_subnet.bastion.id
    public_ip_address_id = azurerm_public_ip.bastion.id
  }
}

############################
# Network interfaces (private IP only, no public IP on any VM)
############################

resource "azurerm_network_interface" "wfm" {
  name                = "nic-${var.name_prefix}-wfm"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.wfm.id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.wfm_private_ip
  }
}

resource "azurerm_network_interface" "mgmt" {
  name                = "nic-${var.name_prefix}-win"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.mgmt.id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.mgmt_private_ip
  }
}

resource "azurerm_network_interface" "device" {
  name                = "nic-${var.name_prefix}-device"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.device.id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.device_private_ip
  }
}

############################
# Virtual machines
############################

resource "azurerm_linux_virtual_machine" "wfm" {
  name                            = "vm-${var.name_prefix}-wfm"
  computer_name                   = "margo-wfm"
  location                        = azurerm_resource_group.this.location
  resource_group_name             = azurerm_resource_group.this.name
  size                            = var.wfm_vm_size
  admin_username                  = var.admin_username
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.wfm.id]
  tags                            = var.tags

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.ssh_public_key
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_type
    disk_size_gb         = var.wfm_os_disk_size_gb
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}

resource "azurerm_linux_virtual_machine" "device" {
  name                            = "vm-${var.name_prefix}-device"
  computer_name                   = "margo-device"
  location                        = azurerm_resource_group.this.location
  resource_group_name             = azurerm_resource_group.this.name
  size                            = var.device_vm_size
  admin_username                  = var.admin_username
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.device.id]
  tags                            = var.tags

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.ssh_public_key
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_type
    disk_size_gb         = var.device_os_disk_size_gb
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}

# Generated here so no password has to be written in a file. It is stored in the
# Terraform state and shown only by `terraform output -raw windows_admin_password`.
resource "random_password" "windows" {
  length           = 24
  special          = true
  override_special = "!#%*-_+"
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
}

resource "azurerm_windows_virtual_machine" "mgmt" {
  name                  = "vm-${var.name_prefix}-win"
  computer_name         = "margo-win"
  location              = azurerm_resource_group.this.location
  resource_group_name   = azurerm_resource_group.this.name
  size                  = var.windows_vm_size
  admin_username        = var.windows_admin_username
  admin_password        = random_password.windows.result
  network_interface_ids = [azurerm_network_interface.mgmt.id]
  tags                  = var.tags

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_type
    disk_size_gb         = var.windows_os_disk_size_gb
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = var.windows_image_sku
    version   = "latest"
  }
}
