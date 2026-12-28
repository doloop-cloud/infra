locals {
  namespace    = var.namespace
  cluster_name = var.cluster_name
  secret_arns  = var.secret_arns

  # k8s 저장소 argocd/aws/external-secrets.yaml 이 설치하는 네임스페이스 · 서비스 계정과 같아야 한다
  service_account = {
    namespace = "external-secrets"
    name      = "external-secrets"
  }
}
