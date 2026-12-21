# ------------------------------------------------------------
# AKS Automatic 클러스터
# - 제어 평면 · 시스템 노드: Azure 가 관리
# - 사용자 노드: 파드 수에 맞춰 자동으로 띄우고 줄임 (노드 자동 프로비저닝)
# azurerm_kubernetes_automatic_cluster 에는 서비스 대역 설정이 없어서 azapi 로 만든다
# ------------------------------------------------------------
resource "azapi_resource" "aks" {
  type      = "Microsoft.ContainerService/managedClusters@${local.aks.api_version}"
  name      = "${local.namespace}-aks-${local.aks.name}" # doloop-dr-aks-main
  parent_id = local.resource_group_id
  location  = local.location

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.aks.id]
  }

  body = {
    sku = {
      name = local.aks.sku_name
    }

    properties = {
      #k8s 버전
      kubernetesVersion = local.aks.kubernetes_version

      # API 서버를 위임 서브넷(10.0.3.0/28)에 넣는다
      apiServerAccessProfile = {
        subnetId = local.aks.api_server_subnet_id
      }

      # 시스템 노드 · 사용자 노드 서브넷
      hostedSystemProfile = {
        systemNodeSubnetID = local.aks.system_node_subnet_id
        nodeSubnetID       = local.aks.user_node_subnet_id
      }

      networkProfile = {
        outboundType = local.aks.outbound_type
        serviceCidr  = local.aks.service_cidr
        dnsServiceIP = local.aks.dns_service_ip
      }
    }
  }

  # 다른 리소스(역할 할당 · output)에서 쓸 값만 응답에서 꺼낸다
  response_export_values = [
    "properties.fqdn",
    "properties.nodeResourceGroup",
    "properties.identityProfile.kubeletidentity.objectId",
    "properties.currentKubernetesVersion", # ← k8s 버전 추가
  ]

  tags = local.tags

  # 클러스터 ID 의 네트워크 권한이 먼저 있어야 서브넷에 노드 · API 서버를 넣을 수 있다
  depends_on = [azurerm_role_assignment.aks_network]
}