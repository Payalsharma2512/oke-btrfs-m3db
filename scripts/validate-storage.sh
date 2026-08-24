#!/usr/bin/env bash
set -euo pipefail

namespace="${NAMESPACE:-m3db-btrfs}"
storage_class="${STORAGE_CLASS_NAME:-m3db-btrfs-local}"

pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

kubectl get nodes >/dev/null && pass "kubectl can list nodes"
kubectl get storageclass "$storage_class" >/dev/null && pass "StorageClass exists: $storage_class"
kubectl get pv -l app.kubernetes.io/name=m3db-btrfs-oke-poc >/dev/null && pass "POC PVs are queryable"
kubectl -n "$namespace" get pvc >/dev/null && pass "PVCs are queryable"

unbound="$(kubectl -n "$namespace" get pvc -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.phase}{"\n"}{end}' | awk '$2!="Bound"{print}')"
[ -z "$unbound" ] || fail "unbound PVCs: $unbound"
pass "all namespace PVCs are Bound"

kubectl get pv -l app.kubernetes.io/name=m3db-btrfs-oke-poc -o wide
kubectl -n "$namespace" get pvc -o wide

