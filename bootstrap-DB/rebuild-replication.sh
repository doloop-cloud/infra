#!/usr/bin/env bash
#
# bootstrap-DB/rebuild-replication.sh — Azure 에 실제 데이터가 있을 때 RDS 복제를 처음부터 다시 만든다 (재구축)
#
# 방식: Azure 운영 DB 를 전체 복사(덤프)해 RDS 에 넣고, 덤프를 뜬 순간의 binlog 위치부터 복제를 잇는다.
#       복사하는 동안 Azure 에 새로 쌓인 변경도 빠지지 않는다. was 를 멈추지 않고, Azure 데이터를 바꾸지 않는다.
#
# 언제: AWS(RDS)를 새로 만들었을 때, 또는 복제가 binlog 보관 기간(3일) 넘게 끊겨 이어받을 수 없을 때.
#       첫 배포(Azure 에 데이터 없음)는 connect-replication.sh 를 쓴다.
#       권한 있는 사람이 kubectl apply -f k8s/manual/rebuild-replication-job.yaml 로 Job 을 띄운다. ArgoCD 에는 넣지 않는다.
# 어디서: EKS 안의 Job Pod. RDS 와, VPN 너머 Azure MySQL 에 둘 다 닿아야 한다.
#         ⚠ EKS 서브넷 → Azure MySQL 3306 을 먼저 연다. 끝나면 닫아도 복제는 계속된다 (RDS 가 직접 접속).
#
# 아래 경우에는 덮어쓰지 않고 멈춘다.
#   - RDS 에 장애 기록(dr_ops.failover_record)이 있다 → 장애 전환 이후. RDS 데이터가 더 최신일 수 있다
#   - RDS 의 앱 DB 에 테이블이 있다                   → 비워도 되는지 사람이 판단하고 직접 비운다
#   - RDS 가 지금 복제를 정상으로 받고 있다
#
# 순서:
#   1. RDS  : 덮어써도 되는지 · 설정 확인
#   2. Azure: 복제 계정으로 접속 · 설정 확인
#   3. Azure: 덤프 (덤프 시점의 binlog 위치가 파일에 같이 적힌다)
#   4. RDS  : 앱 계정 만들기 · 덤프 넣기
#   5. RDS  : 덤프 시점부터 복제 시작 → 상태 확인

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

need_cmd mysql mysqldump
load_rds_admin
ask_secret APP_PASSWORD "RDS 의 앱 계정($APP_USER) 비밀번호"

#
# 1. RDS 확인 (아직 아무것도 바꾸지 않는다)
#
log "1. RDS: 덮어써도 되는지 · 설정 확인"

records="$(failover_record_count)"
(( records == 0 )) ||
  die "RDS 에 장애 기록이 ${records}개 있다 ($DR_SCHEMA.failover_record). 장애 전환 뒤라 RDS 데이터가 더 최신일 수 있다. 사람이 먼저 정리한다."

[[ "$(rds_sql "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name = '$DB_NAME'")" == "1" ]] ||
  die "RDS 에 $DB_NAME DB 가 없다. 빈 DB 를 먼저 만든다."
tables="$(rds_sql "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = '$DB_NAME'")"
(( tables == 0 )) ||
  die "RDS 의 $DB_NAME 에 테이블이 ${tables}개 있다. 덮어쓰지 않는다. 정말 다시 만들 것이면 README '재구축' 의 순서로 RDS 를 비운 뒤 다시 실행한다."

# RDS 를 새로 만들면 ArgoCD 가 띄운 connect-replication 이 옛 시작 위치로 등록해 두고 실패했을 수 있다.
# 테이블이 없고 복제도 돌지 않으면 쓸모없는 등록이다 → 4번에서 지우고 새로 등록한다
old_source="$(replica_field Source_Host)"
if [[ -n "$old_source" ]]; then
  [[ "$(replica_field Replica_IO_Running)" != "Yes" || "$(replica_field Replica_SQL_Running)" != "Yes" ]] ||
    die "RDS 가 이미 복제를 정상으로 받고 있다 (원본 $old_source). 재구축할 필요가 없다."
  warn "멈춰 있는 옛 복제 등록이 있다: $(replica_field Last_IO_Error) $(replica_field Last_SQL_Error)"
fi
check_rds_settings
# IP 변경 CronJob 이 중단되며 남긴 옛 위치가 있으면 닫는다. 두면 덤프를 넣는 도중에 CronJob 이 그 위치로 연결한다
close_source_change

