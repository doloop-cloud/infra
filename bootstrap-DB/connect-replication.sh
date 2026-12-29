#!/usr/bin/env bash
#
# bootstrap-DB/connect-replication.sh — Azure MySQL(원본) → RDS(복사본) 복제를 처음 연결한다
#
# 방식: 전체 복사(덤프)를 하지 않는다. 비어 있는 상태의 Azure binlog 위치부터 복제한다.
#       그 뒤 was(Flyway)가 만든 테이블과 데이터가 모두 복제로 들어온다.
#
# 언제: Azure 비우기 Job(k8s/manual/azure-reset-job.yaml, AKS 에서 실행)이 끝나고,
#       그 로그의 시작 위치를 k8s/config.env 에 적은 뒤 1번. (binlog 보관 기간 3일 안에)
# 어디서: EKS 안의 Job Pod. RDS 에만 접속한다. Azure 에는 RDS 가 직접 접속하므로 EKS → Azure 길은 필요 없다.
#
# 아래 경우에는 앱 계정만 맞추고 복제는 건드리지 않는다 (자동으로 다시 떠도 안전하게).
#   - RDS 에 이미 복제 원본이 등록되어 있다              → 정상 종료
#     (단, 복제가 돌지 않고 테이블도 하나 없으면 연결에 실패한 등록이다 → 지우고 새로 등록한다)
#   - RDS 에 장애 기록(dr_ops.failover_record)이 있다   → 장애 전환 이후. 사람이 판단. 정상 종료
#   - RDS 의 앱 DB 에 이미 테이블이 있다                 → 빈 DB 가 아님. 실패로 멈춘다
#   - 시작 위치를 아직 안 적었다 (CHANGE_ME)             → 실패로 멈춘다
#
# 순서:
#   0. 앱 계정($APP_USER) 만들기 · 비밀번호 맞추기 (비밀번호 교체 때 다시 실행하면 된다)
#   1. 재실행 방지 검사 · RDS 설정 확인
#   2. binlog 보관 시간 설정 · 원본 등록 · 복제 시작 → 상태 확인
#
# ⚠ Azure 에 실제 데이터가 쌓인 뒤 RDS 를 새로 만들었다면 이 스크립트가 아니라 rebuild-replication.sh 를 쓴다

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# 할 일이 없어서 정상으로 끝낸다 (Job 이 Completed 로 남는다)
done_nothing() {
  log "건너뜀: $*"
  exit 0
}

need_cmd mysql
load_rds_admin
ask_secret APP_PASSWORD "RDS 의 앱 계정($APP_USER) 비밀번호"

#
# 0. 앱 계정
#
log "0. 앱 계정($APP_USER) 만들기 · 비밀번호 맞추기"
setup_app_account

#
# 1. 재실행 방지 · 설정 확인
#
log "1. 재실행 방지 검사 · RDS 설정 확인"

tables="$(rds_sql "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = '$DB_NAME'")"

# ① 이미 연결됨. 복제가 돌고 있거나 받은 테이블이 있으면 건드리지 않는다
old_source="$(replica_field Source_Host)"
if [[ -n "$old_source" ]] && { (( tables > 0 )) ||
  [[ "$(replica_field Replica_IO_Running)" == "Yes" && "$(replica_field Replica_SQL_Running)" == "Yes" ]]; }; then
  show_replica_summary
  done_nothing "RDS 에 이미 복제 원본이 등록되어 있다. 정상인지는 위 상태(Running 두 개가 Yes)로 확인한다."
fi

# ② 장애 전환 이후. failover 뒤에는 복제 설정이 지워져 ①로는 못 막는다
records="$(failover_record_count)"
if (( records > 0 )); then
  done_nothing "RDS 에 장애 기록이 ${records}개 있다 ($DR_SCHEMA.failover_record). 장애 전환 이후이므로 사람이 판단해서 다시 연결한다."
fi

# ③ 빈 DB 여야 한다. 테이블이 있으면 복제로 들어올 CREATE TABLE 과 부딪힌다
[[ "$(rds_sql "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name = '$DB_NAME'")" == "1" ]] ||
  die "RDS 에 $DB_NAME DB 가 없다. 빈 DB 를 먼저 만든다."
(( tables == 0 )) ||
  die "RDS 의 $DB_NAME 에 이미 테이블이 ${tables}개 있다. 비우고 다시 연결할지 사람이 판단한다."

# ④ 복제 필터 · Azure 와 같아야 하는 값
check_rds_settings

# ⑤ 시작 위치
need_env AZURE_HOST START_BINLOG_FILE START_BINLOG_POS
[[ "$START_BINLOG_FILE" != "CHANGE_ME" && "$START_BINLOG_POS" != "CHANGE_ME" ]] ||
  die "시작 위치가 아직 없다. azure-reset Job 로그의 두 줄을 k8s/config.env 에 적어 main 에 올리면 ArgoCD 가 이 Job 을 다시 띄운다."
[[ "$AZURE_HOST" =~ ^[A-Za-z0-9.-]+$ ]] || die "AZURE_HOST 가 이상하다: '$AZURE_HOST'"
[[ "$START_BINLOG_FILE" =~ ^[A-Za-z0-9._-]+$ ]] || die "START_BINLOG_FILE 이 이상하다: '$START_BINLOG_FILE'"
[[ "$START_BINLOG_POS" =~ ^[0-9]+$ ]] || die "START_BINLOG_POS 가 숫자가 아니다: '$START_BINLOG_POS'"
ask_secret REPL_PASSWORD "복제 계정($REPL_USER) 비밀번호"
echo "  시작 위치: $START_BINLOG_FILE / $START_BINLOG_POS"

#
# 2. 원본 등록 · 복제 시작
#
log "2. 원본 등록 · 복제 시작"
# 여기까지 왔는데 등록이 있으면 연결에 실패해 아무것도 받지 못한 등록이다 (주소가 틀렸다 등)
if [[ -n "$old_source" ]]; then
  warn "연결에 실패한 옛 등록($old_source)을 지우고 새로 등록한다: $(replica_field Last_IO_Error) $(replica_field Last_SQL_Error)"
  rds_sql "CALL mysql.rds_reset_external_source;"
fi
start_replication "$START_BINLOG_FILE" "$START_BINLOG_POS"

echo "  지금 RDS $DB_NAME 의 테이블 수: $(rds_sql "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = '$DB_NAME'")"
log "완료: Azure → RDS 복제가 돌고 있다 (Seconds_Behind_Source 가 0 이면 다 따라잡은 것)"
