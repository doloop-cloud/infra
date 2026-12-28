#
# Route 53 Private Hosted Zone
#

# AWS VPC 내부에서 Azure MySQL 공식 FQDN 을 사설 IP 로 해석한다
# 기존 VPC 에 연결하여 외부 DNS 에는 레코드를 공개하지 않는다
resource "aws_route53_zone" "mysql" {
  name    = local.zone_name
  comment = "Private DNS for Azure MySQL replication"

  vpc {
    vpc_id = local.vpc_id
  }

  tags = {
    Name = "${local.namespace}-dns-azure-mysql"
  }
}