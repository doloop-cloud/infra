# k8s 저장소 argocd/azure/external-secrets.yaml 의 서비스 계정 annotation 에 넣는 값
#   azure.workload.identity/client-id: <client_id>
output "identity" {
  value = {
    name         = azurerm_user_assigned_identity.this.name
    client_id    = azurerm_user_assigned_identity.this.client_id
    principal_id = azurerm_user_assigned_identity.this.principal_id
    tenant_id    = azurerm_user_assigned_identity.this.tenant_id
  }
}
