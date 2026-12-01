#!/usr/bin/env bash
set -euo pipefail

namespace="${NAMESPACE:-m3db-btrfs}"
prefix="${NODE_POOL_NAME_PREFIX:-m3db-btrfs}"
apply="${APPLY_CLEANUP:-false}"

echo "Cleanup is scoped to Kubernetes resources labeled app.kubernetes.io/name=m3db-btrfs-oke-poc and OCI node pools/volumes with the configured prefix/tags."
echo "This script does not delete an OKE cluster, unrelated node pools, or unrelated volumes."

if [ "$apply" != "true" ]; then
  echo "Dry run. Set APPLY_CLEANUP=true to delete scoped POC resources."
  kubectl -n "$namespace" get all,pvc -l app.kubernetes.io/name=m3db-btrfs-oke-poc 2>/dev/null || true
  kubectl get pv -l app.kubernetes.io/name=m3db-btrfs-oke-poc 2>/dev/null || true
  exit 0
fi

kubectl -n "$namespace" delete job -l app.kubernetes.io/name=m3db-btrfs-oke-poc --ignore-not-found=true
kubectl -n "$namespace" delete m3dbcluster -l app.kubernetes.io/name=m3db-btrfs-oke-poc --ignore-not-found=true
kubectl -n "$namespace" delete statefulset,service -l app.kubernetes.io/name=m3db-btrfs-oke-poc --ignore-not-found=true
kubectl -n "$namespace" delete pvc -l app.kubernetes.io/name=m3db-btrfs-oke-poc --ignore-not-found=true
kubectl delete pv -l app.kubernetes.io/name=m3db-btrfs-oke-poc --ignore-not-found=true
kubectl delete storageclass -l app.kubernetes.io/name=m3db-btrfs-oke-poc --ignore-not-found=true

if [ "${DELETE_POC_NAMESPACE:-false}" = "true" ]; then
  kubectl delete namespace "$namespace" --ignore-not-found=true
else
  echo "Namespace ${namespace} was left in place. Set DELETE_POC_NAMESPACE=true if it is dedicated to this POC."
fi

if command -v oci >/dev/null 2>&1 && [ -n "${OCI_REGION:-}" ] && [ -n "${COMPARTMENT_ID:-}" ] && [ -n "${CLUSTER_ID:-}" ]; then
  echo "Listing candidate OCI node pools and volumes. Delete them manually after confirming IDs:"
  oci ce node-pool list --region "$OCI_REGION" --cluster-id "$CLUSTER_ID" --compartment-id "$COMPARTMENT_ID" --all \
    --query "data[?starts_with(name, '${prefix}')].[name,id,\"lifecycle-state\"]"
  oci bv volume list --region "$OCI_REGION" --compartment-id "$COMPARTMENT_ID" --all \
    --query "data[?\"freeform-tags\".poc=='m3db-btrfs-oke'].[\"display-name\",id,\"lifecycle-state\"]"
fi
