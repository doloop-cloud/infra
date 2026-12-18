# 다른 스택(bootstrap-argocd, RDS SG 등)에서 쓸 클러스터 정보
output "cluster" {
  value = {
    name     = aws_eks_cluster.this.name
    arn      = aws_eks_cluster.this.arn
    endpoint = aws_eks_cluster.this.endpoint

    # 클러스터 보안 그룹 (노드 · 파드에 붙음 → RDS SG 에서 3306 허용할 때 사용)
    security_group_id = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
  }
}

output "node_role" {
  value = {
    name = aws_iam_role.node.name
    arn  = aws_iam_role.node.arn
  }
}