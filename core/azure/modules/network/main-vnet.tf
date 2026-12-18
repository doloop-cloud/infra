resource "azurerm_virtual_network" "this" {
  name                = "${local.namespace}-vnet-${local.vnet.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = [local.vnet.cidr]

  tags = var.tags
}
