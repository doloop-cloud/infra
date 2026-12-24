locals {
  namespace           = var.namespace
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
  oidc_issuer_url     = var.oidc_issuer_url

  identity = {
    name = "external-secrets" # → doloop-dr-id-external-secrets
  }

  # k8s 저장소 argocd/azure/external-secrets.yaml 이 설치하는 네임스페이스 · 서비스 계정과 같아야 한다
  service_account = {
    namespace = "external-secrets"
    name      = "external-secrets"
  }
}
