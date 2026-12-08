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