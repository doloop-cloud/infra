#!/usr/bin/env bash
#
# bootstrap-DB/failover.sh — Azure 장애 때 RDS 를 쓰기 가능한 원본으로 바꾼다
#
# 언제: Azure 장애라고 사람이 판단했을 때만. 잠깐 끊긴 것을 장애로 보고 실행하면 안 된다
#       (Azure 가 살아난 뒤 양쪽에 따로 데이터가 쌓인다).
#       권한 있는 사람이 kubectl apply -f k8s/failover-job.yaml 로 Job 을 띄운다.
#       Job 을 띄우는 것 자체가 "전환한다" 는 결정이라, 스크립트는 중간에 묻지 않는다.
#       ArgoCD 자동 배포에는 절대 넣지 않는다.
# 어디서: EKS 안의 Job Pod (RDS 에 닿는 곳). Azure 접속은 필요 없다.
#
# 순서:
#   0. 이미 전환했거나 이전 장애 기록이 남아 있으면 멈춘다
#   1. RDS 가 이미 받은 변경을 다 적용할 때까지 기다린다
#   2. 복제를 멈춘다 (아직 되돌릴 수 있다: CALL mysql.rds_start_replication;)
#   3. ★ 어디까지 적용했는지(binlog 파일 · 위치)를 RDS 의 dr_ops.failover_record 에 남긴다
#      → connect-replication.sh 는 이 기록이 있으면 자동 연결을 하지 않고, recover-missed.sh 는 이 위치부터 꺼낸다
#      기록이 들어간 것을 확인하기 전에는 4번으로 가지 않는다
#   4. 원본 연결을 끊는다 → RDS 가 쓰기 가능한 원본이 된다 (되돌릴 수 없는 단계)
#
# 사용법 (직접 실행할 때):
#   RDS_HOST=doloop-dr-mysql-main.xxxx.ap-northeast-2.rds.amazonaws.com ./failover.sh
#
# 환경변수 WAIT_TIMEOUT (초, 기본 1800): 1번에서 최대 얼마나 기다릴지 (Job 의 제한 시간은 이보다 길게)

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

WAIT_TIMEOUT="${WAIT_TIMEOUT:-1800}"

need_cmd mysql
load_rds_admin

#
# 0. 시작 전 검사
#
log "0. 시작 전 검사"
records="$(failover_record_count)"
(( records == 0 )) ||
  die "RDS 에 장애 기록이 이미 ${records}개 있다 ($DR_SCHEMA.failover_record). 이미 전환했거나 이전 장애가 정리되지 않았다."
[[ -n "$(replica_field Source_Host)" ]] || die "RDS 에 복제 원본이 없다. 이미 전환했는지 확인한다."

echo "현재 복제 상태:"
show_replica_summary

#
# 1. 받은 변경을 다 적용할 때까지 대기
#
log "1. RDS 가 받은 변경을 다 적용할 때까지 대기 (최대 ${WAIT_TIMEOUT}초)"
# 받은 위치(Source_Log_File · Read_Source_Log_Pos) = 적용한 위치(Relay_Source_Log_File · Exec_Source_Log_Pos) 이면 다 적용한 것
# 병렬 적용이어도 replica_preserve_commit_order=ON 이라 Exec_Source_Log_Pos 앞쪽은 빠짐없이 적용되어 있다
start=$SECONDS
while :; do
  read_pos="$(replica_field Source_Log_File)/$(replica_field Read_Source_Log_Pos)"
  exec_pos="$(replica_field Relay_Source_Log_File)/$(replica_field Exec_Source_Log_Pos)"
  [[ "$read_pos" == "$exec_pos" ]] && break
  [[ "$(replica_field Replica_SQL_Running)" == "Yes" ]] ||
    die "적용 스레드가 멈춰 있다: $(replica_field Last_SQL_Error)"
  (( SECONDS - start < WAIT_TIMEOUT )) || die "${WAIT_TIMEOUT}초 안에 적용이 끝나지 않았다. 받은 $read_pos · 적용 $exec_pos"
  echo "  받은 $read_pos · 적용 $exec_pos → 10초 뒤 다시 확인"
  sleep 10
done
echo "  다 적용함: $exec_pos"

#
# 2. 복제 멈추기 (아직 되돌릴 수 있다)
#
log "2. 복제 멈추기"
rds_sql "CALL mysql.rds_stop_replication;"
# 멈춘 뒤에 읽어야 위치가 더 움직이지 않는다. 기록하는 것은 "적용을 마친" 위치다
SOURCE_HOST="$(replica_field Source_Host)"
BINLOG_FILE="$(replica_field Relay_Source_Log_File)"
BINLOG_POS="$(replica_field Exec_Source_Log_Pos)"
undo="되돌리려면 CALL mysql.rds_start_replication; (원본 연결은 아직 끊지 않았다)"
[[ "$SOURCE_HOST" =~ ^[A-Za-z0-9._:-]+$ ]] || die "원본 주소를 읽지 못했다: '$SOURCE_HOST'. $undo"
[[ "$BINLOG_FILE" =~ ^[A-Za-z0-9._-]+$ ]] || die "binlog 파일 이름을 읽지 못했다: '$BINLOG_FILE'. $undo"
[[ "$BINLOG_POS" =~ ^[0-9]+$ ]] || die "binlog 위치를 읽지 못했다: '$BINLOG_POS'. $undo"

#
# 3. ★ 위치 기록 → RDS dr_ops
#
log "3. ★ 어디까지 적용했는지 기록 → $DR_SCHEMA.failover_record"
ensure_dr_schema || die "$DR_SCHEMA 스키마를 만들지 못했다. $undo"
rds_sql "INSERT INTO \`$DR_SCHEMA\`.failover_record (failover_at, source_host, binlog_file, binlog_pos)
         VALUES (UTC_TIMESTAMP(), '$SOURCE_HOST', '$BINLOG_FILE', $BINLOG_POS);" ||
  die "기록을 넣지 못했다. $undo"

saved="$(rds_sql "SELECT CONCAT_WS(' / ', id, failover_at, source_host, binlog_file, binlog_pos)
                  FROM \`$DR_SCHEMA\`.failover_record ORDER BY id DESC LIMIT 1")"
[[ "$saved" == *" / $BINLOG_FILE / $BINLOG_POS" ]] || die "기록이 확인되지 않는다: '$saved'. $undo"
echo "  기록함 (id / 시각 UTC / 원본 / 파일 / 위치): $saved"   # Job 로그(kubectl logs)에도 남긴다

#
# 4. RDS 를 원본으로 (여기부터 되돌릴 수 없다)
#
log "4. 원본 연결 끊기"
rds_sql "CALL mysql.rds_reset_external_source;"

[[ -z "$(replica_field Source_Host)" ]] || die "원본 연결이 아직 남아 있다. SHOW REPLICA STATUS 를 확인한다."

log "완료: RDS 가 원본이 되었다"
cat <<EOF

다음 할 일 (RTO 4시간 안):
  1. EKS 에 앱 배포 (Argo CD) · DB 주소를 RDS 로
  2. 사용자 접속을 AWS 로 전환 · 동작 확인
  3. 장애 기록 문서에 위 기록 값 · 이 Job 로그를 옮겨 적는다
  4. Azure 가 복구되면 recover-missed Job 으로 놓친 변경 꺼내기 (binlog 보관 기간 안에)
EOF
