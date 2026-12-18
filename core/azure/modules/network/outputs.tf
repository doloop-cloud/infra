output "vnet" {
  value = {
    id   = azurerm_virtual_network.this.id
    name = azurerm_virtual_network.this.name
    cidr = one(azurerm_virtual_network.this.address_space)
  }
}
