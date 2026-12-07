#!/bin/sh
# Restart ambient pods that ztunnel does not proxy.
#
# After a node reboot, pods whose sandbox comes up before the istio-cni agent is ready are never enrolled:
# istio-cni logs "failed to reconcile inpod rules ... can't find netns for pod" and does not retry. The pods stay
# Running/Ready with ambient.istio.io/redirection=enabled, so istiod sends them HBONE, but ztunnel has no inbound
# listener in their netns and every mesh connection to :15008 is refused (incidents 2026-11-20, 11-25, 11-30).
#
# A pod is restarted when all of these hold:
#   - phase Running, annotated ambient.istio.io/redirection=enabled;
#   - older than MIN_AGE seconds (enrolment happens at pod creation);
#   - its UID is missing from ztunnel's config_dump workloadState (the pods ztunnel proxies).
# Guards: ztunnel and istio-cni must both be Ready for MIN_AGE, and ztunnel must proxy at least one pod.
# DRY_RUN=1 only prints. Single node: one ztunnel pod.
set -eu

MIN_AGE="${MIN_AGE:-300}"
DRY_RUN="${DRY_RUN:-0}"
NS=istio-system
now=$(date +%s)

age_of() { # RFC3339 timestamp -> seconds ago
    jq -nr --arg t "$1" --argjson now "$now" '$now - ($t | fromdateiso8601)'
}

ready_for() { # label selector -> seconds the first pod has been Ready (0 if not Ready)
    t=$(kubectl -n "$NS" get pod -l "$1" -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].lastTransitionTime}')
    s=$(kubectl -n "$NS" get pod -l "$1" -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}')
    [ "$s" = "True" ] && age_of "$t" || echo 0
}

for sel in app=ztunnel k8s-app=istio-cni-node; do
    r=$(ready_for "$sel")
    if [ "$r" -lt "$MIN_AGE" ]; then
        echo "skip: $sel Ready for ${r}s (< ${MIN_AGE}s)"
        exit 0
    fi
done

zt=$(kubectl -n "$NS" get pod -l app=ztunnel -o jsonpath='{.items[0].metadata.name}')
kubectl -n "$NS" port-forward "pod/$zt" 15000:15000 >/tmp/pf.log 2>&1 &
pf=$!
trap 'kill $pf 2>/dev/null || true' EXIT
i=0
until curl -fsS -o /tmp/dump.json http://127.0.0.1:15000/config_dump 2>/dev/null; do
    i=$((i + 1))
    [ "$i" -ge 10 ] && { echo "error: ztunnel admin unreachable"; cat /tmp/pf.log; exit 1; }
    sleep 1
done

jq -r '.workloadState | keys[]' /tmp/dump.json | sort >/tmp/enrolled
n=$(wc -l </tmp/enrolled)
if [ "$n" -eq 0 ]; then
    echo "skip: ztunnel proxies 0 pods (just restarted?)"
    exit 0
fi

kubectl get pods -A -o json | jq -r --argjson now "$now" --argjson min "$MIN_AGE" '
    .items[]
    | select(.status.phase == "Running")
    | select(.metadata.annotations["ambient.istio.io/redirection"] == "enabled")
    | select(($now - (.metadata.creationTimestamp | fromdateiso8601)) > $min)
    | "\(.metadata.uid) \(.metadata.namespace) \(.metadata.name)"' | sort >/tmp/ambient

missing=$(awk 'NR == FNR { enrolled[$1]; next } !($1 in enrolled)' /tmp/enrolled /tmp/ambient)
if [ -z "$missing" ]; then
    echo "ok: all $(wc -l </tmp/ambient) ambient pods enrolled (ztunnel proxies $n)"
    exit 0
fi

echo "$missing" | while read -r _ ns name; do
    if [ "$DRY_RUN" = "1" ]; then
        echo "would restart $ns/$name"
    else
        kubectl -n "$ns" delete pod "$name" --wait=false && echo "restarted $ns/$name"
    fi
done
