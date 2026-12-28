locals {
  namespace = var.namespace
  vpc_id    = var.vpc_id

  #
  # Azure MySQL Private DNS
  #

  # Azure MySQL 공식 엔드포인트와 동일한 이름으로 Private Hosted Zone 을 생성한다
  mysql_dns = var.mysql_dns

  # Azure MySQL 서버의 실제 도메인만 AWS 내부에서 별도로 해석한다
  zone_name = local.mysql_dns.fqdn
}