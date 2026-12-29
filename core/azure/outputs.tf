output "network" {
  value = module.network
}

output "platform_aks" {
  value = module.platform.aks
}

output "platform_keyvault" {
  value = module.platform.key_vault
}

# k8s 저장소에 넣을 값
#   argocd/azure/external-secrets.yaml : azure.workload.identity/client-id = external_secrets.client_id
output "external_secrets" {
  value = module.external_secrets.identity
}

# 앱 DB 계정 시크릿 이름 (Key Vault). 값은 내보내지 않는다
output "db_app_account" {
  value = module.db_app_account.secret
}

output "db_app_account_dev" {
  value = module.db_app_account_dev.secret
}


# k8s 저장소 values-azure.yaml 에 넣을 값 (Grafana 워크로드 ID)
output "monitoring_grafana" {
  value = module.monitoring.grafana_identity
}


# k8s 저장소 values-azure.yaml 에 넣을 값 (Grafana 가 CloudWatch 를 읽을 때 쓰는 IAM 역할)
output "monitoring_grafana_aws_role_arn" {
  value = module.monitoring.grafana_aws_role_arn
}