# bootstrap-DB

Azure Database for MySQL(원본) → Amazon RDS MySQL 8.4(DR 복제본) 단방향 binlog 복제를 **연결 · 장애 전환 · 놓친 데이터 꺼내기** 하는 스크립트와, 이를 EKS 에서 실행하는 Job.

DB 안에서 SQL 을 실행해야 하는 단계라 Terraform 리소스로 만들 수 없다 → CI(infra check · plan · deploy) 대상이 아니다.
결정 배경: Notion ADR "DB 복제 · 장애 전환 실행 방식: EKS Job + kubectl".

> **원칙: 언제 실행할지는 사람이 정하고, 실행은 Job 이 한다.**
> 첫 복제 연결만 ArgoCD 가 띄운다(시작 위치를 적기 전에는 멈춘다). azure-reset · rebuild-replication · failover · recover-missed 는 권한 있는 사람만 `kubectl apply` 한다.

## 파일

```txt
bootstrap-DB/
├── kustomization.yaml               ArgoCD 가 배포하는 것 (스크립트 ConfigMap + 첫 복제 Job + IP 확인 CronJob)
├── lib.sh                           공통 함수 (직접 실행하지 않음)
├── connect-replication.sh           첫 복제 연결 (첫 배포. 전체 복사 없음)
├── rebuild-replication.sh           재구축 (Azure 에 데이터가 있을 때 전체 복사 → 복제)
├── failover.sh                      장애 전환
├── recover-missed.sh                놓친 데이터 꺼내기
└── k8s/
    ├── config.env                   접속 주소 등 비밀이 아닌 값 → ConfigMap db-replication-config
    ├── connect-replication-job.yaml 첫 복제 Job (자동)
    └── manual/                      ⚠ ArgoCD 에 절대 넣지 않는다
        ├── azure-reset-job.yaml     Azure 운영 DB 비우기 · 시작 위치 확인 (AKS 에서 실행)
        ├── rebuild-replication-job.yaml
        ├── failover-job.yaml
        └── recover-missed-job.yaml
```

- 스크립트는 ConfigMap `db-scripts` 로 올라가고, Job 이 `/scripts` 로 읽는다. 스크립트를 고치면 Git 에 올려 ArgoCD 가 ConfigMap 을 갱신하게 한다.
- `kustomization.yaml` 이 스크립트와 같은 폴더에 있는 이유: kustomize 는 자기 폴더 밖(`../`) 파일을 읽지 못한다.
- azure-reset · rebuild-replication · failover · recover-missed 를 `manual/` 에 따로 둔 이유: `kubectl apply -f k8s/` 처럼 폴더째 올리는 실수로 전환이 일어나지 않게.

## 작업별 요약

| 작업 | 누가 · 언제 | 무엇을 | 이미지 |
|---|---|---|---|
| Azure 비우기 | 사람이 첫 복제 전에 한 번, **AKS 에서** | 설정 · 복제 계정 확인 → 운영 DB `schedule` 비우기(**데이터 모두 삭제**) → 복제 시작 위치 출력 | `mysql:8.4` |
| 첫 복제 연결 | 시작 위치를 `config.env` 에 적은 뒤 ArgoCD 가 한 번, EKS 에서 | RDS 에 앱 계정 만들기 → RDS 설정 확인 → 시작 위치부터 복제 연결. **전체 복사(덤프)는 하지 않는다** | `mysql:8.4` |
| 재구축 | 사람이 RDS 를 새로 만들었거나 복제가 3일 넘게 끊겼을 때, EKS 에서 | Azure 운영 DB 덤프(읽기만) → RDS 에 넣기 → 덤프 시점부터 복제 연결. 서비스는 멈추지 않는다 | `mysql:8.4` |
| 장애 전환 | 사람이 Azure 장애라고 판단했을 때 | 적용 다 될 때까지 대기 → 복제 멈춤 → 위치를 `dr_ops` 에 기록 → 원본 연결 끊기 | `mysql:8.4` |
| 놓친 데이터 꺼내기 | 사람이 Azure 복구 뒤, binlog 보관 기간(3일) 안에 | 기록한 위치부터 Azure binlog 를 꺼내 `dr_ops` 에 저장. **반영은 사람이 판단** | `mysql:8.4` + initContainer 가 받은 `mysqlbinlog` |

모든 Job: 자동 재시도 없음(`backoffLimit: 0`), root 아님(uid 999), 루트 파일시스템 읽기 전용, 필요한 비밀번호만 넣음.

