#!/usr/bin/env bash
#
# bootstrap-DB/lib.sh — bootstrap-DB 의 스크립트들이 같이 쓰는 함수 (직접 실행하지 않는다)
#
# 접속 정보는 환경변수로 받는다. 비밀번호가 없으면 물어본다.
#
#   AZURE_HOST            Azure MySQL 주소 (VPN 너머 사설 IP 또는 이름)        필수
#   RDS_HOST              RDS 주소 (terraform output 의 mysql.fqdn)            필수
#   RDS_ADMIN_USER        RDS 관리자 계정                                     기본 dbadmin
#   RDS_ADMIN_PASSWORD    RDS 관리자 비밀번호                                  없으면 Secrets Manager 에서 꺼냄
#   RDS_SECRET_ID         RDS 관리자 비밀번호 secret 이름                      기본 mysql-main-admin-password
#   AWS_REGION            AWS 리전                                            기본 ap-northeast-2
#   REPL_USER             복제 전용 계정                                      기본 repl_user
#   REPL_PASSWORD         복제 전용 계정 비밀번호 (32자 이하)                    없으면 물어봄
#   APP_USER              RDS 에 만들 앱(was) 계정                            기본 petclinic
#   APP_PASSWORD          앱 계정 비밀번호 (Azure 와 다른 값)                   없으면 물어봄 (복제 연결 때만 씀)
#   START_BINLOG_FILE     복제를 시작할 Azure binlog 파일                     connect-replication.sh 에서만 필수
#   START_BINLOG_POS      그 파일 안의 위치                                   connect-replication.sh 에서만 필수
#   DB_NAME               복제할 앱 DB                                        기본 schedule
#   DR_SCHEMA             RDS 안의 DR 관리용 스키마 (장애 기록 · 놓친 데이터)   기본 dr_ops
#
# 장애 기록과 놓친 데이터는 RDS 의 DR_SCHEMA 에 남긴다 (Pod 는 끝나면 사라지므로 파일로 두지 않는다).
#   failover_record : failover.sh 가 쓰고, connect-replication.sh 는 이게 있으면 자동 연결을 하지 않는다
#   missed_extract  : recover-missed.sh 가 꺼낸 변경 (실제 고객 데이터. 확인 후 지운다)
#   source_change   : watch-source-ip.sh 가 원본 IP 를 바꾸기 전에 저장한 위치
# 앱 DB 와 다른 스키마이고 Azure 에는 없다. failback 때 RDS → Azure 로 복제하면 이 스키마는 제외한다.
#
# Job(Kubernetes) 에서는 입력할 사람이 없으므로 비밀번호를 모두 환경변수(Secret)로 넣는다.
# 비밀번호는 명령줄(ps 에 보임)이 아니라 권한 600 임시 파일로만 mysql 에 넘긴다.

set -euo pipefail

RDS_ADMIN_USER="${RDS_ADMIN_USER:-dbadmin}"
RDS_SECRET_ID="${RDS_SECRET_ID:-mysql-main-admin-password}"
AWS_REGION="${AWS_REGION:-ap-northeast-2}"
REPL_USER="${REPL_USER:-repl_user}"
APP_USER="${APP_USER:-petclinic}"
DB_NAME="${DB_NAME:-schedule}"

DR_SCHEMA="${DR_SCHEMA:-dr_ops}"

WORK_DIR="$(mktemp -d)"
chmod 700 "$WORK_DIR"
trap 'rm -rf "$WORK_DIR"' EXIT # 끝나면 비밀번호 파일 · 덤프를 지운다


