#
# Route 53 Private DNS
#

# 루트 모듈에서 DNS 구성 및 연결 상태를 확인할 때 사용한다
output "mysql_dns" {
  description = "Azure MySQL 복제용 Route 53 Private DNS 정보"

  value = {
    hosted_zone_id = aws_route53_zone.mysql.zone_id
    fqdn           = aws_route53_record.mysql.fqdn
    records        = aws_route53_record.mysql.records
    ttl            = aws_route53_record.mysql.ttl
    vpc_id         = local.vpc_id
  }
}