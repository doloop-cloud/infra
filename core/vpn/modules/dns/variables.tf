variable "namespace" {
  description = "리소스 이름에 사용하는 공통 접두어"
  type        = string
}

variable "vpc_id" {
  description = "Private Hosted Zone 을 연결할 기존 AWS VPC ID"
  type        = string
}

# RDS 가 VPN 을 통해 접속할 Azure MySQL 서버 정보
variable "mysql_dns" {
  description = "Azure MySQL 공식 FQDN 과 Private DNS A 레코드 정보"

  type = object({
    fqdn    = string
    records = list(string)
    ttl     = number
  })

  # 다른 Azure 서비스의 DNS 조회에 영향을 주지 않도록 MySQL 서버 단위로 제한한다
  validation {
    condition = can(regex(
      "^[a-z0-9-]+\\.mysql\\.database\\.azure\\.com$",
      var.mysql_dns.fqdn
    ))

    error_message = "Azure MySQL 서버의 공식 FQDN 을 입력해야 합니다."
  }

  validation {
    condition = (
      var.mysql_dns.ttl > 0 &&
      floor(var.mysql_dns.ttl) == var.mysql_dns.ttl
    )

    error_message = "DNS TTL 은 0보다 큰 정수여야 합니다."
  }
}