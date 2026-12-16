resource "azurerm_key_vault" "kv" {
  name                     = "kv-${local.name}-${local.sfx}"
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  tenant_id                = data.azurerm_client_config.current.tenant_id
  sku_name                 = "standard"
  purge_protection_enabled = false

  access_policy {
    tenant_id          = data.azurerm_client_config.current.tenant_id
    object_id          = data.azurerm_client_config.current.object_id
    secret_permissions = ["Get", "List", "Set", "Delete", "Purge"]
  }
}

resource "azurerm_key_vault_secret" "source_api" {
  name         = "source-api-key"
  value        = var.source_api_key
  key_vault_id = azurerm_key_vault.kv.id
}
