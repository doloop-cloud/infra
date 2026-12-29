locals {
  # kube-prometheus-stack 이 만드는 Grafana 의 서비스 계정
  grafana = {
    k8s_namespace   = "monitoring"
    service_account = "monitoring-grafana"
  }
}