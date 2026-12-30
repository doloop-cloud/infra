#!/usr/bin/env bash
# AWS DR 대기 자원을 작업 시간에만 켜 두기 위한 스크립트. infra.aws-power.yml 이 실행한다
# 구조는 azure-power.sh 와 같다 (AKS → EKS, Azure MySQL → RDS)
#
#   aws-power.sh status | diagnose | stop | start
#
# EKS 클러스터 · NAT · VPN 은 중지 기능이 없어 건드리지 않는다
# 파드를 0 개로 줄이면 빈 노드를 EKS Auto Mode 가 자동으로 지운다 (burstable 풀 consolidateAfter 5m)
# 원래 파드 수는 각 워크로드의 annotation 에 적어 두고, start 때 그 숫자로 되돌린다
# 중간에 실패해도 같은 명령을 다시 실행하면 이어서 진행한다
#
# 순서: 끌 때는 Azure(azure-power stop) 를 먼저, 켤 때는 Azure(azure-power start) 를 먼저 실행한다
# - Azure MySQL 은 binlog 를 3일만 보관한다 (core/azure/modules/mysql). AWS 를 먼저 끄고
#   Azure 에 계속 쓰면, 3일 안에 다시 켜지 않을 때 복제가 끊긴다
# - RDS 는 중지한 지 7일이 지나면 AWS 가 자동으로 다시 켠다
#
# 꺼져 있는 동안에는 core/aws · bootstrap-argocd/aws 를 배포하지 않는다. 먼저 start 한다
# - 멈춘 RDS 는 설정을 바꿀 수 없어 apply 가 실패한다
# - bootstrap-argocd/aws 를 apply 하면 Argo CD 가 다시 켜지고, Argo CD 가 꺼 둔 앱을 되살린다
set -euo pipefail

: "${EKS_CLUSTER:?}" "${RDS_INSTANCE:?}"

ARGOCD_NS=argocd
ANNOTATION=doloop.io/replicas-before-stop
SUSPEND_ANNOTATION=doloop.io/suspended-by-stop
POLL_SECONDS="${POLL_SECONDS:-15}"
# 끄고 켤 워크로드 종류 (EKS 에는 Argo Rollouts 가 없다)
KINDS=deployments.apps,statefulsets.apps

rds_state() {
  aws rds describe-db-instances --db-instance-identifier "$RDS_INSTANCE" \
    --query 'DBInstances[0].DBInstanceStatus' --output text
}

# 상태가 바뀌는 중(starting · stopping · modifying 등)이면 끝날 때까지 기다린다. 최대 POLL_SECONDS x 80 (20분)
# RDS 시작은 Azure MySQL 보다 오래 걸릴 수 있어 azure-power(15분)보다 길게 기다린다
rds_settled_state() {
  local state
  for _ in $(seq 80); do
    state=$(rds_state)
    case "$state" in
      available | stopped) echo "$state"; return ;;
    esac
    echo "RDS 상태가 $state 라 기다립니다" >&2
    sleep "$POLL_SECONDS"
  done
  echo "::error::RDS 가 $state 상태에서 멈춰 있습니다" >&2
  return 1
}

# 요청만 보내고 기다리지 않는다. $1 = 원하는 상태(available | stopped), $2 = aws rds 명령(start-db-instance | stop-db-instance)
# 바뀌는 중이면 먼저 끝나길 기다린다 (stopping 중에는 start 를 보낼 수 없다)
rds_request() {
  local state
  state=$(rds_settled_state)
  if [ "$state" = "$1" ]; then
    echo "RDS 는 이미 $1 상태입니다"
    return
  fi
  echo "RDS $2"
  aws rds "$2" --db-instance-identifier "$RDS_INSTANCE" --output text --query 'DBInstance.DBInstanceStatus'
}

