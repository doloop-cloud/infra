locals {
  namespace = var.namespace

  vpc_id          = var.vpc_id
  route_table_ids = var.route_table_ids

  azure_public_ips = var.azure_public_ips
  azure_asn        = var.azure_asn

  aws_vpn = var.aws_vpn

  #
  # VPN Connection
  #

  # Azure Gateway 인스턴스마다 Customer Gateway 와 VPN Connection 을 생성한다
  # Public IP 는 생성 이후 결정되므로 사전에 확정된 키를 for_each 에 사용한다
  gateway_instances = var.active_active ? toset(["01", "02"]) : toset(["01"])

  # VPN Connection 별로 사용할 터널 내부 주소 대역
  tunnel_inside_cidrs = var.tunnel_inside_cidrs

  #
  # VPN Tunnel
  #

  tunnel = {
    # AWS 측에서 IKE 협상을 시작하여 IPsec 터널 연결을 시도한다
    startup_action = "start"

    # Azure Gateway 응답이 끊겨 DPD Timeout 이 발생하면 AWS 가 IKE 재협상을 시도한다
    dpd_timeout_action = "restart"
  }
}