## 앱 계정 (petclinic)

Azure 와 RDS 는 계정 이름은 같고 **비밀번호는 다르다**. 한쪽 비밀번호가 유출돼도 다른 쪽 DB 는 안전하게 하기 위해서다.

| | Azure MySQL | RDS |
|---|---|---|
| 비밀번호 | Key Vault (`core/azure/modules/db-app-account`) | Secrets Manager (`core/aws/modules/db-app-account`) |
| 계정을 만드는 곳 | k8s 저장소 Job `addon/db-account/azure` | 첫 복제 Job (`connect-replication.sh` 0번) |

- RDS 복제 필터가 `schedule.%` 만 받아서 계정 변경은 넘어오지 않는다. 그래서 Azure 비밀번호가 RDS 를 덮어쓰지 않는다. 장애 전환 때 비밀번호를 바꿀 필요가 없다.
- RDS 비밀번호 교체: `core/aws/modules/db-app-account` 의 `password_version` 을 올려 apply → `db-replication-secret` 이 새 값으로 바뀐 것을 확인 → `connect-replication` Job 을 지워 다시 돌린다 → was 가 떠 있으면 재시작.
- failback 때 RDS → Azure 로 복제해도 Azure 는 계정 변경을 받지 않는다 (Azure Data-in Replication 문서).

## 복제 계정 (repl_user)

RDS 가 Azure MySQL 에 로그인해서 binlog 를 가져갈 때 쓰는 계정. Azure 에만 있다.

- **만드는 일은 Azure 쪽 Job 이 한다.** 그래서 AWS 에는 Azure 관리자 비밀번호를 두지 않는다. AWS 가 유출돼도 Azure DB 를 읽을 수는 있지만 바꾸거나 지울 수는 없다.
- 비밀번호는 `core/azure/modules/db-repl-account` 가 만들어 Key Vault 와 Secrets Manager 에 같은 값으로 넣는다 (로그인하는 쪽과 받는 쪽이 같아야 한다).

## 기록 저장: RDS 의 `dr_ops` 스키마

Pod 는 끝나면 사라지므로 기록은 RDS 안에 남긴다 (S3 를 쓰지 않는다).

| 테이블 | 쓰는 곳 | 내용 |
|---|---|---|
| `dr_ops.failover_record` | failover | 전환 시각(UTC) · 원본 주소 · RDS 가 적용을 마친 binlog 파일 · 위치 |
| `dr_ops.missed_extract` | recover-missed | 꺼낸 파일 3개(요약 · 읽는 용 · 원본). 큰 파일은 6 MiB 씩 나눠 여러 행 |

- Azure 에 없는 스키마라 복제와 충돌하지 않는다. 앱 계정에는 권한을 주지 않는다 (DB 관리자만).
- failback 때 RDS → Azure 로 복제하면 `dr_ops` 는 제외한다.
- RDS 를 새로 만들면 기록도 없으므로 첫 복제가 맞게 다시 돈다.

## 재실행 방지

| 상황 | 동작 |
|---|---|
| 접속 안 됨 (주소 · 비밀번호 · VPN · 보안 그룹) | 시작하자마자 실패 |
| 첫 복제: 이미 복제 원본이 등록됨 | 앱 계정 비밀번호만 맞추고 성공 종료 |
| 첫 복제: 등록은 있는데 복제가 돌지 않고 RDS 에 테이블도 없음 (연결 실패) | 옛 등록을 지우고 새로 연결 |
| 첫 복제: `dr_ops.failover_record` 에 기록이 있음 (전환 이후) | 앱 계정 비밀번호만 맞추고 성공 종료 → 다시 연결은 사람이 판단 |
| 첫 복제: RDS 앱 DB 에 테이블이 이미 있음 | 실패 |
| 첫 복제: 시작 위치가 `CHANGE_ME` | 앱 계정만 맞추고 실패 |
| Azure 비우기: was 가 접속 중 · RDS 가 이미 복제를 받는 중 · `CONFIRM_ERASE` 가 `schedule` 이 아님 | 실패 (지우지 않는다) |
| 재구축: RDS 앱 DB 에 테이블이 있음 · 복제가 정상으로 돌고 있음 · 장애 기록이 있음 · Azure 에 접속 안 됨 | 실패 (RDS 를 바꾸지 않는다) |
| failover: 기록이 이미 있음 · 복제 원본이 없음 | 실패 |
| recover-missed: 기록이 없음 · Azure 에 해당 binlog 가 없음 | 실패 |

## 준비

