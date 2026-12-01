#!/usr/bin/env bash
set -euo pipefail

namespace="${NAMESPACE:-m3db-btrfs}"
storage_class="${STORAGE_CLASS_NAME:-m3db-btrfs-local}"

pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

kubectl get nodes >/dev/null
kubectl get storageclass "$storage_class" >/dev/null
for replica in rep0 rep1 rep2; do
  claim="m3db-data-simple-cluster-btrfs-${replica}-0"
  volume="m3db-btrfs-simple-cluster-${replica}"
  binding=$(kubectl -n "$namespace" get pvc "$claim" -o 'jsonpath={.status.phase}/{.spec.volumeName}/{.spec.storageClassName}')
  [[ "$binding" == "Bound/$volume/$storage_class" ]] || fail "$claim has unexpected binding: $binding"
  owner=$(kubectl get pv "$volume" -o 'jsonpath={.spec.claimRef.namespace}/{.spec.claimRef.name}')
  [[ "$owner" == "$namespace/$claim" ]] || fail "$volume points to $owner"
  pass "$claim bound to $volume"
done

kubectl get pv -l app.kubernetes.io/name=m3db-btrfs-oke-poc -o wide
kubectl -n "$namespace" get pvc -o wide

