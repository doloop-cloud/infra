#!/usr/bin/env bash
# Azure 를 작업 시간에만 켜 두기 위한 스크립트. infra.azure-power.yml 이 실행한다
#
#   azure-power.sh status | diagnose | stop | start
#
# AKS Automatic 은 클러스터를 중지(az aks stop)할 수 없다
# 대신 파드를 0 개로 줄이면 빈 사용자 노드를 AKS 가 자동으로 지운다
# 원래 파드 수는 각 워크로드의 annotation 에 적어 두고, start 때 그 숫자로 되돌린다
# 중간에 실패해도 같은 명령을 다시 실행하면 이어서 진행한다
set -euo pipefail

: "${AKS_RESOURCE_GROUP:?}" "${MYSQL_SERVER:?}"

ARGOCD_NS=argocd
ROLLOUTS_NS=argo-rollouts
ANNOTATION=doloop.io/replicas-before-stop
POLL_SECONDS="${POLL_SECONDS:-15}"

mysql_state() {
  az mysql flexible-server show -g "$AKS_RESOURCE_GROUP" -n "$MYSQL_SERVER" --query state -o tsv | tr -d '\r'
}

# 상태가 바뀌는 중(Starting · Stopping · Updating)이면 끝날 때까지 기다린다. 최대 POLL_SECONDS x 60 (15분)
mysql_settled_state() {
  local state
  for _ in $(seq 60); do
    state=$(mysql_state)
    case "$state" in
      Ready | Stopped) echo "$state"; return ;;
    esac
    echo "MySQL 상태가 $state 라 기다립니다" >&2
    sleep "$POLL_SECONDS"
  done
  echo "::error::MySQL 이 $state 상태에서 멈춰 있습니다" >&2
  return 1
}

# $1 = 원하는 상태(Ready | Stopped), $2 = az 명령(start | stop)
mysql_to() {
  local state
  state=$(mysql_settled_state)
  if [ "$state" = "$1" ]; then
    echo "MySQL 은 이미 $1 상태입니다"
    return
  fi
  echo "MySQL $2"
  az mysql flexible-server "$2" -g "$AKS_RESOURCE_GROUP" -n "$MYSQL_SERVER" -o none
  state=$(mysql_settled_state)
  [ "$state" = "$1" ] || { echo "::error::MySQL $2 후 상태가 $state 입니다"; return 1; }
}

# Argo CD Application 이 배포하는 네임스페이스. 앱이 늘어도 이 스크립트를 고치지 않아도 된다
# kube-* 는 AKS 가 관리하므로 건드리지 않는다
app_namespaces() {
  local apps
  apps=$(kubectl get applications.argoproj.io -n "$ARGOCD_NS" -o json)
  jq -r --arg argocd "$ARGOCD_NS" \
    '[.items[].spec.destination.namespace // empty]
     | unique[] | select(. != $argocd and (startswith("kube-") | not))' <<< "$apps"
}

# 끄고 켤 워크로드 종류. 카나리(Rollout)는 Argo Rollouts 가 설치되어 있을 때만 넣는다. 없는 종류를 조회하면 오류가 난다
workload_kinds() {
  local crd
  crd=$(kubectl get customresourcedefinitions.apiextensions.k8s.io rollouts.argoproj.io --ignore-not-found -o name) || return 1
  echo "deployments.apps,statefulsets.apps${crd:+,rollouts.argoproj.io}"
}

