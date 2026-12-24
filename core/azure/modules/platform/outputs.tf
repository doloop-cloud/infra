# 모듈 출력 → 루트 output "platform_aks" 로 나간다
# 예) module.platform.aks.name
output "aks" {
  value = {
    id                  = azapi_resource.aks.id
    name                = azapi_resource.aks.name
    fqdn                = azapi_resource.aks.output.properties.fqdn
    node_resource_group = azapi_resource.aks.output.properties.nodeResourceGroup # MC_... (AKS 가 자동 생성)

    identity_id        = data.azurerm_user_assigned_identity.apply.id
    kubelet_object_id  = azapi_resource.aks.output.properties.identityProfile.kubeletidentity.objectId
    kubernetes_version = azapi_resource.aks.output.properties.currentKubernetesVersion # k8s 버전 추가

    # 파드 토큰을 발급하는 주소. 공개 정보라 output 으로 내보내도 된다 (워크로드 ID 페더레이션에 쓴다)
    oidc_issuer_url = data.azapi_resource.aks_oidc.output.properties.oidcIssuerProfile.issuerURL
  }
}

# 루트 output "platform_keyvault" 로 나간다
# 예) module.platform.key_vault.id
output "key_vault" {
  value = {
    id   = azurerm_key_vault.this.id # 시크릿을 넣을 때 parent_id 로 쓴다
    name = azurerm_key_vault.this.name
    uri  = azurerm_key_vault.this.vault_uri # External Secrets 가 접속하는 주소
  }
}
