module "network" {
  source    = "./modules/network"
  namespace = local.namespace

  resource_group_name = azurerm_resource_group.core.name
  location            = local.azure_location
  tags                = local.tags
}

module "platform" {
  source = "./modules/platform"

  namespace           = local.namespace
  resource_group_name = azurerm_resource_group.core.name
  resource_group_id   = azurerm_resource_group.core.id
  location            = local.azure_location
  tags                = local.tags

  # network 모듈 출력
  api_server_subnet_id  = module.network.apiserver_subnet.id
  system_node_subnet_id = module.network.system_subnet.id
  user_node_subnet_id   = module.network.user_subnet.id

  # 클러스터 내부 가상 대역 (locals.tf)
  service_cidr   = local.aks_network.service_cidr
  dns_service_ip = local.aks_network.dns_service_ip
}

# Active DB. 관리자 비밀번호는 모듈이 만들어 Key Vault 에 넣는다 (main-secret.tf)
module "mysql" {
  source    = "./modules/mysql"
  namespace = local.namespace

  resource_group_name = azurerm_resource_group.core.name
  location            = local.azure_location
  tags                = local.tags

  # network 모듈 출력
  vnet_id         = module.network.vnet.id
  mysql_subnet_id = module.network.mysql_subnet.id # mysql 용으로 위임된 서브넷

  # platform 모듈 출력 (관리자 비밀번호를 넣을 Key Vault)
  key_vault_id = module.platform.key_vault.id
}
