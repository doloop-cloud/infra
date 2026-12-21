# ------------------------------------------------------------
# bastion EC2
# - private 서브넷, 공인 IP 없음, 인바운드 없음 → SSM 으로만 접속
# - AL2023 에는 SSM 에이전트 · AWS CLI 가 기본 설치돼 있다
# - 부팅 시 kubectl 만 설치한다
# ------------------------------------------------------------

# 보안 그룹: 들어오는 규칙 없음, 나가는 것만
resource "aws_security_group" "this" {
  name        = "${local.namespace}-sg-${local.bastion.name}"
  description = "bastion: no inbound, egress for SSM, EKS API, package download"
  vpc_id      = var.vpc_id

  #trivy:ignore:AVD-AWS-0104
  egress {
    description = "SSM, EKS API, dl.k8s.io (via NAT)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.namespace}-sg-${local.bastion.name}"
  }
}

resource "aws_instance" "this" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = local.bastion.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [aws_security_group.this.id]
  iam_instance_profile        = aws_iam_instance_profile.this.name
  associate_public_ip_address = false

  # IMDSv2 강제 (메타데이터 탈취 방지)
  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_size = local.bastion.volume_size
    volume_type = "gp3"
    encrypted   = true
  }

  # 부팅할 때 kubectl 설치 ($${KVER} 는 셸 변수라서 $ 를 두 번 쓴다)
  user_data = <<-EOT
    #!/bin/bash
    set -euxo pipefail
    KVER=$(curl -fsSL https://dl.k8s.io/release/stable-${local.bastion.kubectl_version}.txt)
    curl -fsSLo /usr/local/bin/kubectl "https://dl.k8s.io/release/$${KVER}/bin/linux/amd64/kubectl"
    chmod 755 /usr/local/bin/kubectl
  EOT

  tags = {
    Name = "${local.namespace}-ec2-${local.bastion.name}"
  }

  # 새 AMI 가 나올 때마다 EC2 가 교체되지 않게 한다 (교체는 직접 결정)
  lifecycle {
    ignore_changes = [ami]
  }
}