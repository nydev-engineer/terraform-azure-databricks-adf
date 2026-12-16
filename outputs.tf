output "lake_name" {
  value = azurerm_storage_account.lake.name
}

output "databricks_url" {
  value = "https://${azurerm_databricks_workspace.dbx.workspace_url}"
}
