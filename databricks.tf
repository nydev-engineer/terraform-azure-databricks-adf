resource "azurerm_databricks_workspace" "dbx" {
  name                = "dbw-${local.name}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  sku                 = "premium"
  tags                = local.tags
}

resource "azurerm_databricks_access_connector" "uc" {
  name                = "dbac-${local.name}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  identity { type = "SystemAssigned" }
}

resource "azurerm_role_assignment" "dbx_lake" {
  scope                = azurerm_storage_account.lake.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_databricks_access_connector.uc.identity[0].principal_id
}

provider "databricks" {
  host                        = "https://${azurerm_databricks_workspace.dbx.workspace_url}"
  azure_workspace_resource_id = azurerm_databricks_workspace.dbx.id
}

data "databricks_spark_version" "lts" { long_term_support = true }
data "databricks_node_type" "small" { local_disk = true }

resource "databricks_cluster" "etl" {
  cluster_name            = "etl-${var.env}"
  spark_version           = data.databricks_spark_version.lts.id
  node_type_id            = data.databricks_node_type.small.id
  num_workers             = 1
  autotermination_minutes = 20
}

resource "databricks_notebook" "transform" {
  path     = "/Shared/transform_sales"
  language = "PYTHON"
  source   = "${path.module}/notebooks/transform_sales.py"
}
