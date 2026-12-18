# ------------------------------------------------------------
# 서브넷 6개 (3계층 × 2 AZ) + 라우팅 테이블 3개 + 연결 6개
#   public  : ALB          → 인터넷 출입 (IGW)
#   private : EKS 노드·파드 → 나가기만 (NAT)
#   db      : RDS          → VPC 내부만 (인터넷 경로 없음)
# _0 = ap-northeast-2a, _1 = ap-northeast-2c
# ------------------------------------------------------------

# ===== Public 서브넷 =====
# kubernetes.io/role/elb 태그: EKS 가 "인터넷용 ALB 를 여기에 만들어라"고 찾는 표시
resource "aws_subnet" "public_0" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.public_subnet[0].cidr_block
  availability_zone       = local.public_subnet[0].availability_zone
  map_public_ip_on_launch = local.public_subnet[0].map_public_ip_on_launch

  tags = {
    Name                     = "${local.namespace}-subnet-${local.public_subnet[0].name}"
    "kubernetes.io/role/elb" = "1"
  }
}

resource "aws_subnet" "public_1" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.public_subnet[1].cidr_block
  availability_zone       = local.public_subnet[1].availability_zone
  map_public_ip_on_launch = local.public_subnet[1].map_public_ip_on_launch

  tags = {
    Name                     = "${local.namespace}-subnet-${local.public_subnet[1].name}"
    "kubernetes.io/role/elb" = "1"
  }
}

# ===== Private 서브넷 =====
# kubernetes.io/role/internal-elb 태그: 내부용 LB 를 만들 때 쓰는 서브넷 표시
resource "aws_subnet" "private_0" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.private_subnet[0].cidr_block
  availability_zone       = local.private_subnet[0].availability_zone
  map_public_ip_on_launch = local.private_subnet[0].map_public_ip_on_launch

  tags = {
    Name                              = "${local.namespace}-subnet-${local.private_subnet[0].name}"
    "kubernetes.io/role/internal-elb" = "1"
  }
}

resource "aws_subnet" "private_1" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.private_subnet[1].cidr_block
  availability_zone       = local.private_subnet[1].availability_zone
  map_public_ip_on_launch = local.private_subnet[1].map_public_ip_on_launch

  tags = {
    Name                              = "${local.namespace}-subnet-${local.private_subnet[1].name}"
    "kubernetes.io/role/internal-elb" = "1"
  }
}

# ===== DB 서브넷 =====
resource "aws_subnet" "db_0" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.db_subnet[0].cidr_block
  availability_zone       = local.db_subnet[0].availability_zone
  map_public_ip_on_launch = local.db_subnet[0].map_public_ip_on_launch

  tags = {
    Name = "${local.namespace}-subnet-${local.db_subnet[0].name}"
  }
}

resource "aws_subnet" "db_1" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.db_subnet[1].cidr_block
  availability_zone       = local.db_subnet[1].availability_zone
  map_public_ip_on_launch = local.db_subnet[1].map_public_ip_on_launch

  tags = {
    Name = "${local.namespace}-subnet-${local.db_subnet[1].name}"
  }
}

# ===== 라우팅 테이블 =====
# 라우팅 테이블 = "목적지별로 어디로 보낼지" 적은 표
# VPC 내부(172.16.0.0/16) 경로(local)는 AWS 가 자동으로 넣어 준다

# public: 인터넷(0.0.0.0/0) → IGW
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = {
    Name = "${local.namespace}-rtb-public"
  }
}

# private: 인터넷(0.0.0.0/0) → NAT (나가기만 가능)
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.this.id
  }

  tags = {
    Name = "${local.namespace}-rtb-private"
  }
}

# db: route 블록 없음 → VPC 내부(local)만 통신 가능
resource "aws_route_table" "db" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${local.namespace}-rtb-db"
  }
}

# ===== 라우팅 테이블 연결 =====
# 서브넷마다 어떤 라우팅 테이블을 쓸지 묶어 준다 (안 묶으면 VPC 기본 테이블 사용)
resource "aws_route_table_association" "public_0" {
  subnet_id      = aws_subnet.public_0.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "public_1" {
  subnet_id      = aws_subnet.public_1.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private_0" {
  subnet_id      = aws_subnet.private_0.id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "private_1" {
  subnet_id      = aws_subnet.private_1.id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "db_0" {
  subnet_id      = aws_subnet.db_0.id
  route_table_id = aws_route_table.db.id
}

resource "aws_route_table_association" "db_1" {
  subnet_id      = aws_subnet.db_1.id
  route_table_id = aws_route_table.db.id
}