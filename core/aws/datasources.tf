# 지금 로그인한 AWS 계정 ID (core/azure 가 만든 시크릿의 ARN 을 조립할 때 쓴다)
data "aws_caller_identity" "current" {}