| 항목 | 어디서 | 비고 |
|---|---|---|
| RDS 파라미터: 복제 필터 `replicate-wild-do-table = schedule.%` · `lower_case_table_names = 1` · GTID ON | `core/aws/modules/rds/locals.tf` | 첫 복제가 검사한다 |
| `k8s/config.env` 의 `START_BINLOG_FILE` · `START_BINLOG_POS` | 이 폴더 | azure-reset Job 로그에 나온다. `CHANGE_ME` 그대로면 첫 복제 Job 이 Failed |
| 네임스페이스 `db-ops` | k8s 저장소 | |
| Secret `db-replication-secret` (`REPL_PASSWORD` · `RDS_ADMIN_PASSWORD` · `APP_PASSWORD`) | k8s 저장소 `addon/db-account/aws` | 비밀번호를 Secret 으로 받으므로 Job 에 AWS 권한(IAM)은 필요 없다 |
| ArgoCD Application → 이 폴더(`bootstrap-DB`) | k8s 저장소 `argocd/aws/db-replication.yaml` | 이 폴더의 파일이 바뀌면 첫 복제 Job 이 다시 뜬다. 이미 연결됐으면 앱 계정 비밀번호만 맞추고 끝난다 |
| Azure ↔ AWS VPN · RDS → Azure MySQL 3306 | 네트워크 | 첫 복제에 필요 |
| EKS → Azure MySQL 3306 | 네트워크 | **재구축 · recover-missed 만 필요**. 지금은 막혀 있다 (첫 복제 · failover 는 필요 없다) |
| 노드 → 인터넷(`repo.mysql.com`) | NAT | recover-missed 의 initContainer 만 필요 |
| 복제 계정 `repl_user` (읽기 · 복제) | k8s 저장소 Job `addon/db-account/azure` | **첫 복제보다 먼저** 돌아야 한다. 없으면 첫 복제가 접속 실패로 멈춘다 |
| 사람에게 `db-ops` 네임스페이스 권한 (SSO, 2명 이상) | 팀장 승인 | 저장소 규칙("팀원은 클라우드 자격 증명이 없다")의 예외 |

## 실행

### 첫 복제

⚠ Azure 운영 DB(`schedule`)의 데이터를 모두 지우고 시작한다. 이미 데이터가 쌓인 뒤에는 이 방법을 쓰지 않는다.

**AKS 에서 (Azure Cloud Shell)**

1. was 를 멈춘다. 2번부터 4번까지 서비스가 멈춘다.

```bash
kubectl -n prod-petclinic scale deploy/was --replicas=0
```

2. `k8s/manual/azure-reset-job.yaml` 의 `CONFIRM_ERASE` 를 `schedule` 로 바꿔 apply 한다. (바꾼 값은 커밋하지 않는다)
3. 로그의 `START_BINLOG_FILE` · `START_BINLOG_POS` 두 줄을 복사한다.

```bash
kubectl -n db-ops logs -f job/azure-reset
```

4. was 를 다시 켠다. Flyway 가 빈 DB 에 테이블을 만든다.

```bash
kubectl -n prod-petclinic scale deploy/was --replicas=2
```

**EKS 에서 (Bastion). binlog 보관 기간 3일 안에**

5. 두 줄을 `k8s/config.env` 에 적어 main 에 올린다. ArgoCD 가 실패해 있던 Job 을 새로 띄워 연결한다 (몇 분 걸린다). 로그로 확인한다.

```bash
kubectl -n db-ops logs -f job/connect-replication
```

`Replica_IO_Running` · `Replica_SQL_Running` 이 `Yes` 이고 `Seconds_Behind_Source` 가 0 이면 끝이다.
성공한 Job 은 앱 비밀번호를 교체할 때 말고는 지우지 않는다.

### 원본 IP 가 바뀌었을 때 (자동)

RDS 는 Azure MySQL 의 이름을 찾지 못해 원본을 IP 로 등록한다. CronJob `watch-source-ip` 가 5분마다 확인한다.

| 상태 | 하는 일 |
|---|---|
| 복제 정상 · 장애 전환 뒤 · 사람이 멈춤 | 아무것도 안 함 |
| 끊김, IP 그대로 | RDS 가 재연결을 포기했으면 다시 시작 |
| 끊김, IP 바뀜 | 적용한 위치를 `dr_ops.source_change` 에 저장 → 옛 등록 삭제 → 새 IP 로 그 위치부터 연결 |

