output "network" {
  value = module.network
}

output "platform_aks" {
  value = module.platform.aks
}

output "platform_keyvault" {
  value = module.platform.key_vault
}
