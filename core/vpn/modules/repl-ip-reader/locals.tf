locals {
  namespace           = var.namespace
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  identity = {
    name = "repl-ip-reader" # → doloop-dr-id-repl-ip-reader
  }

  # bootstrap-DB/k8s/watch-source-ip-cronjob.yaml 의 네임스페이스 · 서비스 계정과 같아야 한다
  service_account = {
    namespace = "db-ops"
    name      = "watch-source-ip"
  }
}
