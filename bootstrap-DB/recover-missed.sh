#!/usr/bin/env bash
#
# bootstrap-DB/recover-missed.sh — Azure 복구 후, RDS 가 장애 순간 못 받은 변경을 Azure binlog 에서 꺼낸다
#
# 언제: failover.sh 로 전환한 뒤 Azure 가 다시 살아났을 때. Azure binlog 보관 기간(3일) 안에.
#       권한 있는 사람이 kubectl apply -f k8s/recover-missed-job.yaml 로 Job 을 띄운다. ArgoCD 에는 넣지 않는다.
# 어디서: EKS 안의 Job Pod (RDS 와, VPN 너머 Azure MySQL 에 둘 다 닿는 곳).
#
# 하는 일:
#   1. RDS 의 dr_ops.failover_record 에서 마지막 장애 기록(위치)을 읽는다 (failover.sh 가 남긴 것)
#   2. 그 위치 이후의 Azure binlog 를 꺼내 파일로 만든다
#        missed-readable.txt : 사람이 읽는 용도 (어떤 INSERT · UPDATE · DELETE 가 있었는지)
#        missed-raw.sql      : mysql 로 다시 실행할 수 있는 원본 형태 (그대로 넣지 않는다)
#        summary.txt         : 표별 변경 개수
#   3. 세 파일을 RDS 의 dr_ops.missed_extract 에 넣는다 (Pod 는 끝나면 사라지므로). Job 로그에는 요약만 남긴다
#
#   ⚠ 결과에는 실제 고객 데이터가 들어 있다. dr_ops 는 DB 관리자만 읽고, 반영이 끝나면 지운다.
#   RDS 의 앱 DB 에 자동으로 넣지 않는다. 장애 뒤 AWS 에 이미 새 데이터가 쌓였으므로
#   사람이 확인하고 필요한 데이터만 골라 반영한다.
#
# 사용법 (직접 실행할 때):
#   AZURE_HOST=10.0.1.4 RDS_HOST=doloop-dr-mysql-main.xxxx.ap-northeast-2.rds.amazonaws.com ./recover-missed.sh

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# 큰 파일은 이 크기씩 나눠 한 행에 넣는다. 3 의 배수라 base64 로 이어 붙여도 중간에 '=' 가 끼지 않는다
CHUNK_BYTES=6291456 # 6 MiB (RDS max_allowed_packet 기본 64MB 보다 충분히 작게)

need_cmd mysql mysqlbinlog base64 split
load_rds_admin
load_azure_repl

#
# 0. 장애 기록 읽기
#
log "0. 장애 기록 읽기 ($DR_SCHEMA.failover_record)"
(( $(failover_record_count) > 0 )) ||
  die "RDS 에 장애 기록이 없다. failover.sh 를 실행하지 않았거나 다른 RDS 다. 장애 기록 문서의 값으로 직접 넣고 다시 실행한다."

