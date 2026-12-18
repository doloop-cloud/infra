locals {
  namespace = var.namespace

  vpc = {
    name = "main"
    cidr = "10.11.0.0/16" # Azure VNet 대역과 겹치면 안 된다 (VPN 으로 연결). Azure 는 10.10 이 아닌 대역으로 바꾼다
  }
}
