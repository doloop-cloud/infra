module "network" {
  source    = "./modules/network"
  namespace = local.namespace

  resource_group_name = azurerm_resource_group.this.name
  location = local.azure_location
  tags = local.tags
}