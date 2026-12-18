locals {
  namespace = var.namespace

  vpc = {
    name = "main"
    cidr = "10.20.0.0/16" # Azure VNet 대역과 겹치면 안 된다 (VPN 으로 연결)
  }
}