- 새 IP 는 Azure DNS 를 직접 읽는다. 권한은 `core/vpn/modules/repl-ip-reader` 가 만들고, 배포 출력 `replication_ip_reader.client_id` 를 `k8s/config.env` 의 `AZURE_CLIENT_ID` 에 적어야 동작한다.
- 다시 연결된 뒤 `k8s/config.env` 의 `AZURE_HOST` 도 새 IP 로 고친다 (재구축 때 쓴다).
- 끊긴 지 3일이 넘어 binlog 가 지워졌으면 실패로 끝난다. 아래 재구축을 한다.
- EKS 클러스터를 새로 만들면 토큰 발급 주소가 바뀌므로 `core/vpn` 을 다시 배포한다.

```bash
kubectl -n db-ops logs -l app.kubernetes.io/name=watch-source-ip --tail=50
```

### 재구축 (사람, Azure 에 실제 데이터가 있을 때)

AWS(RDS)를 새로 만들었거나, 복제가 3일(binlog 보관 기간) 넘게 끊겨 이어받을 수 없을 때 쓴다. Azure 서비스는 멈추지 않는다.

⚠ 이때 azure-reset 은 절대 쓰지 않는다. 운영 데이터가 모두 지워진다.

1. 네트워크 담당자에게 EKS 서브넷 → Azure MySQL 3306 을 열어 달라고 한다.
2. RDS 를 새로 만든 경우는 이미 비어 있으므로 3번으로 간다. RDS 에 옛 데이터가 남아 있으면 **RDS 에 접속한 것을 확인하고** 비운다. Azure 에서 실행하면 운영 데이터가 지워진다.

```sql
-- RDS 에서만 실행한다
CALL mysql.rds_reset_external_source;
DROP DATABASE schedule;
CREATE DATABASE schedule CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
```

3. Job 을 띄운다. 트래픽이 적은 시간에 한다 (덤프를 시작할 때 아주 잠깐 쓰기를 잠근다).

```bash
kubectl apply -f bootstrap-DB/k8s/manual/rebuild-replication-job.yaml
```

```bash
kubectl -n db-ops logs -f job/rebuild-replication
```

4. `Replica_IO_Running` · `Replica_SQL_Running` 이 `Yes` 이고 `Seconds_Behind_Source` 가 0 인지 확인한 뒤, 1번에서 연 길을 닫는다.

RDS 를 새로 만들면 ArgoCD 가 `connect-replication` Job 을 먼저 띄워 옛 시작 위치 때문에 실패할 수 있다(오류 1236). 그대로 재구축 Job 을 띄우면 그 등록을 지우고 새로 연결한다.

### 장애 전환 (사람)

1. Azure 장애라고 판단한다. 잠깐 끊긴 것을 장애로 보고 실행하면 Azure 가 살아난 뒤 양쪽에 따로 데이터가 쌓인다.
2. 팀 채널에 공지한다.
3. Job 을 띄운다. **apply 하는 것 자체가 전환 결정**이다. 스크립트는 중간에 묻지 않는다.

```bash
kubectl apply -f bootstrap-DB/k8s/manual/failover-job.yaml
```

```bash
kubectl -n db-ops logs -f job/failover
```

4. 로그의 `기록함 (id / 시각 UTC / 원본 / 파일 / 위치)` 줄을 장애 기록 문서에 옮겨 적는다.
5. 앱을 AWS 로 전환한다 (RTO 4시간).

기록을 넣기 전에 실패하면 복제는 멈췄지만 연결은 끊지 않은 상태다. 로그 안내대로 `CALL mysql.rds_start_replication;` 으로 되돌릴 수 있다.

### 놓친 데이터 꺼내기 (사람, Azure 복구 뒤)

```bash
kubectl apply -f bootstrap-DB/k8s/manual/recover-missed-job.yaml
```

```bash
kubectl -n db-ops logs -f job/recover-missed
```

로그에는 표별 변경 개수와 `run_id`, 꺼내 보는 명령만 나온다. 파일 받기 (RDS 관리자 접속 정보로, `<run_id>` 는 로그 값):

```bash
mysql -N -B -e "SELECT REPLACE(TO_BASE64(content), '\n', '') FROM dr_ops.missed_extract WHERE run_id = '<run_id>' AND file_name = 'missed-readable.txt' ORDER BY seq" | base64 -d > missed-readable.txt
```

