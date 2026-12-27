# Azure-AWS Site-to-Site VPN

Azure 주 운영 환경과 AWS DR 환경 간 사설 네트워크 통신을 구성하는 Terraform 스택이다.

- Azure MySQL → AWS RDS Binlog 비동기 복제
- Failback 시 AWS RDS → Azure MySQL 역방향 복제 지원
- Active-Active VPN Gateway 및 BGP 기반 동적 라우팅

## 1. 아키텍처

```mermaid
flowchart TD
    subgraph Azure["Azure · Korea Central"]
        A["Azure MySQL"]
        B["MySQL NSG"]
        C["VPN Gateway · Active-Active"]
        D["Public IP 01"]
        E["Public IP 02"]

        A --- B
        B --- C
        C --- D
        C --- E
    end

    subgraph VPN["IPsec · IKEv2 · BGP"]
        F["Tunnel 01-1"]
        G["Tunnel 01-2"]
        H["Tunnel 02-1"]
        I["Tunnel 02-2"]
    end

    subgraph AWS["AWS · ap-northeast-2"]
        J["VPN Connection 01"]
        K["VPN Connection 02"]
        L["Virtual Private Gateway"]
        M["DB Route Table"]
        N["RDS Security Group"]
        O["RDS MySQL"]

        J --- L
        K --- L
        L --- M
        M --- N
        N --- O
    end

    D --- F
    D --- G
    E --- H
    E --- I

    F --- J
    G --- J
    H --- K
    I --- K
```

Azure VPN Gateway 인스턴스별 Public IP 에 AWS Customer Gateway 를 연결한다.
AWS VPN Connection 2개와 총 4개의 IPsec 터널을 구성한다.

## 2. Terraform 구조

```text
core/vpn/
├── providers.tf          Provider 및 S3 Backend
├── datasources.tf        기존 네트워크 리소스 조회
├── locals.tf             VPN 및 네트워크 설정
├── main.tf               모듈 호출 및 연결
├── outputs.tf            VPN 리소스 정보 출력
└── modules/
    ├── azure/            GatewaySubnet · Public IP · VPN Gateway
    ├── aws/              VGW · CGW · VPN Connection · Route Propagation
    └── connection/       Local Network Gateway · Azure VPN Connection
```

### 스택별 관리 범위

| 스택 | 관리 대상 |
|---|---|
| core/azure | VNet · MySQL · MySQL NSG |
| core/aws | VPC · RDS · RDS Security Group · DB Route Table |
| core/vpn | VPN Gateway · VPN Connection · BGP · Route Propagation |

기존 네트워크는 Data Source 로 조회하며, VPN 리소스는 별도 State 에서
관리하여 Azure · AWS 스택 간 순환 의존성을 방지한다.

### Provider 및 State

| 항목 | 설정 |
|---|---|
| Terraform | 1.17.3 (GitHub Actions) |
| AWS Provider | `~> 6.0` |
| AzureRM Provider | `~> 5.0` |
| Backend | S3 |
| State Key | `core/vpn/terraform.tfstate` |
| State Lock | S3 Lockfile |

## 3. 네트워크 및 VPN 설정

### 네트워크 대역

| Cloud | 리소스 | CIDR |
|---|---|---|
| Azure | VNet | `10.0.0.0/16` |
| Azure | MySQL Subnet | `10.0.4.0/24` |
| Azure | GatewaySubnet | `10.0.5.0/27` |
| AWS | VPC | `172.16.0.0/16` |
| AWS | DB Subnet (2a) | `172.16.48.0/24` |
| AWS | DB Subnet (2c) | `172.16.49.0/24` |

### Azure VPN Gateway

| 항목 | 설정 |
|---|---|
| Region | koreacentral |
| SKU | VpnGw1AZ |
| VPN Type | RouteBased |
| Generation | Generation1 |
| Gateway Mode | Active-Active |
| BGP ASN | 65000 |
| IKE | IKEv2 |
| Public IP | Standard / Static / 2개 |