# 덤프를 복제본에 보내야하는데 주의 중단 점까지 같이 반영되면 테이블이 망가져서 분리
log()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m[주의] %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31m[중단] %s\033[0m\n' "$*" >&2; exit 1; }

# 명령이 있는지 확인하고 없으면 중단
need_cmd() {
  for c in "$@"; do command -v "$c" >/dev/null || die "$c 명령이 없다. 설치 후 다시 실행한다."; done
}

# 환경변수가 있는지 확인하고 없으면 중단
# ${!v} 는 v 변수 이름을 가진 환경변수 값. ${!v:-} 는 없으면 빈 문자열
# -n 은 값이 비어 있지 않은지 확인. -z 은 비어 있는지 확인
need_env() {
  for v in "$@"; do [[ -n "${!v:-}" ]] || die "환경변수 $v 가 필요하다."; done
}

# 비밀번호 환경변수가 비어 있으면 화면에 안 보이게 입력받는다
ask_secret() {
  local var="$1" prompt="$2"
  if [[ -z "${!var:-}" ]]; then
    # -t 0: 키보드(터미널)에서 입력받을 수 있는지. Job 처럼 사람이 없으면 물어보지 않고 멈춘다
    [[ -t 0 ]] || die "환경변수 $var 가 필요하다. (Job 에서는 Secret 으로 넣는다)"
    read -r -s -p "$prompt: " "${var?}"
    echo
  fi
  [[ -n "${!var}" ]] || die "$var 가 비어 있다."
  # SQL 문자열과 옵션 파일에 그대로 넣으므로 따옴표 · 역슬래시는 쓰지 않는다
  [[ "${!var}" != *[\'\"\\]* ]] || die "$var 에 따옴표나 역슬래시를 쓸 수 없다."
}

# 사람이 정확히 입력해야 다음으로 넘어간다 (실수로 실행하는 것 방지)
confirm() {
  local word="$1" msg="$2" answer
  echo
  echo "$msg"
  read -r -p "계속하려면 '$word' 를 입력한다: " answer
  [[ "$answer" == "$word" ]] || die "취소했다."
}

# mysql 옵션 파일 만들기: write_cnf 이름 호스트 계정 비밀번호
write_cnf() {
  local name="$1" host="$2" user="$3" pass="$4"
  umask 077
  cat >"$WORK_DIR/$name.cnf" <<EOF
[client]
host="$host"
port=3306
user="$user"
password="$pass"
ssl-mode=REQUIRED
EOF
}

load_azure_repl() {
  need_env AZURE_HOST
  ask_secret REPL_PASSWORD "복제 계정($REPL_USER) 비밀번호"
  # 복제 계정은 k8s 저장소의 Azure 계정 등록 Job(addon/db-account/azure)이 만든다. AWS 쪽에는 Azure 관리자 비밀번호를 두지 않는다
  write_cnf azure_repl "$AZURE_HOST" "$REPL_USER" "$REPL_PASSWORD"
  check_conn azure_repl "Azure($AZURE_HOST) 복제 계정($REPL_USER, Azure 계정 등록 Job 이 먼저 만들어야 한다)"
}

load_rds_admin() {
  need_env RDS_HOST
  if [[ -z "${RDS_ADMIN_PASSWORD:-}" ]]; then
    need_cmd aws
    RDS_ADMIN_PASSWORD="$(aws secretsmanager get-secret-value --region "$AWS_REGION" \
      --secret-id "$RDS_SECRET_ID" --query SecretString --output text)" ||
      die "Secrets Manager($RDS_SECRET_ID)에서 RDS 비밀번호를 읽지 못했다."
  fi
  ask_secret RDS_ADMIN_PASSWORD "RDS 관리자($RDS_ADMIN_USER) 비밀번호"
  write_cnf rds "$RDS_HOST" "$RDS_ADMIN_USER" "$RDS_ADMIN_PASSWORD"
  check_conn rds "RDS($RDS_HOST) 관리자"
}

# 처음에 접속을 확인한다. 접속이 안 되는데 계속 가면 검사 결과가 빈 값이 되어
# "복제 설정 없음 · 장애 기록 없음" 으로 잘못 읽힐 수 있다
check_conn() {
  mysql --defaults-extra-file="$WORK_DIR/$1.cnf" -N -B -e "SELECT 1" >/dev/null ||
    die "$2 로 접속하지 못했다. 주소 · 비밀번호 · 네트워크(VPN · 보안 그룹)를 확인한다."
}

# SQL 실행 (Azure 는 복제 계정, RDS 는 관리자): azure_sql "SQL" / rds_sql "SQL"   (-N 머리글 없음, -B 탭 구분)
azure_sql() { mysql --defaults-extra-file="$WORK_DIR/azure_repl.cnf" -N -B -e "$1"; }
rds_sql()   { mysql --defaults-extra-file="$WORK_DIR/rds.cnf" -N -B -e "$1"; }

# SHOW REPLICA STATUS 에서 항목 하나 꺼내기: replica_field Exec_Source_Log_Pos
replica_field() {
  mysql --defaults-extra-file="$WORK_DIR/rds.cnf" -e "SHOW REPLICA STATUS\G" |
    awk -v k="$1" '{
      line = $0
      sub(/^ +/, "", line)                          # 앞쪽 공백 제거
      if (match(line, /^[A-Za-z_]+:/) && substr(line, 1, RLENGTH - 1) == k) {
        val = substr(line, RLENGTH + 1)
        sub(/^ /, "", val)                          # "항목: 값" 에서 값만
        print val
        exit
      }
    }'
}

# RDS 에 DR 관리용 스키마 · 테이블 만들기 (이미 있으면 그대로)
ensure_dr_schema() {
  rds_sql "CREATE DATABASE IF NOT EXISTS \`$DR_SCHEMA\`;
    CREATE TABLE IF NOT EXISTS \`$DR_SCHEMA\`.failover_record (
      id          INT AUTO_INCREMENT PRIMARY KEY,
      failover_at DATETIME     NOT NULL,          -- UTC
      source_host VARCHAR(255) NOT NULL,          -- 복제받던 Azure 주소
      binlog_file VARCHAR(255) NOT NULL,          -- RDS 가 적용을 마친 Azure binlog 파일
      binlog_pos  BIGINT       NOT NULL           -- 그 파일 안의 위치
    );
    CREATE TABLE IF NOT EXISTS \`$DR_SCHEMA\`.missed_extract (
      run_id      VARCHAR(32)  NOT NULL,          -- recover-missed.sh 를 실행한 시각 (UTC)
      failover_id INT          NOT NULL,          -- 어느 장애 기록 기준인지
      file_name   VARCHAR(64)  NOT NULL,
      seq         INT          NOT NULL,          -- 큰 파일은 여러 행으로 나눠 넣는다
      content     LONGBLOB     NOT NULL,
      created_at  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (run_id, file_name, seq)
    );
    CREATE TABLE IF NOT EXISTS \`$DR_SCHEMA\`.source_change (
      id          INT AUTO_INCREMENT PRIMARY KEY,
      changed_at  DATETIME     NOT NULL,          -- UTC
      old_host    VARCHAR(255) NOT NULL,
      new_host    VARCHAR(255) NOT NULL,
      binlog_file VARCHAR(255) NOT NULL,          -- RDS 가 적용을 마친 Azure binlog 파일
      binlog_pos  BIGINT       NOT NULL,          -- 그 파일 안의 위치
      closed_at   DATETIME     NULL               -- 다시 연결이 끝난 시각. NULL 이면 중간에 멈춘 것
    );"
}

# 장애 기록 개수. 스키마 · 테이블이 아직 없으면 0
failover_record_count() {
  local exists
  exists="$(rds_sql "SELECT COUNT(*) FROM information_schema.tables
                     WHERE table_schema = '$DR_SCHEMA' AND table_name = 'failover_record'")" ||
    die "RDS 에서 장애 기록 여부를 읽지 못했다."
  [[ "$exists" =~ ^[0-9]+$ ]] || die "장애 기록 여부를 읽지 못했다: '$exists'"
  if (( exists == 0 )); then
    echo 0
  else
    rds_sql "SELECT COUNT(*) FROM \`$DR_SCHEMA\`.failover_record"
  fi
}

source_change_exists() {
  local n
  n="$(rds_sql "SELECT COUNT(*) FROM information_schema.tables
                WHERE table_schema = '$DR_SCHEMA' AND table_name = 'source_change'")" ||
    die "RDS 에서 원본 변경 기록을 읽지 못했다."
  [[ "$n" == "1" ]]
}

# 끝나지 않은 원본 변경 기록: "id 파일 위치". 없으면 빈 값
pending_source_change() {
  source_change_exists || return 0
  rds_sql "SELECT CONCAT_WS(' ', id, binlog_file, binlog_pos) FROM \`$DR_SCHEMA\`.source_change
           WHERE closed_at IS NULL ORDER BY id DESC LIMIT 1"
}

close_source_change() {
  source_change_exists || return 0
  rds_sql "UPDATE \`$DR_SCHEMA\`.source_change SET closed_at = UTC_TIMESTAMP() WHERE closed_at IS NULL;"
}

show_replica_summary() {
  local f
  for f in Replica_IO_Running Replica_SQL_Running Seconds_Behind_Source \
    Source_Log_File Read_Source_Log_Pos Relay_Source_Log_File Exec_Source_Log_Pos \
    Replicate_Wild_Do_Table Last_IO_Error Last_SQL_Error; do
    printf '  %-28s %s\n' "$f" "$(replica_field "$f")"
  done
}

#
# 복제 연결: connect-replication.sh(첫 배포) · rebuild-replication.sh(재구축)가 같이 쓴다
#

BINLOG_RETENTION_HOURS=72 # Azure 와 같은 3일
WAIT_START="${WAIT_START:-60}" # 복제가 정상으로 뜰 때까지 기다리는 시간 (초)

# RDS 에 앱 계정을 만들고 비밀번호를 맞춘다
setup_app_account() {
  # Azure 의 계정은 복제 필터(schedule.% 만 받음) 때문에 넘어오지 않는다 → RDS 에는 다른 비밀번호로 따로 만든다
  # 여러 번 실행해도 결과가 같다. 앱 DB 권한만 준다 (dr_ops 는 볼 수 없다)
  rds_sql "CREATE USER IF NOT EXISTS '$APP_USER'@'%' IDENTIFIED BY '$APP_PASSWORD' REQUIRE SSL;
           ALTER USER '$APP_USER'@'%' IDENTIFIED BY '$APP_PASSWORD' REQUIRE SSL;
           GRANT ALL PRIVILEGES ON \`$DB_NAME\`.* TO '$APP_USER'@'%';"
  echo "  계정 준비 완료: $APP_USER ($DB_NAME)"
}

# RDS 설정이 복제를 받을 수 있는 상태인지 확인한다. 다르면 중단
check_rds_settings() {
  # Azure 와 같아야 하는 값
  [[ "$(rds_sql "SELECT @@lower_case_table_names")" == "1" ]] ||
    die "RDS 의 lower_case_table_names 가 1 이 아니다. Azure 와 달라서 테이블 이름의 대소문자가 어긋난다."
  [[ "$(rds_sql "SELECT @@gtid_mode")" == "ON" ]] || die "RDS 의 gtid_mode 가 ON 이 아니다. Azure(ON)의 변경을 받을 수 없다."
  echo "  lower_case_table_names 1 · gtid_mode ON"
}

# 원본을 등록하고 복제를 시작한 뒤 상태를 확인한다: start_replication 파일 위치
start_replication() {
  local file="$1" pos="$2" filter
  (( ${#REPL_PASSWORD} <= 32 )) || die "복제 계정 비밀번호는 32자 이하여야 한다 (RDS 제한)."

  # Failback 때 RDS 가 원본이 되므로 binlog 를 Azure 와 같은 3일 동안 보관한다
  rds_sql "CALL mysql.rds_set_configuration('binlog retention hours', $BINLOG_RETENTION_HOURS);"

  # GTID 자동 위치(rds_set_external_source_with_auto_position)는 쓰지 않는다.
  # 이미 지워진 옛 binlog 까지 달라고 해서 오류 1236 으로 멈춘다 (로컬 확인). GTID 자체는 양쪽 다 켜져 있다
  # 마지막 인자 1 = TLS 로 접속 (Azure 복제 계정이 REQUIRE SSL)
  rds_sql "CALL mysql.rds_set_external_source('$AZURE_HOST', 3306, '$REPL_USER', '$REPL_PASSWORD', '$file', $pos, 1);"

  # 복제 필터: 운영 DB 만 받아야 한다. 없으면 Azure 관리 테이블 · dev DB 의 변경에서 복제가 멈춘다
  # 원본을 등록한 뒤에만 SHOW REPLICA STATUS 에 보이므로 복제를 시작하기 직전에 확인한다
  # (performance_schema 의 필터 테이블은 RDS 에서 performance_schema 가 꺼져 있으면 항상 비어 있어 쓰지 않는다)
  filter="$(replica_field Replicate_Wild_Do_Table)"
  if [[ "$filter" != "$DB_NAME.%" ]]; then
    rds_sql "CALL mysql.rds_reset_external_source;" # 등록을 지워야 고친 뒤 다시 실행할 수 있다
    die "RDS 의 복제 필터가 $DB_NAME.% 가 아니다: '$filter'. 복제를 시작하지 않았다. 파라미터 그룹(replicate-wild-do-table)을 확인한다."
  fi
  echo "  복제 필터 $filter"

  # 바로 연결되지 않으면 이 명령이 오류를 낸다. 여기서 끝내지 않고 아래에서 진짜 이유(Last_IO_Error)를 보여 준다
  rds_sql "CALL mysql.rds_start_replication;" || warn "복제 시작 명령이 오류를 냈다. 상태를 확인한다."

  wait_replication
}

# 복제가 정상으로 뜰 때까지 기다리고 상태를 보여 준다. 정상이 아니면 중단
wait_replication() {
  local start=$SECONDS
  until [[ "$(replica_field Replica_IO_Running)" == "Yes" && "$(replica_field Replica_SQL_Running)" == "Yes" ]]; do
    (( SECONDS - start < WAIT_START )) || break
    sleep 5
  done
  sleep 5 # 연결된 뒤 첫 변경을 적용하다가 멈추는지까지 본다
  show_replica_summary
  [[ "$(replica_field Replica_IO_Running)" == "Yes" && "$(replica_field Replica_SQL_Running)" == "Yes" ]] ||
    die "복제가 정상이 아니다. 위 Last_IO_Error(접속 문제) · Last_SQL_Error(적용 문제)를 확인한다. 원인을 고친 뒤 CALL mysql.rds_start_replication; 으로 다시 시작한다. ⚠ 등록을 지우면(rds_reset_external_source) 어디까지 받았는지도 사라진다."
}
