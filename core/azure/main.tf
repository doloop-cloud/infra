module "network" {
  source    = "./modules/network"
  namespace = local.namespace

  resource_group_name = azurerm_resource_group.this.name
  location            = local.azure_location
  tags                = local.tags
}

module "platform" {
  source = "./modules/platform"

  namespace           = local.namespace
  resource_group_name = azurerm_resource_group.this.name
  resource_group_id   = azurerm_resource_group.this.id
  location            = local.azure_location
  tags                = local.tags

  # network 모듈 출력
  vnet_id               = module.network.vnet.id
  api_server_subnet_id  = module.network.apiserver_subnet.id
  system_node_subnet_id = module.network.system_subnet.id
  user_node_subnet_id   = module.network.user_subnet.id

  # 클러스터 내부 가상 대역 (locals.tf)
  service_cidr   = local.aks_network.service_cidr
  dns_service_ip = local.aks_network.dns_service_ip
}