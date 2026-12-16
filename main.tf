resource "random_string" "sfx" {
  length  = 4
  upper   = false
  special = false
}

locals {
  name = "${var.project}-${var.env}"
  sfx  = random_string.sfx.result
  tags = { project = var.project, env = var.env, managed_by = "terraform" }
}

resource "azurerm_resource_group" "main" {
  name     = "rg-${local.name}"
  location = var.location
  tags     = local.tags
}
