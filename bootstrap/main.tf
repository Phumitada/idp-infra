terraform {
  required_version = ">= 1.10" 
  required_providers {
    azurerm = {
        source = "hashicorp/azurerm"
        version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {}
}

data "azurerm_client_config" "current" {
  # Read only doest create anything,To ask the azure that if anyone is logging in now so its can collect user ID to use to give permission role
} 

resource "azurerm_resource_group" "tfstate" {
  name = "rg-tfstate"
  location = "eastasia"
  tags = {
    purpose = "terraform-state"
    managed_by = "terraform"
  }
}

resource "azurerm_storage_account" "tfstate" {
  name                     = "sthamtfstate" # Have to be unique because of url thing
  resource_group_name      = azurerm_resource_group.tfstate.name
  location                 = azurerm_resource_group.tfstate.location
  account_tier             = "Standard"
  account_replication_type = "LRS"

  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false

  blob_properties {
    versioning_enabled = true
  }

  lifecycle {
    prevent_destroy = true
  }

  tags = {
    purpose    = "terraform-state"
    managed_by = "terraform"
  }
}

resource "azurerm_storage_container" "tfstate" {
  name = "tfstate"
  storage_account_id = azurerm_storage_account.tfstate.id
  container_access_type = "private" # Cannot open if permission doest match
}

resource "azurerm_role_assignment" "state_access" { # Give my self a permission for state management
  scope = azurerm_storage_account.tfstate.id # Of what kind of resource
  role_definition_name = "Storage Blob Data Contributor" # What role
  principal_id         = data.azurerm_client_config.current.object_id # ID that can be collected by data block
} # อ่านเป็นประโยคได้ว่า: ให้ [ใคร] ได้ role [อะไร] บน [ของชิ้นไหน] ซึ่งเป็นรูปแบบของการมอบสิทธิ์ใน Azure

output "storage_account_name" {
  value = azurerm_storage_account.tfstate.name
} # After apply this block will give the storage_account name as output to use in another or other purpose