# 네임스페이스($1)의 워크로드를 0 개로 줄인다
# - AKS 가 만드는 Gateway 의 Deployment(petclinic-approuting-istio)는 건너뛴다. AKS 가 수정을 거부한다
# - operator 가 만드는 워크로드(Prometheus · Alertmanager)는 operator 가 사라진 뒤에 줄인다. 먼저 줄이면 되살린다
scale_down() {
  local list
  list=$(kubectl get "$KINDS" -n "$1" -o json |
    jq -r '.items[] | select(.spec.replicas > 0)
      | [.metadata.ownerReferences[]?.kind] as $owners
      | (if .metadata.labels["gateway.networking.k8s.io/gateway-name"] != null or any($owners[]; . == "Gateway") then "gateway"
         elif $owners != [] then "owned" else "own" end) as $group
      | [$group, .kind, .metadata.name, .spec.replicas] | @tsv')
  awk -F'\t' -v ns="$1" '$1 == "gateway" { print ns " " $2 "/" $3 ": AKS 가 관리해 건너뜁니다" }' <<< "$list"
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

# operator 는 Deployment 로 뜨므로, 네임스페이스($1)의 Deployment 파드가 모두 사라질 때까지 기다린다
wait_no_deployment_pods() {
  local left
  for _ in $(seq 20); do
    left=$(kubectl get pods -n "$1" -o json |
      jq -r '.items[] | select(any(.metadata.ownerReferences[]?; .kind == "ReplicaSet"))
        | select(.metadata.labels["gateway.networking.k8s.io/gateway-name"] == null)
        | select(.status.phase != "Succeeded" and .status.phase != "Failed") | .metadata.name')
    [ -n "$left" ] || return 0
    sleep "$POLL_SECONDS"
  done
  echo "::error::$1 의 파드가 아직 남아 있습니다: $(tr '\n' ' ' <<< "$left")"
  return 1
}

# Rollout 의 파드가 모두 사라질 때까지 기다린다
wait_no_rollout_pods() {
  local left
  for _ in $(seq 20); do
    left=$(kubectl get rollouts.argoproj.io -A -o json |
      jq -r '.items[] | select((.status.replicas // 0) > 0) | "\(.metadata.namespace)/\(.metadata.name)"')
    [ -n "$left" ] || return 0
    sleep "$POLL_SECONDS"
  done
  echo "::error::Rollout 의 파드가 아직 남아 있습니다: $(tr '\n' ' ' <<< "$left")"
  return 1
}

# 기록해 둔 숫자로 되돌리고 기록을 지운다. 기록이 없는 워크로드(원래 0 개)는 건드리지 않는다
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
    if [ "$kind" = Rollout ]; then
      # kubectl rollout status 는 Rollout 을 모른다. 준비된 파드 수로 확인한다
      kubectl wait "rollouts.argoproj.io/$name" -n "$1" --for=jsonpath='{.status.availableReplicas}'="$replicas" --timeout=10m
    else
      kubectl rollout status "$kind/$name" -n "$1" --timeout=10m
    fi || echo "::warning::$1 $kind/$name 이 아직 준비되지 않았습니다"
  done <<< "$list"
}

status() {
  echo "== MySQL"
  mysql_state
  echo "== 노드"
  kubectl get nodes -L karpenter.sh/nodepool,node.kubernetes.io/instance-type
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
      taints: .spec.template.spec.taints, requirements: .spec.template.spec.requirements}' || true

  echo "== NodeClaim (노드마다 하나)"
  kubectl get nodeclaims.karpenter.sh -o json |
    jq -c '.items[] | {node: .status.nodeName, pool: .metadata.labels["karpenter.sh/nodepool"], created: .metadata.creationTimestamp,
      image: ((.status.imageID // "") | split("/") | last), requests: .spec.resources.requests, allocatable: .status.allocatable,
      conditions: [.status.conditions[]? | "\(.type)=\(.status) \(.reason // "")"]}' || true

  echo "== 노드 이벤트 (최근 약 1시간)"
  kubectl get events -A -o json |
    jq -r '.items[] | select(.involvedObject.kind == "Node" or .involvedObject.kind == "NodeClaim" or .involvedObject.kind == "NodePool")
      | "\(.lastTimestamp // .eventTime) \(.involvedObject.kind)/\(.involvedObject.name) \(.reason): \(.message)"' | sort | tail -60 || true

  echo "== PodDisruptionBudget"
  kubectl get poddisruptionbudgets.policy -A || true

  echo "== 사용자 노드의 파드가 노드를 고르는 규칙 (DaemonSet 제외)"
  kubectl get pods -A -o json |
    jq -c '.items[] | select((.spec.nodeName // "") | test("^aks-(system-surge|default|burstable)-"))
      | select(any(.metadata.ownerReferences[]?; .kind == "DaemonSet") | not)
      | {node: .spec.nodeName, pod: "\(.metadata.namespace)/\(.metadata.name)",
         doNotDisrupt: .metadata.annotations["karpenter.sh/do-not-disrupt"],
         requests: [.spec.containers[].resources.requests], nodeSelector: .spec.nodeSelector,
         nodeAffinity: .spec.affinity.nodeAffinity, podAntiAffinity: .spec.affinity.podAntiAffinity,
         spread: [.spec.topologySpreadConstraints[]? | {topologyKey, maxSkew, whenUnsatisfiable, minDomains}]}' || true
}

stop() {
  local namespaces ns nodes
  namespaces=$(app_namespaces)

  # Argo CD 가 살아 있으면 줄인 파드를 바로 되살리므로 가장 먼저 멈춘다
  scale_down "$ARGOCD_NS"
  wait_no_pods "$ARGOCD_NS"
  # Rollout 의 파드는 Argo Rollouts 가 줄인다. 먼저 끄면 파드가 그대로 남으므로 맨 마지막에 끈다
  for ns in $namespaces; do
    [ "$ns" = "$ROLLOUTS_NS" ] || scale_down "$ns"
  done
  if grep -qx "$ROLLOUTS_NS" <<< "$namespaces"; then
    [[ "$KINDS" != *rollouts* ]] || wait_no_rollout_pods
    scale_down "$ROLLOUTS_NS"
  fi

  mysql_to Stopped stop

  # 노드 삭제는 AKS 가 알아서 한다. 남으면 실패로 보지 않고 알리기만 한다
  # 사용자 노드 풀(default · burstable)을 모두 본다. system-surge 는 AKS 가 쓰는 노드라 뺀다
  for _ in $(seq 40); do
    nodes=$(kubectl get nodes -l "karpenter.sh/nodepool,karpenter.sh/nodepool!=system-surge" -o name)
    [ -n "$nodes" ] || break
    sleep "$POLL_SECONDS"
  done
  [ -z "$nodes" ] || echo "::warning::사용자 노드가 남아 있습니다: $(tr '\n' ' ' <<< "$nodes")"
}

start() {
  local namespaces ns
  namespaces=$(app_namespaces)

  # WAS 가 DB 에 붙을 수 있게 MySQL 을 먼저 켠다
  mysql_to Ready start
  for ns in $namespaces; do scale_up "$ns"; done
  # Argo CD 는 마지막에 켠다. 꺼져 있던 동안 Git 에서 바뀐 것도 이때 반영된다
  scale_up "$ARGOCD_NS"

  for ns in $namespaces "$ARGOCD_NS"; do wait_ready "$ns"; done
}

case "${1:-}" in
  diagnose) diagnose ;;
  status) KINDS=$(workload_kinds); status ;;
  stop | start) KINDS=$(workload_kinds); "$1"; status ;;
  *) echo "사용법: $0 status|diagnose|stop|start" >&2; exit 2 ;;
esac
