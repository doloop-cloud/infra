# ECR 저장소 URL (k8s japan-prod overlay 의 images.newName)
output "ecr_repository_urls" {
  value = { for k, r in aws_ecr_repository.app : k => r.repository_url }
}

# ACR 이름 (app Variable ACR_NAME)
output "acr_name" {
  value = azurerm_container_registry.this.name
}

# ACR 로그인 서버 (k8s korea-* overlay 의 images.newName 앞부분)
output "acr_login_server" {
  value = azurerm_container_registry.this.login_server
}

# core/azure 가 AKS kubelet 에 AcrPull 을 줄 때 쓴다
output "acr_id" {
  value = azurerm_container_registry.this.id
}
