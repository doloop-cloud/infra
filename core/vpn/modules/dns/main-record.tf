#
# Azure MySQL A Record
#

# Azure Private DNS 에서 조회한 사설 IP 와 TTL 을 Route 53 에 반영한다
# IP 변경 시 복제 원본의 FQDN 은 유지하고 A 레코드만 갱신한다
resource "aws_route53_record" "mysql" {
  zone_id = aws_route53_zone.mysql.zone_id
  name    = local.mysql_dns.fqdn
  type    = "A"
  ttl     = local.mysql_dns.ttl
  records = local.mysql_dns.records
}