IFS=$'\t' read -r FAILOVER_ID FAILOVER_AT RECORDED_HOST BINLOG_FILE BINLOG_POS < <(
  rds_sql "SELECT id, failover_at, source_host, binlog_file, binlog_pos
           FROM \`$DR_SCHEMA\`.failover_record ORDER BY id DESC LIMIT 1")
[[ "$BINLOG_FILE" =~ ^[A-Za-z0-9._-]+$ ]] || die "기록의 binlog_file 이 이상하다: '$BINLOG_FILE'"
[[ "$BINLOG_POS" =~ ^[0-9]+$ ]] || die "기록의 binlog_pos 가 숫자가 아니다: '$BINLOG_POS'"
echo "  기록 #$FAILOVER_ID: $BINLOG_FILE / $BINLOG_POS (전환 시각 UTC $FAILOVER_AT)"
[[ "$RECORDED_HOST" == "$AZURE_HOST" ]] ||
  warn "기록의 원본($RECORDED_HOST)과 지금 접속하는 곳($AZURE_HOST)이 다르다. 같은 서버(IP · 이름 차이)인지 확인한다."

#
# 1. 그 binlog 가 Azure 에 아직 있는지 확인
#
log "1. Azure 에 binlog 가 남아 있는지 확인"
azure_sql "SHOW BINARY LOGS" | awk '{print $1}' | grep -qx "$BINLOG_FILE" ||
  die "Azure 에 $BINLOG_FILE 이 없다. 보관 기간이 지나 지워졌거나 다른 서버다 (Azure 를 새로 만들었으면 되찾을 수 없다)."
echo "  $BINLOG_FILE 있음"

#
# 2. 기록한 위치부터 끝까지 꺼내기
#
log "2. $BINLOG_FILE / $BINLOG_POS 이후 변경 꺼내기"
OUT_DIR="$WORK_DIR/missed" # 스크립트가 끝나면 지워진다. 보관은 RDS dr_ops 에서
mkdir -p "$OUT_DIR"

# --read-from-remote-server : 서버에 접속해서 binlog 를 읽는다 (복제 계정 권한이면 된다)
# --start-position          : 첫 파일에서 이 위치부터 (= RDS 가 적용을 마친 곳)
# --to-last-log             : 그 뒤 파일들도 끝까지
mysqlbinlog --defaults-extra-file="$WORK_DIR/azure_repl.cnf" --read-from-remote-server \
  --start-position="$BINLOG_POS" --to-last-log \
  --base64-output=DECODE-ROWS --verbose \
  "$BINLOG_FILE" >"$OUT_DIR/missed-readable.txt"

mysqlbinlog --defaults-extra-file="$WORK_DIR/azure_repl.cnf" --read-from-remote-server \
  --start-position="$BINLOG_POS" --to-last-log \
  "$BINLOG_FILE" >"$OUT_DIR/missed-raw.sql"

#
# 3. 요약 (로그에는 표 이름 · 개수만. 실제 데이터는 남기지 않는다)
#
log "3. 꺼낸 변경 요약 (앱 DB: $DB_NAME)"
summary="$(grep -oE '^### (INSERT INTO|UPDATE|DELETE FROM) `[^`]+`\.`[^`]+`' "$OUT_DIR/missed-readable.txt" |
  sed 's/^### //' | sort | uniq -c | sort -rn || true)"
if [[ -z "$summary" ]]; then
  echo "  놓친 변경이 없다. RDS 가 장애 전에 다 받았다."
else
  echo "$summary" | sed 's/^/  /'
  grep -q "\`$DB_NAME\`" <<<"$summary" || echo "  ($DB_NAME 변경은 없다. 위는 다른 DB · Azure 관리 테이블 변경)"
fi
echo "$summary" >"$OUT_DIR/summary.txt"

#
# 4. RDS dr_ops 에 넣기
#
log "4. 결과를 $DR_SCHEMA.missed_extract 에 넣기"
ensure_dr_schema
RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)"

# 파일 하나를 CHUNK_BYTES 씩 나눠 행으로 넣는다. 내용은 base64 로 보내 따옴표 · 특수문자 문제를 없앤다
# SQL 이 커서 명령줄(-e)이 아니라 표준 입력으로 보낸다
store_file() {
  local file="$1" name seq=0 part
  name="$(basename "$file")"
  rm -f "$WORK_DIR"/chunk-*
  if [[ -s "$file" ]]; then
    split -b "$CHUNK_BYTES" -d -a 4 "$file" "$WORK_DIR/chunk-"
  else
    : >"$WORK_DIR/chunk-0000" # 빈 파일도 한 행 남긴다 (없음 = 놓친 변경 없음)
  fi
  for part in "$WORK_DIR"/chunk-*; do
    {
      printf "INSERT INTO \`%s\`.missed_extract (run_id, failover_id, file_name, seq, content) VALUES ('%s', %s, '%s', %d, FROM_BASE64('" \
        "$DR_SCHEMA" "$RUN_ID" "$FAILOVER_ID" "$name" "$seq"
      base64 -w0 "$part"
      printf "'));\n"
    } | mysql --defaults-extra-file="$WORK_DIR/rds.cnf" || die "$name 을 RDS 에 넣지 못했다."
    rm -f "$part"
    seq=$((seq + 1))
  done
  echo "  $name: ${seq}행 ($(du -h "$file" | cut -f1))"
}

for f in summary.txt missed-readable.txt missed-raw.sql; do
  store_file "$OUT_DIR/$f"
done

cat <<EOF

결과: RDS $DR_SCHEMA.missed_extract (run_id = '$RUN_ID', 장애 기록 #$FAILOVER_ID)
  summary.txt          표별 변경 개수
  missed-readable.txt  사람이 읽는 용도 (고객 데이터 포함)
  missed-raw.sql       다시 실행할 수 있는 원본 (그대로 RDS 에 넣지 않는다)

꺼내 보기 (RDS 관리자 접속 정보로):
  mysql -N -B -e "SELECT REPLACE(TO_BASE64(content), '\\n', '') FROM $DR_SCHEMA.missed_extract
                  WHERE run_id = '$RUN_ID' AND file_name = 'missed-readable.txt' ORDER BY seq" | base64 -d > missed-readable.txt

다음 할 일:
  1. missed-readable.txt 에서 $DB_NAME 의 변경만 확인한다
  2. AWS 에서 이미 같은 데이터가 바뀌었는지 확인하고, 필요한 것만 골라 RDS 에 반영한다
  3. 반영이 끝나면 지운다: DELETE FROM $DR_SCHEMA.missed_extract WHERE run_id = '$RUN_ID';
     받은 파일도 지운다. 확인이 끝날 때까지 옛 Azure 서버는 지우지 않는다
EOF
