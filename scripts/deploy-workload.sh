#!/usr/bin/env bash
set -euo pipefail

# Run after the three worker volumes are attached, using the verified cluster context.
cd "$(dirname "$0")/.."
source .work/config.env
kubectl apply -f kubernetes/namespace.yaml
./scripts/check-workers-and-render.sh
kubectl apply -f kubernetes/storageclass.yaml
kubectl apply -f .work/local-pvs.rendered.yaml
kubectl apply -f kubernetes/m3db/etcd.yaml
kubectl -n m3db-btrfs rollout status statefulset/etcd --timeout=10m
kubectl apply -f kubernetes/m3db/m3db-cluster.yaml
./scripts/validate-m3db.sh
./scripts/validate-storage.sh
