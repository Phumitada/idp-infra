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