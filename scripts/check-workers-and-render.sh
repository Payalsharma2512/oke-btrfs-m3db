#!/usr/bin/env bash
set -euo pipefail

# Local PVs match the hostname label. The probe is pinned by Kubernetes node name.
namespace=m3db-btrfs
probe=""
cleanup() {
  if [[ -n "$probe" ]]; then
    kubectl -n "$namespace" delete "$probe" --ignore-not-found --wait=false >/dev/null
  fi
}
trap cleanup EXIT
for replica in rep0 rep1 rep2; do
  selector="workload=m3db-btrfs,storage-test=btrfs-oci-block-volume,m3db-replica=$replica"
  deadline=$((SECONDS + 900))
  while :; do
    nodes=$(kubectl get nodes -l "$selector" -o name)
    if [[ "$nodes" == *$'\n'* ]]; then
      echo "Multiple workers match $replica: $nodes" >&2
      exit 1
    fi
    [[ -n "$nodes" ]] && break
    if (( SECONDS >= deadline )); then
      echo "Timed out waiting for a worker matching $selector" >&2
      exit 1
    fi
    sleep 5
  done
  kubectl wait --for=condition=Ready "$nodes" --timeout=15m
  hostname=$(kubectl get "$nodes" -o 'jsonpath={.metadata.labels.kubernetes\.io/hostname}')
  [[ -n "$hostname" ]] || { echo "$nodes has no hostname label" >&2; exit 1; }
  probe=$(kubectl -n "$namespace" create -f - -o name <<EOF
apiVersion: v1
kind: Pod
metadata:
  generateName: btrfs-check-$replica-
spec:
  nodeName: ${nodes#*/}
  restartPolicy: Never
  activeDeadlineSeconds: 900
  automountServiceAccountToken: false
  containers:
    - name: check
      image: busybox:1.36
      command: ["/bin/sh", "-ec", "test -d /volume && awk '\$2 == \"/volume\" && \$3 == \"btrfs\" {ok=1} END {exit !ok}' /proc/mounts"]
      volumeMounts:
        - {name: data, mountPath: /volume, readOnly: true}
  volumes:
    - name: data
      hostPath: {path: /mnt/m3db-btrfs/$replica/data, type: Directory}
EOF
)
  if ! kubectl -n "$namespace" wait --for=jsonpath='{.status.phase}'=Succeeded "$probe" --timeout=16m; then
    kubectl -n "$namespace" describe "$probe" >&2
    echo "Check prepare-btrfs-worker-volume.service on $nodes" >&2
    exit 1
  fi
  cleanup
  probe=""
  export "${replica^^}_NODE_NAME=$hostname"
done
./scripts/render-local-pvs.sh
