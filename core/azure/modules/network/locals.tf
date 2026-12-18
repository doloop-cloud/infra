locals {
  namespace = var.namespace

  vnet = {
    name = "main"
    cidr = "10.0.0.0/16" # AWS VPC(10.11.0.0/16) 대역과 겹치면 안 된다 (VPN 으로 연결)
  }
}
