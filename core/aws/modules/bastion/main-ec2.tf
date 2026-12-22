# ------------------------------------------------------------
# bastion EC2
# - public 서브넷 + 고정 공인 IP(EIP), SSH(22) 는 허용한 IP 에서만
# - 부팅 시 kubectl 설치 (AWS CLI 는 AL2023 에 기본 포함)
# ------------------------------------------------------------

# 보안 그룹: SSH(22) 는 팀원 IP 만, 나가는 것은 전체
resource "aws_security_group" "this" {
  name        = "${local.namespace}-sg-${local.bastion.name}"
  description = "bastion: no inbound, egress for SSM, EKS API, package download"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH from team members"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = local.bastion.ssh_allowed_cidrs
  }

  #trivy:ignore:AVD-AWS-0104
  egress {
    description = "EKS API, dl.k8s.io, package download"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.namespace}-sg-${local.bastion.name}"
  }
}

# EKS private endpoint 접속 허용: bastion → 클러스터 보안 그룹 443
#   클러스터 SG 는 기본으로 자기 자신끼리만 허용하므로, bastion SG 를 따로 열어 준다
resource "aws_vpc_security_group_ingress_rule" "eks_api" {
  security_group_id            = var.cluster_security_group_id
  referenced_security_group_id = aws_security_group.this.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "bastion to EKS private endpoint"

  tags = {
    Name = "${local.namespace}-sgr-eks-api-from-${local.bastion.name}"
  }
}

# SSH 공개 키 등록 (비밀 키는 Terraform 에 두지 않는다 → state 에 남지 않게)
resource "aws_key_pair" "this" {
  key_name   = "${local.namespace}-key-${local.bastion.name}"
  public_key = local.bastion.ssh_public_key

  tags = {
    Name = "${local.namespace}-key-${local.bastion.name}"
  }
}

resource "aws_instance" "this" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = local.bastion.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.this.id]
  iam_instance_profile   = aws_iam_instance_profile.this.name
  key_name               = aws_key_pair.this.key_name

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

# 고정 공인 IP (EC2 를 다시 시작해도 주소가 바뀌지 않게)
resource "aws_eip" "this" {
  instance = aws_instance.this.id
  domain   = "vpc"

  tags = {
    Name = "${local.namespace}-eip-${local.bastion.name}"
  }
}

# RDS 접속 허용: bastion → RDS 보안 그룹 3306
#   RDS SG 는 EKS 클러스터 SG 만 허용하므로, bastion SG 를 따로 열어 준다
resource "aws_vpc_security_group_ingress_rule" "rds_mysql" {
  security_group_id            = data.aws_db_instance.main.vpc_security_groups[0]
  referenced_security_group_id = aws_security_group.this.id
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  description                  = "bastion to RDS MySQL"

  tags = {
    Name = "${local.namespace}-sgr-rds-from-${local.bastion.name}"
  }
}