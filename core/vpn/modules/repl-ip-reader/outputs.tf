output "identity" {
  value = {
    name      = azurerm_user_assigned_identity.this.name
    client_id = azurerm_user_assigned_identity.this.client_id
    tenant_id = azurerm_user_assigned_identity.this.tenant_id
  }
}
