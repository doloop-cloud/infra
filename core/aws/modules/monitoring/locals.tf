locals {
  namespace = var.namespace

  grafana = {
    k8s_namespace   = "monitoring"         #Grafana가 설치된 K8s 네임스페이스
    service_account = "monitoring-grafana" #Pod의 신분증 이름
  }

  rds_log_group_prefix = "/aws/rds/instance/${local.namespace}-mysql-" #로그 그룹 이름 앞부분
}