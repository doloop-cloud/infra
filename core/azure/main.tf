module "network" {
  source    = "./modules/network"
  namespace = local.namespace

  resource_group_name = azurerm_resource_group.core.name
  location            = local.azure_location
  tags                = local.tags

  # VPN 을 통한 Azure MySQL 과 AWS RDS 간 Binlog 복제
  aws_replication = {
    vpc_cidr = "172.16.0.0/16"

    # RDS 가 사용하는 DB 전용 서브넷 (2a, 2c)
    db_subnet_cidrs = [
      "172.16.48.0/24",
      "172.16.49.0/24",
    ]

    # AWS RDS 에서 Azure MySQL 로 역방향 복제할 때 활성화한다
    failback_enabled = false
  }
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

# 앱(was) 전용 DB 계정 비밀번호를 Key Vault 에 넣는다. RDS 용은 다른 값이고 core/aws 가 만든다
# DB 안에 계정을 등록하는 일은 k8s 저장소의 Job(addon/db-account/azure)이 한다
module "db_app_account" {
  source = "./modules/db-app-account"
  tags   = local.tags

  key_vault_id = module.platform.key_vault.id
  mysql_name   = module.mysql.mysql.name # → 시크릿 이름 doloop-dr-mysql-main-app
}

# dev-petclinic 전용 DB 계정. schedule_dev 에만 권한이 있고 운영 DB 에는 접근할 수 없다 (권한은 k8s 저장소의 Job 이 준다)
module "db_app_account_dev" {
  source = "./modules/db-app-account"
  tags   = local.tags

  key_vault_id  = module.platform.key_vault.id
  mysql_name    = module.mysql.mysql.name
  username      = "petclinic_dev"
  secret_suffix = "app-dev" # → 시크릿 이름 doloop-dr-mysql-main-app-dev
}

# 복제 전용 DB 계정 비밀번호. RDS 가 Azure MySQL 에 로그인할 때 쓰므로 Key Vault 와 AWS Secrets Manager 양쪽에 넣는다
module "db_repl_account" {
  source = "./modules/db-repl-account"
  tags   = local.tags

  key_vault_id = module.platform.key_vault.id
  mysql_name   = module.mysql.mysql.name # → 시크릿 이름 doloop-dr-mysql-main-repl
}

# AKS 안의 External Secrets 가 Key Vault 를 읽을 신원 (워크로드 ID). 프로그램 설치는 k8s 저장소(argocd/azure/external-secrets.yaml)
module "external_secrets" {
  source    = "./modules/external-secrets"
  namespace = local.namespace

  resource_group_name = azurerm_resource_group.core.name
  location            = local.azure_location
  tags                = local.tags

  # platform 모듈 출력 (AKS 가 파드 토큰을 발급하는 주소)
  oidc_issuer_url = module.platform.aks.oidc_issuer_url
}


# AKS 안의 Grafana 가 Azure Monitor 에서 MySQL 메트릭을 읽을 신원 (워크로드 ID)
module "monitoring" {
  source    = "./modules/monitoring"
  namespace = local.namespace

  resource_group_name = azurerm_resource_group.core.name
  location            = local.azure_location
  tags                = local.tags

  oidc_issuer_url = module.platform.aks.oidc_issuer_url
  mysql_id        = module.mysql.mysql.id
}