# AKS Automatic 은 일반 azurerm_kubernetes_cluster data 로 읽을 수 없다 ("does not support SKU Automatic")
# → Automatic 전용 data 로 읽는다 (kube_config 구조는 같다)
data "azurerm_kubernetes_automatic_cluster" "this" {
  name                = local.aks.name
  resource_group_name = local.aks.resource_group_name
}
