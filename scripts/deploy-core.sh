#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source .work/config.env
for tool in oci kubectl python3; do command -v "$tool" >/dev/null; done
server=$(kubectl config view --minify -o 'jsonpath={.clusters[0].cluster.server}')
endpoints=$(oci ce cluster get --region "$OCI_REGION" --cluster-id "$CLUSTER_ID" --query data.endpoints)
python3 - "$server" "$endpoints" <<'PY'
import json
import sys
from urllib.parse import urlsplit

def address(value):
    return urlsplit(value if "://" in value else "https://" + value).netloc.lower()

endpoints = json.loads(sys.argv[2])
known = {address(v) for v in endpoints.values() if isinstance(v, str) and v}
if address(sys.argv[1]) not in known:
    sys.exit("Active Kubernetes server differs from the OCI cluster endpoints. Check kubeconfig.")
PY
kubectl --request-timeout=20s get --raw=/readyz
kubectl get crd m3dbclusters.operator.m3db.io >/dev/null
for replica in rep0 rep1 rep2; do
  echo "Provisioning $replica"
  REPLICA="$replica" ./scripts/create-btrfs-worker.sh
done
bash scripts/deploy-workload.sh