### AWS Site-to-Site VPN

| 항목 | 설정 |
|---|---|
| Region | ap-northeast-2 |
| VGW ASN | 64512 |
| Customer Gateway ASN | 65000 |
| Routing | Dynamic (BGP) |
| IKE | IKEv2 |
| Startup Action | start |
| Route Propagation | DB Route Table |
| PSK | AWS 자동 생성 |

### BGP APIPA 매핑

| Azure Public IP | Tunnel | 내부 CIDR | AWS BGP IP | Azure BGP IP |
|---|---|---|---|---|
| 01 | 01-1 | 169.254.21.0/30 | 169.254.21.1 | 169.254.21.2 |
| 01 | 01-2 | 169.254.22.0/30 | 169.254.22.1 | 169.254.22.2 |
| 02 | 02-1 | 169.254.21.4/30 | 169.254.21.5 | 169.254.21.6 |
| 02 | 02-2 | 169.254.22.4/30 | 169.254.22.5 | 169.254.22.6 |

- Public IP 는 IPsec 터널 연결에 사용한다.
- APIPA 주소는 터널 내부 BGP 피어링에 사용한다.
- DB 통신은 각 클라우드의 사설 IP 를 사용한다.

## 4. VPN 리소스 구성

| Cloud | Terraform 리소스 | 수량 |
|---|---|---:|
| Azure | azurerm_subnet | 1 |
| Azure | azurerm_public_ip | 2 |
| Azure | azurerm_virtual_network_gateway | 1 |
| Azure | azurerm_local_network_gateway | 4 |
| Azure | azurerm_virtual_network_gateway_connection | 4 |
| AWS | aws_vpn_gateway | 1 |
| AWS | aws_customer_gateway | 2 |
| AWS | aws_vpn_connection | 2 |
| AWS | aws_vpn_gateway_route_propagation | 1 |
| 합계 | | 18 |

최초 Terraform Plan 검증 결과

```text
Plan: 18 to add, 0 to change, 0 to destroy.
```

AWS VPN 터널 4개는 VPN Connection 리소스에 포함된다.
터널 Public IP · BGP IP · PSK 는 Terraform 모듈 간 Output 으로 전달한다.

## 5. DB 복제 및 보안 정책

복제 대상 DB 가 원본 DB 에 접속하여 Binlog 를 가져온다.

| 항목 | 평상시 | Failback |
|---|---|---|
| 복제 원본 | Azure MySQL | AWS RDS |
| 복제 대상 | AWS RDS | Azure MySQL |
| 데이터 복제 방향 | Azure → AWS | AWS → Azure |
| TCP 연결 요청 | AWS → Azure | Azure → AWS |
| 포트 | TCP 3306 | TCP 3306 |

### 복제용 보안 규칙

| 리소스 | 방향 | 평상시 | Failback |
|---|---|---|---|
| Azure MySQL NSG | AWS DB 대역 Inbound | 허용 | 차단 |
| Azure MySQL NSG | AWS DB 대역 Outbound | 차단 | 허용 |
| AWS RDS SG | Azure MySQL 대역 Inbound | 미생성 | 허용 |
| AWS RDS SG | Azure MySQL 대역 Outbound | 허용 | 미생성 |

보안 규칙은 각 클라우드의 기존 스택에서 관리한다.

- [Azure MySQL NSG](../azure/modules/network/main-nsg-mysql.tf)
- [AWS RDS Security Group](../aws/modules/rds/main-mysql.tf)

### Failback 설정

역방향 복제 시 기존 VPN 연결을 유지하고 양쪽 보안 규칙을 변경한다.

`core/azure/main.tf`

```hcl
failback_enabled = true
```

`core/aws/main.tf`

```hcl
replication_source_cidrs = []
failback_client_cidrs    = ["10.0.4.0/24"]
```

### 정상 운영 복귀 설정

`core/azure/main.tf`