#
# 2. Azure 확인
#
log "2. Azure: 복제 계정으로 접속 · 설정 확인"
load_azure_repl
(( ${#REPL_PASSWORD} <= 32 )) || die "복제 계정 비밀번호는 32자 이하여야 한다 (RDS 제한)."
azure_set="$(azure_sql "SELECT CONCAT_WS(' ', @@log_bin, @@binlog_format, @@binlog_row_image, @@gtid_mode, @@lower_case_table_names)")"
[[ "$azure_set" == "1 ROW FULL ON 1" ]] ||
  die "Azure 설정이 다르다: '$azure_set' (기대: 1 ROW FULL ON 1 = log_bin · binlog_format · binlog_row_image · gtid_mode · lower_case_table_names)"
echo "  설정 정상 · binlog 보관 $(azure_sql "SELECT @@binlog_expire_logs_seconds")초"

#
# 3. Azure 덤프
#
log "3. Azure: 덤프"
DUMP="$WORK_DIR/$DB_NAME.sql"
# --single-transaction : 한 시점의 스냅샷으로 덤프한다. 덤프하는 동안 앱이 계속 써도 된다 (InnoDB)
# --source-data=2      : 스냅샷을 찍은 순간의 binlog 위치를 덤프 파일에 주석(--)으로 적는다
#                        (그 순간 아주 잠깐 쓰기 잠금을 건다 → 트래픽이 적은 시간에 실행한다. 복제 계정의 RELOAD 권한을 쓴다)
# --set-gtid-purged=OFF: GTID 목록을 넣지 않는다 (RDS 관리자는 그 값을 바꿀 권한이 없다)
# --no-tablespaces     : 관리형 DB 에서 없는 PROCESS 권한 오류 방지
mysqldump --defaults-extra-file="$WORK_DIR/azure_repl.cnf" \
  --single-transaction --source-data=2 --set-gtid-purged=OFF --no-tablespaces \
  --routines --triggers --events --databases "$DB_NAME" >"$DUMP" ||
  die "덤프에 실패했다. RDS 는 아직 바뀌지 않았다. 위 오류를 고친 뒤 다시 실행한다."

# 덤프 파일의 이 줄에서 위치를 꺼낸다:
#   -- CHANGE REPLICATION SOURCE TO SOURCE_LOG_FILE='mysql-bin.000005', SOURCE_LOG_POS=1000;
pos_line="$(grep -m1 -E "^-- CHANGE (REPLICATION SOURCE|MASTER) TO" "$DUMP" || true)"
BINLOG_FILE="$(sed -nE "s/.*_LOG_FILE='([^']+)'.*/\1/p" <<<"$pos_line")"
BINLOG_POS="$(sed -nE 's/.*_LOG_POS=([0-9]+).*/\1/p' <<<"$pos_line")"
[[ "$BINLOG_FILE" =~ ^[A-Za-z0-9._-]+$ && "$BINLOG_POS" =~ ^[0-9]+$ ]] ||
  die "덤프 파일에서 binlog 위치를 찾지 못했다. 복제 계정에 RELOAD · REPLICATION CLIENT 권한이 있는지 확인한다."
dump_tables="$(grep -c '^CREATE TABLE ' "$DUMP" || true)"
(( dump_tables > 0 )) || die "덤프에 테이블이 없다. Azure 의 $DB_NAME 을 확인한다."
echo "  덤프 완료: 테이블 ${dump_tables}개 · $(du -h "$DUMP" | cut -f1) · 시작 위치 $BINLOG_FILE / $BINLOG_POS"

#
# 4. RDS 에 넣기 (여기부터 RDS 가 바뀐다)
#
log "4. RDS: 앱 계정 만들기 · 덤프 넣기"
if [[ -n "$old_source" ]]; then
  rds_sql "CALL mysql.rds_reset_external_source;"
  echo "  옛 복제 등록을 지웠다"
fi
setup_app_account
# RDS 관리자에게는 SUPER 권한이 없어서 다른 계정 이름(DEFINER)이 붙은 트리거 · 뷰를 만들 수 없다 → 지운다
sed -E 's/DEFINER=`[^`]+`@`[^`]+`//g' "$DUMP" |
  mysql --defaults-extra-file="$WORK_DIR/rds.cnf" ||
  die "덤프를 넣다가 실패했다. RDS 의 $DB_NAME 에 테이블이 일부만 있을 수 있다. README '재구축' 의 순서로 비운 뒤 다시 실행한다. (Azure 는 바뀌지 않았다)"
tables="$(rds_sql "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = '$DB_NAME' AND table_type = 'BASE TABLE'")"
(( tables == dump_tables )) || die "RDS 의 테이블 수(${tables})가 덤프(${dump_tables})와 다르다."
echo "  넣기 완료: 테이블 ${tables}개. 덤프 파일은 스크립트가 끝날 때 지운다."

#
# 5. 복제 시작
#
log "5. RDS: 덤프 시점부터 복제 시작"
start_replication "$BINLOG_FILE" "$BINLOG_POS"

log "완료: Azure → RDS 복제가 돌고 있다 (Seconds_Behind_Source 가 0 이면 다 따라잡은 것). EKS → Azure 길은 이제 닫아도 된다"