- `missed-readable.txt`: 사람이 읽는 용도. `missed-raw.sql`: 다시 실행할 수 있는 원본. **그대로 RDS 에 넣지 않는다.**
- AWS 에서 이미 같은 데이터가 바뀌었는지 확인하고, 필요한 것만 골라 반영한다.
- 실제 고객 데이터다. 반영이 끝나면 `DELETE FROM dr_ops.missed_extract WHERE run_id = '<run_id>';` 하고 받은 파일도 지운다.
- 다시 꺼내려면 `kubectl -n db-ops delete job recover-missed` 후 다시 apply (매번 새 `run_id`).

### 정리 (다음 장애 대비)

모든 확인이 끝나면 `dr_ops.failover_record` 를 비우고 failover · recover-missed Job 을 지운다. 기록이 남아 있으면 다음 failover 가 막힌다.

## 직접 실행 (테스트용)

Job 이 아니어도 RDS · Azure 에 닿는 곳이면 그대로 돈다. 비밀번호가 환경변수에 없으면 터미널에서 묻는다 (터미널이 없으면 실패).
변수 목록은 `lib.sh` 맨 위 주석 참고.

```bash
AZURE_HOST=<Azure 주소> RDS_HOST=<RDS 주소> START_BINLOG_FILE=<파일> START_BINLOG_POS=<위치> ./connect-replication.sh
```

로컬 테스트 (2026-12-29, 첫 복사 없이 비우고 시작 · GTID ON): Azure 비우기 → was(Flyway)가 테이블 생성 → 시작 위치부터 복제 연결 → 두 DB 가 완전히 같음, was 접속 중 · 확인값 없음 · 이미 복제 중이면 비우지 않고 멈춤, 시작 위치가 없으면 연결하지 않고 멈춤, 재실행 건너뜀까지 확인. RDS 저장 프로시저는 흉내 낸 것이라 실제 RDS 에서는 아직 안 해 봄.

로컬 테스트 (2026-12-29, 재구축): 옛 binlog 가 지워진 Azure + 새로 만든 RDS 에서, 쓰기가 계속되는 동안 전체 복사 → 복제 연결 → 두 DB 가 완전히 같음(users 401 · quests 131072). 옛 시작 위치로 실패한 등록 정리, RDS 를 비우고 다시 만들기, Azure 길이 막힘 · RDS 에 테이블 있음 · 장애 기록 있음이면 멈춤까지 확인. 실제 Azure · RDS 로는 아직 안 해 봄.

아래 12월 18일 · 23일 테스트는 덤프로 첫 복제를 하던 이전 방식이다.

로컬 테스트 (2026-12-18): MySQL 8.4 컨테이너 2대(RDS 저장 프로시저 `mysql.rds_*` 는 흉내), Pod 와 같은 보안 설정으로 첫 복제 → 재실행 건너뜀 → 장애 전환 → 전환 뒤 첫 복제 건너뜀 · failover 재실행 막힘 → initContainer 의 `mysqlbinlog` 로 놓친 변경 꺼내기까지 확인. 실제 Azure · RDS 로는 아직 안 해 봄.

로컬 테스트 (2026-12-23, 앱 비밀번호 분리): 복제 연결 뒤 Azure 에서 `petclinic` 비밀번호와 `mysql.__` 테이블을 바꿔도 RDS 비밀번호 유지 · 데이터 복제 정상, Job 재실행으로 RDS 비밀번호 교체, 장애 전환 뒤 앱 계정으로 쓰기까지 확인. 실제 RDS 가 필터 `mysql.%` 를 받는지는 아직 확인 전.

로컬 테스트 (2026-12-23, 복제 계정을 Azure Job 으로 이동): Azure 문서에 적힌 관리자 권한만으로 `repl_user` 생성, Azure 관리자 비밀번호 없이 덤프 · 복제 연결 · 놓친 변경 꺼내기, `repl_user` 로 쓰기 · 삭제가 거부되는 것, Azure 가 꺼진 상태에서 RDS 앱 비밀번호 교체까지 확인.

## 수정사항 (메모)

- RDS 같은 경우 8.0 버전이 지원이 끝나 가는 버전이라 추가 비용이 붙음
- RDS 8.0 같은 경우 기본 값이 COMMIT_ORDER 방식 커밋이 다른 행이더라도 앞에걸 먼저 하고 잠금을 풀고 다음 걸 진행하는 방식  -> 언제 커밋됐나를 봄
- RDS 8.4 는 WRITESET 방식 -> 어느 행을 건드렸나를 봤기 때문에 커밋이 언제 되든 행만 다르면 병령적으로 처리
- 물론 설정을 통하여 8.0도 WRITESET방식 사용가능
