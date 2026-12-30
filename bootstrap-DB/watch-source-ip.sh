#!/usr/bin/env bash
#
# bootstrap-DB/watch-source-ip.sh — Azure MySQL 의 IP 가 바뀌어 복제가 끊겼으면 새 IP 로 다시 연결한다
#
# 왜: RDS 는 Azure MySQL 의 이름을 찾지 못해 원본을 IP 로 등록한다. 이 IP 는 고정이 아니다.
# 언제: CronJob(k8s/watch-source-ip-cronjob.yaml)이 5분마다 실행한다.
# 어디서: EKS 안의 Pod. RDS 와 인터넷(Azure API)에만 접속한다. EKS → Azure MySQL 길은 필요 없다.
#
# 새 IP 는 Azure 의 사설 DNS 레코드를 Azure API 로 직접 읽는다.
# (Route 53 의 레코드는 core/vpn 을 배포할 때만 바뀌는 복사본이라 옛 IP 일 수 있다)
#
# 하는 일:
#   복제 정상                        → 아무것도 안 함 (Azure 에 묻지도 않는다)
#   장애 전환 이후 · 첫 연결 전       → 아무것도 안 함
#   적용(SQL)이 멈춤                 → 아무것도 안 함. 사람이 멈췄거나 데이터 문제라 IP 와 관계없다
#   끊김 · IP 그대로                 → 재연결을 포기한 상태면 다시 시작만 한다 (밤새 꺼 둔 뒤 등)
#   끊김 · IP 바뀜                   → ★ 받은 위치를 저장하고, 새 IP 로 그 위치부터 다시 연결
#
# 받은 위치는 등록을 지우면 같이 사라진다. 그래서 지우기 전에 RDS 의 dr_ops.source_change 에 먼저 적는다.
# 지운 직후 Pod 가 죽어도 다음 실행이 그 기록으로 이어서 연결한다.

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

AZURE_TOKEN_FILE="${AZURE_TOKEN_FILE:-/var/run/secrets/azure/token}"
AZURE_LOGIN_URL="${AZURE_LOGIN_URL:-https://login.microsoftonline.com}"
AZURE_API_URL="${AZURE_API_URL:-https://management.azure.com}"

done_nothing() {
  log "끝: $*"
  exit 0
}