# 원하는 상태($1)가 될 때까지 기다린다. 최대 POLL_SECONDS x 80 (20분)
# aws rds start/stop 은 요청만 받고 바로 끝나서, 직후에는 아직 이전 상태(available · stopped)로 보일 수 있다
# 그래서 rds_settled_state 처럼 "바뀌는 중이 아니면 끝" 으로 보지 않고, 원하는 상태가 될 때까지 기다린다
rds_wait() {
  local state
  for _ in $(seq 80); do
    state=$(rds_state)
    if [ "$state" = "$1" ]; then
      echo "RDS 는 $1 상태입니다"
      return
    fi
    echo "RDS 가 $1 이 되기를 기다립니다 (지금 $state)" >&2
    sleep "$POLL_SECONDS"
  done
  echo "::error::RDS 가 $1 이 아니라 $state 상태입니다"
  return 1
}

# 요청을 보내고 기다린다. 인자는 rds_request 와 같다
rds_to() {
  rds_request "$1" "$2"
  rds_wait "$1"
}

# Argo CD Application 이 배포하는 네임스페이스. 앱이 늘어도 이 스크립트를 고치지 않아도 된다
# kube-* 는 건드리지 않는다 (nodepool Application 은 kube-system 이라 빠진다)
app_namespaces() {
  local apps
  apps=$(kubectl get applications.argoproj.io -n "$ARGOCD_NS" -o json)
  jq -r --arg argocd "$ARGOCD_NS" \
    '[.items[].spec.destination.namespace // empty]
     | unique[] | select(. != $argocd and (startswith("kube-") | not))' <<< "$apps"
}

