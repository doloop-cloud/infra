# ------------------------------------------------------------
# 모듈 출력 → 루트 output "network" 로 나간다
# 다음 단계(EKS, RDS)에서 VPC ID · 서브넷 ID 를 여기서 꺼내 쓴다
# ------------------------------------------------------------

# VPC 정보: ID, 이름 태그, 대역
output "vpc" {
  value = {
    id   = aws_vpc.this.id
    name = aws_vpc.this.tags["Name"]
    cidr = aws_vpc.this.cidr_block
  }
}

# 서브넷 6개를 이름으로 찾을 수 있게 map 으로 묶음
# 예) module.network.subnet["private-2a"].id
output "subnet" {
  value = {
    (local.public_subnet[0].name) = {
      id         = aws_subnet.public_0.id
      cidr_block = aws_subnet.public_0.cidr_block
    }

    (local.public_subnet[1].name) = {
      id         = aws_subnet.public_1.id
      cidr_block = aws_subnet.public_1.cidr_block
    }

    (local.private_subnet[0].name) = {
      id         = aws_subnet.private_0.id
      cidr_block = aws_subnet.private_0.cidr_block
    }

    (local.private_subnet[1].name) = {
      id         = aws_subnet.private_1.id
      cidr_block = aws_subnet.private_1.cidr_block
    }

    (local.db_subnet[0].name) = {
      id         = aws_subnet.db_0.id
      cidr_block = aws_subnet.db_0.cidr_block
    }

    (local.db_subnet[1].name) = {
      id         = aws_subnet.db_1.id
      cidr_block = aws_subnet.db_1.cidr_block
    }
  }
}
