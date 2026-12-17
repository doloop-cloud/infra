locals {
  namespace           = var.namespace
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  vnet = {
    name       = "main"
    address_space = ["10.0.0.0/16"]
  }
}