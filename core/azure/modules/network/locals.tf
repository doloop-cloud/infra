locals {
  namespace = var.namespace

  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  # AWS RDS 와의 복제 통신을 제어하는 MySQL 전용 NSG 설정
  aws_replication = var.aws_replication

  mysql_nsg = {
    name = "${local.namespace}-nsg-mysql"
    port = "3306"
  }

  vnet = {
    name          = "main"
    address_space = ["10.0.0.0/16"]
  }

  subnet = {
    # Application Gateway 전용
    appgw = {
      address_prefixes = ["10.0.0.0/24"]
    }

    # AKS 시스템 노드 (CoreDNS 등 AKS 관리 구성요소)
    system = {
      address_prefixes = ["10.0.1.0/24"]
      # AKS Automatic 이 시스템 노드를 넣으면서 이 위임을 직접 붙인다. 코드에 없으면 Terraform 이 지우려 한다
      delegation = {
        name    = "aks-delegation"
        service = "Microsoft.ContainerService/managedClusters"
        actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
      }
    }

    # AKS 사용자 노드 (앱 파드). Overlay 라 노드만 서브넷 IP 를 쓴다
    user = {
      address_prefixes = ["10.0.2.0/24"]
    }

    # delegation 이 있는 서브넷은 위임 서브넷. AKS API 서버. AKS 클러스터. API 서버 파드와 내부 로드밸런서를 이 서브넷에 넣는다.
    apiserver = {
      address_prefixes = ["10.0.3.0/28"]
      delegation = {
        name    = "aks-apiserver"
        service = "Microsoft.ContainerService/managedClusters" # 리소스 공급자 : Azure 안에서 컨테이너 관련 서비스를 담당 / 그 공급자가 만드는 리소스 종류. AKS 클러스터.
        actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
      }
    }

    # delegation 이 있는 서브넷은 위임 서브넷. MySQL Flexible Server (위임)
    mysql = {
      address_prefixes = ["10.0.4.0/24"]
      delegation = {
        name    = "mysql"
        service = "Microsoft.DBforMySQL/flexibleServers" # 리소스 공급자 : Azure Database for MySQL을 담당 / 그 공급자가 만드는 리소스 종류. Flexible Server.
        actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
      }
    }
  }
}