# Azure 사설 DNS 에서 MySQL 의 현재 IP 를 읽는다
azure_current_ip() {
  local body token ips
  need_env AZURE_CLIENT_ID AZURE_TENANT_ID AZURE_DNS_RECORD_ID AZURE_MYSQL_PREFIX
  [[ "$AZURE_CLIENT_ID" != "CHANGE_ME" ]] ||
    die "AZURE_CLIENT_ID 가 아직 없다. core/vpn 배포 출력의 client_id 를 k8s/config.env 에 적는다."
  [[ -s "$AZURE_TOKEN_FILE" ]] || die "파드 토큰이 없다: $AZURE_TOKEN_FILE"

  # EKS 가 준 파드 토큰을 Azure 토큰으로 바꾼다. 토큰은 명령줄(ps 에 보임)에 쓰지 않고 파일로만 넘긴다
  body="$(curl -sS --max-time 30 --retry 2 "$AZURE_LOGIN_URL/$AZURE_TENANT_ID/oauth2/v2.0/token" \
    -d grant_type=client_credentials -d "client_id=$AZURE_CLIENT_ID" \
    --data-urlencode "scope=https://management.azure.com/.default" \
    -d client_assertion_type=urn:ietf:params:oauth:client-assertion-type:jwt-bearer \
    --data-urlencode "client_assertion@$AZURE_TOKEN_FILE")" || die "Azure 로그인 주소에 접속하지 못했다."
  token="$(sed -nE 's/.*"access_token" *: *"([^"]+)".*/\1/p' <<<"$body")"
  [[ -n "$token" ]] ||
    die "Azure 로그인에 실패했다: $(sed -nE 's/.*"error_description" *: *"([^"]{1,200}).*/\1/p' <<<"$body")"

  (umask 077; printf 'Authorization: Bearer %s\n' "$token" >"$WORK_DIR/azure.hdr")
  body="$(curl -sS --max-time 30 --retry 2 -H "@$WORK_DIR/azure.hdr" \
    "$AZURE_API_URL$AZURE_DNS_RECORD_ID?api-version=2020-06-01")" || die "Azure API 에 접속하지 못했다."

  # 레코드의 IP 가 정확히 1개이고 MySQL 서브넷 안일 때만 믿는다
  ips="$(grep -oE '"ipv4Address" *: *"[0-9.]+"' <<<"$body" | grep -oE '[0-9]+(\.[0-9]+){3}' || true)"
  [[ -n "$ips" ]] || die "Azure DNS 레코드에서 IP 를 읽지 못했다: ${body:0:200}"
  [[ "$(wc -l <<<"$ips")" == "1" ]] || die "Azure DNS 레코드의 IP 가 1개가 아니다: $(tr '\n' ' ' <<<"$ips")"
  [[ "$ips" == "$AZURE_MYSQL_PREFIX"* ]] || die "Azure 가 알려 준 IP($ips)가 MySQL 서브넷($AZURE_MYSQL_PREFIX*)이 아니다."
  echo "$ips"
}

need_cmd mysql curl
load_rds_admin

#
# 1. 할 일이 있는지 확인
#
records="$(failover_record_count)"
[[ "$records" == "0" ]] || done_nothing "장애 전환 이후다. 다시 연결하지 않는다."

source_host="$(replica_field Source_Host)"
pending="$(pending_source_change)" # "id 파일 위치". 다시 연결하다가 중단됐을 때만 있다

if [[ -z "$source_host" ]]; then
  [[ -n "$pending" ]] || done_nothing "등록된 복제 원본이 없다 (첫 연결 전이거나 사람이 지웠다)."
  read -r change_id file pos <<<"$pending"
  warn "지난번에 다시 연결하다가 중단됐다. 저장해 둔 위치 $file / $pos 부터 잇는다."
  new_ip="$(azure_current_ip)"
else
  # 등록이 있으면 위치는 MySQL 이 갖고 있다. 남은 기록은 닫는다
  [[ -z "$pending" ]] || close_source_change

  io="$(replica_field Replica_IO_Running)"
  sql="$(replica_field Replica_SQL_Running)"
  [[ "$io" != "Yes" || "$sql" != "Yes" ]] || done_nothing "복제 정상 (원본 $source_host)"
  if [[ "$sql" != "Yes" ]]; then
    warn "적용(SQL)이 멈춰 있다: $(replica_field Last_SQL_Error)"
    done_nothing "사람이 멈췄거나 데이터 문제라 IP 와 관계없다. 건드리지 않는다."
  fi

  warn "Azure 와 연결이 끊겨 있다 (원본 $source_host · IO $io): $(replica_field Last_IO_Error)"
  [[ "$(replica_field Last_IO_Errno)" != "13114" && "$(replica_field Last_IO_Errno)" != "1236" ]] ||
    die "이어받을 binlog 가 Azure 에 없다. IP 문제가 아니다. rebuild-replication 으로 다시 만든다."
  new_ip="$(azure_current_ip)"

  #
  # 2-1. IP 그대로: 다시 시작만
  #
  if [[ "$new_ip" == "$source_host" ]]; then
    [[ "$io" == "No" ]] || done_nothing "IP 는 그대로다. RDS 가 재연결을 시도하는 중이다."
    log "IP 는 그대로인데 RDS 가 재연결을 멈췄다. 다시 시작한다"
    rds_sql "CALL mysql.rds_start_replication;" || warn "시작 명령이 오류를 냈다."
    wait_replication
    done_nothing "복제를 다시 시작했다"
  fi

  #
  # 2-2. IP 바뀜: 위치 저장 → 옛 등록 지우기
  #
  log "Azure MySQL 의 IP 가 바뀌었다: $source_host → $new_ip"
  ensure_dr_schema

  # 확인하는 사이에 사람이 장애 전환을 시작했으면 물러난다 (failover.sh 는 복제를 먼저 멈춘다)
  [[ "$(failover_record_count)" == "0" && "$(replica_field Replica_SQL_Running)" == "Yes" &&
    "$(replica_field Source_Host)" == "$source_host" ]] ||
    done_nothing "확인하는 사이에 상태가 바뀌었다. 건드리지 않는다."

  rds_sql "CALL mysql.rds_stop_replication;"
  # 멈춘 뒤에 읽어야 위치가 더 움직이지 않는다. "받은" 위치가 아니라 "적용을 마친" 위치다
  file="$(replica_field Relay_Source_Log_File)"
  pos="$(replica_field Exec_Source_Log_Pos)"
  undo="등록은 그대로다. 되돌리려면 CALL mysql.rds_start_replication;"
  [[ "$file" =~ ^[A-Za-z0-9._-]+$ && "$pos" =~ ^[0-9]+$ ]] || die "적용을 마친 위치를 읽지 못했다: '$file' / '$pos'. $undo"

  rds_sql "INSERT INTO \`$DR_SCHEMA\`.source_change (changed_at, old_host, new_host, binlog_file, binlog_pos)
           VALUES (UTC_TIMESTAMP(), '$source_host', '$new_ip', '$file', $pos);" || die "위치를 저장하지 못했다. $undo"
  pending="$(pending_source_change)"
  [[ "$pending" == *" $file $pos" ]] || die "저장한 위치가 확인되지 않는다: '$pending'. $undo"
  read -r change_id _ <<<"$pending"
  echo "  받은 위치 저장: $file / $pos"

  rds_sql "CALL mysql.rds_reset_external_source;"
fi

#
# 3. 새 IP 로 등록 · 저장한 위치부터 시작
#
log "새 IP($new_ip)로 다시 연결"
ask_secret REPL_PASSWORD "복제 계정($REPL_USER) 비밀번호"
export AZURE_HOST="$new_ip"
start_replication "$file" "$pos"
close_source_change
log "완료 (기록 $change_id): $new_ip 에서 $file / $pos 부터 이어받는다. k8s/config.env 의 AZURE_HOST 도 새 IP 로 고친다"
