terraform {
  required_version = ">= 1.6"
  required_providers {
    azurerm    = { source = "hashicorp/azurerm",     version = "~> 4.0" }
    databricks = { source = "databricks/databricks", version = "~> 1.50" }
    random     = { source = "hashicorp/random",      version = "~> 3.6" }
  }
  backend "azurerm" {
    resource_group_name  = "rg-tfstate"
    storage_account_name = "sttfstate12345"   # CHANGE ME: your state account
    container_name       = "tfstate"
    key                  = "datapipe-dev.tfstate"
    use_azuread_auth     = true
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
}

data "azurerm_client_config" "current" {}
