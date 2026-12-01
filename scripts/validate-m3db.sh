#!/usr/bin/env bash
set -euo pipefail

namespace="${NAMESPACE:-m3db-btrfs}"
cluster="${M3DB_CLUSTER_NAME:-simple-cluster-btrfs}"

pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

kubectl -n "$namespace" get m3dbcluster "$cluster" >/dev/null && pass "M3DBCluster exists"
kubectl -n "$namespace" rollout status statefulset/etcd --timeout=10m && pass "etcd StatefulSet rolled out"

for replica in rep0 rep1 rep2; do
  pod="${cluster}-${replica}-0"
  kubectl -n "$namespace" wait --for=create "pod/${pod}" --timeout=15m
  kubectl -n "$namespace" wait --for=condition=Ready "pod/${pod}" --timeout=15m
  pass "M3DB pod Ready: ${pod}"
done

if kubectl -n "$namespace" get job m3db-query-proof >/dev/null 2>&1; then
  kubectl -n "$namespace" delete job m3db-query-proof
fi
kubectl apply -f kubernetes/load-test/query-proof-job.yaml
kubectl -n "$namespace" wait --for=condition=complete job/m3db-query-proof --timeout=10m
kubectl -n "$namespace" logs job/m3db-query-proof
pass "M3DB write/query proof completed"

