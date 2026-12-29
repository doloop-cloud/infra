# ------------------------------------------------------------
# Grafana(EKS) IAM 역할을 Grafana Pod 에 연결
# - 대상: monitoring 네임스페이스의 monitoring-grafana ServiceAccount (locals.tf)
# - 액세스 키 없이 EKS Pod Identity 로 연결한다 (Auto Mode 에 Pod Identity Agent 가 들어 있다)
# ------------------------------------------------------------

# 위 역할을 Grafana Pod(namespace · ServiceAccount)에 연결
resource "aws_eks_pod_identity_association" "grafana" {
  cluster_name    = var.eks_cluster_name          #Grafana 가 설치된 EKS 클러스터 이름 (Pod Identity 연결 대상)
  namespace       = local.grafana.k8s_namespace   #Grafana가 설치된 K8s 네임스페이스
  service_account = local.grafana.service_account #Grafana Pod 의 신분증 이름
  role_arn        = aws_iam_role.grafana.arn      #Grafana 역할의 ARN
}

# YACE 역할을 YACE Pod(namespace · ServiceAccount)에 연결
resource "aws_eks_pod_identity_association" "yace" {
  cluster_name    = var.eks_cluster_name
  namespace       = local.yace.k8s_namespace
  service_account = local.yace.service_account
  role_arn        = aws_iam_role.yace.arn
}

# Alertmanager 역할을 Alertmanager Pod(namespace · ServiceAccount)에 연결
resource "aws_eks_pod_identity_association" "alertmanager" {
  cluster_name    = var.eks_cluster_name
  namespace       = local.alertmanager.k8s_namespace
  service_account = local.alertmanager.service_account
  role_arn        = aws_iam_role.alertmanager.arn
}