```hcl
failback_enabled = false
```

`core/aws/main.tf`

```hcl
replication_source_cidrs = ["10.0.4.0/24"]
failback_client_cidrs    = []
```

> 보안 규칙 변경은 core/azure 와 core/aws 스택에 적용한다.
> 복제 방향 변경, 쓰기 제어, GTID 정합성 확인 및 데이터 검증은 별도의 DB 복구 절차를 따른다.

## 6. CI/CD 및 배포 방법

VPN 비용 관리를 위해 수동 배포 방식으로 운영한다.

| 실행 조건 | 동작 |
|---|---|
| feat · dev Push | 코드 품질 검사 |
| VPN 변경이 감지된 PR | Terraform Plan |
| main 병합 | VPN 자동 배포 제외 |
| 수동 실행 `all` | VPN 배포 제외 |
| 수동 실행 `main` + `core/vpn` | VPN 배포 |

### 배포 선행 조건

- Azure Resource Group · VNet 생성 완료
- AWS VPC · DB Route Table 생성 완료
- 기존 VPN Gateway · GatewaySubnet 중복 여부 확인
- Terraform Plan 결과 및 배포 일정 확인

### 배포 절차

1. GitHub Actions → `infra deploy` → `Run workflow`
2. Branch 에서 `main` 선택
3. Stack 에서 `core/vpn` 선택
4. `Run workflow` 실행
5. Terraform Apply 결과 확인

> 수동 실행 시 Plan 이후 변경 사항이 있으면 실제 Apply 가 진행된다.
> VPN 리소스는 Workflow 종료 후에도 유지되며 비용이 발생한다.

### 관련 Workflow

- [변경 감지](../../.github/filters.yml)
- [Quality Gate](../../.github/workflows/_quality-gate.yml)
- [Terraform Plan](../../.github/workflows/infra.plan.yml)
- [Terraform Deploy](../../.github/workflows/infra.deploy.yml)
- [Terraform 공통 실행](../../.github/workflows/_terraform.yml)

## 7. 배포 후 검증 체크리스트

### Azure

- [ ] VPN Gateway 프로비저닝 성공
- [ ] Active-Active 및 Public IP 2개 확인
- [ ] Local Network Gateway 및 VPN Connection 각 4개 확인
- [ ] BGP Peer 연결 및 AWS VPC 경로 학습 확인

### AWS

- [ ] VGW 와 기존 VPC 연결 확인
- [ ] Customer Gateway 및 VPN Connection 각 2개 확인
- [ ] VPN 터널 4개 UP 확인
- [ ] BGP 경로 수신 및 Azure VNet 경로 학습 확인
- [ ] DB Route Table Route Propagation 확인

### DB 및 네트워크

- [ ] Azure MySQL · AWS RDS 사설 FQDN 해석 확인
- [ ] DB 복제 경로 TCP 3306 연결 확인
- [ ] 허용되지 않은 AWS 대역의 접근 차단 확인
- [ ] Binlog 복제 상태 및 복제 지연 확인

### 장애 대응

- [ ] 단일 터널 장애 시 통신 유지 및 BGP 경로 재수렴 확인
- [ ] 터널 복구 후 복제 상태 및 데이터 정합성 확인
- [ ] Failback 역방향 통신 및 복제 검증

## 8. 운영 시 주의사항

- VPN 터널 PSK 는 AWS 에서 생성하며 Git 에 저장하지 않는다.
- Terraform State 및 Plan 파일은 민감 정보를 포함할 수 있으므로 외부에 공유하지 않는다.
- AWS Route Propagation 은 DB Route Table 에만 적용한다.
- 사설 DNS 해석 및 DB 복제는 별도로 구성한다.
- 네트워크 CIDR 변경 시 양쪽 보안 규칙과 라우팅을 함께 검토한다.
- 전체 인프라 삭제 시 VPN 스택을 Azure · AWS Core 스택보다 먼저 정리한다.