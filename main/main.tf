terraform {
  required_version = ">= 1.10"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }

  backend "azurerm" {
    resource_group_name  = "rg-tfstate"
    storage_account_name = "sthamtfstate"
    container_name       = "tfstate"
    key                  = "idp/terraform.tfstate"
    use_azuread_auth     = true
  }
}

provider "azurerm" {
  features {}
}

resource "azurerm_resource_group" "lab" {
  name     = "rg-idp-lab"
  location = "eastasia"

  tags = {
    project    = "idp-on-azure"
    managed_by = "terraform"
  }
}

# Setting up network

# Setting Vnet in this case is for idp project all of resource_group,location inherit from resource group that we have mentioned before
resource "azurerm_virtual_network" "idp" {
  name = "vnet-idp"
  location = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  address_space = ["10.0.0.0/16"]

  tags = {
    project = "idp-on-azure"
    managed_by = "terraform"
  }
}

# Setting snet in this case is creating snet for idp's vnet above but there is no location and tag 
# since snet can be inherit from vnet for location but in tag case is little differnet
resource "azurerm_subnet" "k3s" {
  name = "snet-k3s"
  resource_group_name = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.idp.name
  address_prefixes = ["10.0.1.0/24"]
  default_outbound_access_enabled = false
}

# Adding NSG for security in vnet and subnet we allow inbound of port 80(nginx) 22(k3s)
# This is the policy like blueprint and will be used in resource below
resource "azurerm_network_security_group" "k3s" {
  name = "nsg-k3s"
  location = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name

  security_rule {
    name                       = "allow-web"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "443"]
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "allow-admin"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["22", "6443"]
    source_address_prefix      = var.admin_ip
    destination_address_prefix = "*"
  }

  tags = {
    project    = "idp-on-azure"
    managed_by = "terraform"
  }
}

# This is what security_group made for and will be execute in this
resource "azurerm_subnet_network_security_group_association" "k3s" {
  subnet_id                 = azurerm_subnet.k3s.id
  network_security_group_id = azurerm_network_security_group.k3s.id
}

# Creating a public ip for k3s
resource "azurerm_public_ip" "k3s" {
  name                = "pip-k3s"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  allocation_method   = "Static"
  sku                 = "Standard"

  tags = {
    project    = "idp-on-azure"
    managed_by = "terraform"
  }
}

resource "azurerm_network_interface" "k3s" {
  name                = "nic-k3s"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name

  ip_configuration {
    name                          = "primary"
    subnet_id                     = azurerm_subnet.k3s.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.k3s.id
  }

  tags = {
    project    = "idp-on-azure"
    managed_by = "terraform"
  }
}

# If want to check ip again just type `terraform output k3s_public_ip` no need to apply
output "k3s_public_ip" {
  value = azurerm_public_ip.k3s.ip_address
}

# Creating and setting up the VM
resource "azurerm_linux_virtual_machine" "k3s" {
  name                            = "vm-k3s"
  location                        = azurerm_resource_group.lab.location
  resource_group_name             = azurerm_resource_group.lab.name
  size                            = "Standard_B2als_v2"
  admin_username                  = "azureuser"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.k3s.id]
  # Came from command in cloud-init.yaml
  custom_data = base64encode(templatefile("${path.module}/cloud-init.yaml.tftpl", {
    public_ip = azurerm_public_ip.k3s.ip_address
  }))

  admin_ssh_key {
    username   = "azureuser"
    public_key = file(pathexpand("~/.ssh/azure_idp.pub"))
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 30
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  tags = {
    project    = "idp-on-azure"
    managed_by = "terraform"
  }
}