# 네임스페이스($1)의 워크로드를 0 개로 줄인다
# - operator 가 만드는 워크로드(Prometheus · Alertmanager)는 operator 가 사라진 뒤에 줄인다. 먼저 줄이면 되살린다
scale_down() {
  local list
  list=$(kubectl get "$KINDS" -n "$1" -o json |
    jq -r '.items[] | select(.spec.replicas > 0)
      | [.metadata.ownerReferences[]?.kind] as $owners
      | (if $owners != [] then "owned" else "own" end) as $group
      | [$group, .kind, .metadata.name, .spec.replicas] | @tsv')
  scale_to_zero "$1" own "$list"
  if grep -q '^owned' <<< "$list"; then
    wait_no_deployment_pods "$1"
    scale_to_zero "$1" owned "$list"
  fi
}

# 목록($3)에서 $2 묶음만 줄인다. 숫자 기록과 축소를 patch 한 번으로 해서 기록이 빠지지 않는다
scale_to_zero() {
  local group kind name replicas
  while IFS=$'\t' read -r group kind name replicas; do
    [ "$group" = "$2" ] || continue
    echo "$1 $kind/$name: $replicas -> 0"
    kubectl patch "$kind" "$name" -n "$1" --type merge -p \
      "{\"metadata\":{\"annotations\":{\"$ANNOTATION\":\"$replicas\"}},\"spec\":{\"replicas\":0}}" > /dev/null
  done <<< "$3"
}

# 네임스페이스($1)의 CronJob 을 멈추거나($2=true) 다시 켠다($2=false)
# 멈추지 않으면 꺼져 있는 동안에도 정해진 시각마다 파드가 생겨 Auto Mode 가 노드를 다시 띄운다
# 원래 멈춰 있던 것은 표시가 없어서 start 때 켜지지 않는다
set_cronjobs_suspended() {
  local names name mark
  if [ "$2" = true ]; then
    names=$(kubectl get cronjobs.batch -n "$1" -o json |
      jq -r '.items[] | select(.spec.suspend != true) | .metadata.name')
    mark='"true"'
  else
    names=$(kubectl get cronjobs.batch -n "$1" -o json |
      jq -r --arg a "$SUSPEND_ANNOTATION" '.items[] | select(.metadata.annotations[$a] != null) | .metadata.name')
    mark=null
  fi
  while read -r name; do
    [ -n "$name" ] || continue
    echo "$1 CronJob/$name: suspend=$2"
    kubectl patch cronjobs.batch "$name" -n "$1" --type merge -p \
      "{\"metadata\":{\"annotations\":{\"$SUSPEND_ANNOTATION\":$mark}},\"spec\":{\"suspend\":$2}}" > /dev/null
  done <<< "$names"
}

# operator 는 Deployment 로 뜨므로, 네임스페이스($1)의 Deployment 파드가 모두 사라질 때까지 기다린다
wait_no_deployment_pods() {
  local left
  for _ in $(seq 20); do
    left=$(kubectl get pods -n "$1" -o json |
      jq -r '.items[] | select(any(.metadata.ownerReferences[]?; .kind == "ReplicaSet"))
        | select(.status.phase != "Succeeded" and .status.phase != "Failed") | .metadata.name')
    [ -n "$left" ] || return 0
    sleep "$POLL_SECONDS"
  done
  echo "::error::$1 의 파드가 아직 남아 있습니다: $(tr '\n' ' ' <<< "$left")"
  return 1
}

# 기록해 둔 숫자로 되돌리고 기록을 지운다. 기록이 없는 워크로드(원래 0 개, 예: was)는 건드리지 않는다
scale_up() {
  local list kind name replicas
  list=$(kubectl get "$KINDS" -n "$1" -o json |
    jq -r --arg a "$ANNOTATION" '.items[] | select(.metadata.annotations[$a] != null)
      | [.kind, .metadata.name, (if .spec.replicas > 0 then .spec.replicas else .metadata.annotations[$a] end)] | @tsv')
  while IFS=$'\t' read -r kind name replicas; do
    [ -n "$kind" ] || continue
    echo "$1 $kind/$name: -> $replicas"
    kubectl patch "$kind" "$name" -n "$1" --type merge -p \
      "{\"metadata\":{\"annotations\":{\"$ANNOTATION\":null}},\"spec\":{\"replicas\":$replicas}}" > /dev/null
  done <<< "$list"
}

# 네임스페이스($1)의 파드가 모두 사라질 때까지 기다린다 (끝난 Job 의 파드는 노드를 잡지 않아 뺀다)
wait_no_pods() {
  local left
  for _ in $(seq 20); do
    left=$(kubectl get pods -n "$1" --field-selector=status.phase!=Succeeded,status.phase!=Failed -o name)
    [ -n "$left" ] || return 0
    sleep "$POLL_SECONDS"
  done
  echo "::error::$1 의 파드가 아직 남아 있습니다: $(tr '\n' ' ' <<< "$left")"
  return 1
}

wait_ready() {
  local list kind name replicas
  list=$(kubectl get "$KINDS" -n "$1" -o json |
    jq -r '.items[] | select(.spec.replicas > 0) | [.kind, .metadata.name, .spec.replicas] | @tsv')
  while IFS=$'\t' read -r kind name replicas; do
    [ -n "$kind" ] || continue
    # 앱 하나가 고장 나 있어도 나머지는 켠다
    kubectl rollout status "$kind/$name" -n "$1" --timeout=10m ||
      echo "::warning::$1 $kind/$name 이 아직 준비되지 않았습니다"
  done <<< "$list"
}

status() {
  echo "== RDS"
  rds_state
  echo "== 노드"
  kubectl get nodes -L karpenter.sh/nodepool,node.kubernetes.io/instance-type,topology.kubernetes.io/zone
  echo "== 워크로드"
  kubectl get "$KINDS" -A
  echo "== 노드에 떠 있는 파드"
  kubectl get pods -A -o wide --field-selector=status.phase=Running
}

# 노드가 왜 줄지 않는지 본다. 조회만 하고 아무것도 바꾸지 않는다
# 한 항목이 실패해도 나머지는 보여 준다
diagnose() {
  echo "== NodePool 설정"
  kubectl get nodepools.karpenter.sh -o json |
    jq -c '.items[] | {name: .metadata.name, weight: .spec.weight, limits: .spec.limits, disruption: .spec.disruption,
      requirements: .spec.template.spec.requirements}' || true

  echo "== NodeClaim (노드마다 하나)"
  kubectl get nodeclaims.karpenter.sh -o json |
    jq -c '.items[] | {node: .status.nodeName, pool: .metadata.labels["karpenter.sh/nodepool"], created: .metadata.creationTimestamp,
      requests: .spec.resources.requests, allocatable: .status.allocatable,
      conditions: [.status.conditions[]? | "\(.type)=\(.status) \(.reason // "")"]}' || true

  echo "== 노드 이벤트 (최근 약 1시간)"
  kubectl get events -A -o json |
    jq -r '.items[] | select(.involvedObject.kind == "Node" or .involvedObject.kind == "NodeClaim" or .involvedObject.kind == "NodePool")
      | "\(.lastTimestamp // .eventTime) \(.involvedObject.kind)/\(.involvedObject.name) \(.reason): \(.message)"' | sort | tail -60 || true

  echo "== PodDisruptionBudget"
  kubectl get poddisruptionbudgets.policy -A || true

  echo "== 노드에 남은 파드 (DaemonSet 제외)"
  kubectl get pods -A -o json |
    jq -c '.items[] | select(.spec.nodeName != null)
      | select(.status.phase != "Succeeded" and .status.phase != "Failed")
      | select(any(.metadata.ownerReferences[]?; .kind == "DaemonSet") | not)
      | {node: .spec.nodeName, pod: "\(.metadata.namespace)/\(.metadata.name)",
         doNotDisrupt: .metadata.annotations["karpenter.sh/do-not-disrupt"],
         requests: [.spec.containers[].resources.requests]}' || true
}

stop() {
  local namespaces ns nodes
  namespaces=$(app_namespaces)

  # Argo CD 가 살아 있으면 줄인 파드를 바로 되살리므로 가장 먼저 멈춘다
  scale_down "$ARGOCD_NS"
  wait_no_pods "$ARGOCD_NS"
  for ns in $namespaces; do
    set_cronjobs_suspended "$ns" true
    scale_down "$ns"
  done

  rds_to stopped stop-db-instance

  # 노드 삭제는 Auto Mode 가 알아서 한다. 남으면 실패로 보지 않고 알리기만 한다
  # system 풀 노드는 Auto Mode 가 쓰는 노드라 뺀다
  for _ in $(seq 40); do
    nodes=$(kubectl get nodes -l "karpenter.sh/nodepool,karpenter.sh/nodepool!=system" -o name)
    [ -n "$nodes" ] || break
    sleep "$POLL_SECONDS"
  done
  [ -z "$nodes" ] || echo "::warning::노드가 남아 있습니다: $(tr '\n' ' ' <<< "$nodes") (diagnose 로 원인을 볼 수 있다)"
}

start() {
  local namespaces ns
  namespaces=$(app_namespaces)

  # 가장 오래 걸리는 RDS 를 먼저 깨워 두고, 기다리지 않고 파드를 켠다
  # 평시에는 DB 를 쓰는 파드(was)가 0 개라 RDS 가 켜지기 전에 파드를 켜도 된다
  rds_request available start-db-instance
  for ns in $namespaces; do scale_up "$ns"; done
  # Argo CD 는 마지막에 켠다. 꺼져 있던 동안 Git 에서 바뀐 것도 이때 반영된다
  scale_up "$ARGOCD_NS"

  for ns in $namespaces "$ARGOCD_NS"; do wait_ready "$ns"; done

  rds_wait available
  # RDS 가 켜진 뒤에 CronJob 을 켠다. bootstrap-DB 의 watch-source-ip 가 복제가 끊겨 있으면 다시 연결한다
  for ns in $namespaces; do set_cronjobs_suspended "$ns" false; done
}

case "${1:-}" in
  diagnose) diagnose ;;
  status) status ;;
  stop | start) "$1"; status ;;
  *) echo "사용법: $0 status|diagnose|stop|start" >&2; exit 2 ;;
esac
