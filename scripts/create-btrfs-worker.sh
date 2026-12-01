#!/usr/bin/env bash
set -euo pipefail

require_env() {
  local name="$1"
  if [[ -z "${!name:-}" || "${!name}" == *"<"* ]]; then
    echo "ERROR: ${name} is required" >&2
    exit 1
  fi
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "ERROR: required command not found: $1" >&2
    exit 1
  }
}

require_cmd oci
require_cmd python3

require_env OCI_REGION
require_env COMPARTMENT_ID
require_env CLUSTER_ID
require_env AVAILABILITY_DOMAIN
require_env WORKER_SUBNET_ID
require_env POD_SUBNET_ID
require_env KUBERNETES_VERSION
require_env NODE_IMAGE_ID
require_env REPLICA

NODE_POOL_NAME="${NODE_POOL_NAME:-${NODE_POOL_NAME_PREFIX:-m3db-btrfs}-${REPLICA}}"
NODE_SHAPE="${NODE_SHAPE:-VM.Standard.E6.Ax.Flex}"
NODE_OCPUS="${NODE_OCPUS:-1}"
NODE_MEMORY_GBS="${NODE_MEMORY_GBS:-16}"
VOLUME_NAME="${VOLUME_NAME:-${NODE_POOL_NAME}-data}"
VOLUME_SIZE_GBS="${VOLUME_SIZE_GBS:-100}"
VOLUME_VPUS_PER_GB="${VOLUME_VPUS_PER_GB:-10}"
MOUNT_BASE="${MOUNT_BASE:-/mnt/m3db-btrfs}"
MOUNT_PATH="${MOUNT_PATH:-${MOUNT_BASE}/${REPLICA}}"
DATA_DIR_OWNER="${DATA_DIR_OWNER:-1000}"
DATA_DIR_GROUP="${DATA_DIR_GROUP:-1000}"
DATA_DIR_MODE="${DATA_DIR_MODE:-0750}"
BTRFS_LABEL="${BTRFS_LABEL:-m3db-btrfs-${REPLICA}}"
WORK_DIR="${WORK_DIR:-.work/${REPLICA}}"
CLOUD_INIT_TEMPLATE="${CLOUD_INIT_TEMPLATE:-cloud-init/m3db-btrfs-worker.yaml}"

case "${REPLICA}" in
  rep0|rep1|rep2) ;;
  *) echo "ERROR: REPLICA must be rep0, rep1, or rep2" >&2; exit 1 ;;
esac

mkdir -p "${WORK_DIR}"

echo "Checking for an existing non-deleted node pool named ${NODE_POOL_NAME}"
existing_node_pool_count="$(
  oci ce node-pool list \
    --region "${OCI_REGION}" \
    --cluster-id "${CLUSTER_ID}" \
    --compartment-id "${COMPARTMENT_ID}" \
    --all | python3 -c 'import json,sys; name=sys.argv[1]; payload=sys.stdin.read(); doc=json.loads(payload) if payload.strip() else {}; print(sum(1 for pool in doc.get("data", []) if pool.get("name")==name and pool.get("lifecycle-state") not in ("DELETING", "DELETED")))' "${NODE_POOL_NAME}"
)"
if [ "${existing_node_pool_count}" != "0" ]; then
  echo "ERROR: a non-deleted node pool named ${NODE_POOL_NAME} already exists" >&2
  exit 1
fi

echo "Creating or reusing OCI Block Volume: ${VOLUME_NAME}"
volume_id="$(
  oci bv volume list \
    --region "${OCI_REGION}" \
    --compartment-id "${COMPARTMENT_ID}" \
    --availability-domain "${AVAILABILITY_DOMAIN}" \
    --display-name "${VOLUME_NAME}" \
    --lifecycle-state AVAILABLE \
    --all | python3 -c 'import json, sys
pools_name, replica, size = sys.argv[1:]
volumes = json.load(sys.stdin)["data"]
if len(volumes) > 1:
    sys.exit("Multiple available volumes match this name; inspect their identities")
if volumes:
    volume = volumes[0]
    tags = volume.get("freeform-tags") or {}
    if (tags.get("poc"), tags.get("node_pool_name"), tags.get("replica")) != ("m3db-btrfs-oke", pools_name, replica) or str(volume["size-in-gbs"]) != size:
        sys.exit("Existing volume ownership or size differs; refusing to reuse it")
    print(volume["id"])' "${NODE_POOL_NAME}" "${REPLICA}" "${VOLUME_SIZE_GBS}"
)"

if [ -n "${volume_id}" ] && [ "${volume_id}" != "null" ]; then
  echo "Reusing available volume: ${volume_id}"
else
  volume_id="$(
    oci bv volume create \
      --region "${OCI_REGION}" \
      --compartment-id "${COMPARTMENT_ID}" \
      --availability-domain "${AVAILABILITY_DOMAIN}" \
      --display-name "${VOLUME_NAME}" \
      --size-in-gbs "${VOLUME_SIZE_GBS}" \
      --vpus-per-gb "${VOLUME_VPUS_PER_GB}" \
      --freeform-tags "{\"poc\":\"m3db-btrfs-oke\",\"replica\":\"${REPLICA}\",\"node_pool_name\":\"${NODE_POOL_NAME}\"}" \
      --wait-for-state AVAILABLE \
      --query 'data.id' \
      --raw-output
  )"
fi
[ -n "${volume_id}" ] && [ "${volume_id}" != "null" ] || { echo "ERROR: volume create/reuse failed" >&2; exit 1; }
echo "Volume: ${volume_id}"

rendered_cloud_init="${WORK_DIR}/m3db-btrfs-worker.rendered.yaml"
python3 - "$CLOUD_INIT_TEMPLATE" "$rendered_cloud_init" <<PY
from pathlib import Path
import sys
template = Path(sys.argv[1]).read_text()
replacements = {
    "__EXPECTED_VOLUME_ID__": "${volume_id}",
    "__EXPECTED_VOLUME_SIZE_GBS__": "${VOLUME_SIZE_GBS}",
    "__MOUNT_PATH__": "${MOUNT_PATH}",
    "__DATA_DIR_OWNER__": "${DATA_DIR_OWNER}",
    "__DATA_DIR_GROUP__": "${DATA_DIR_GROUP}",
    "__DATA_DIR_MODE__": "${DATA_DIR_MODE}",
    "__BTRFS_LABEL__": "${BTRFS_LABEL}",
}
for key, value in replacements.items():
    template = template.replace(key, value)
Path(sys.argv[2]).write_bytes(template.encode("utf-8"))
PY

user_data="$(
  python3 - "$rendered_cloud_init" <<PY
from pathlib import Path
import base64, sys
print(base64.b64encode(Path(sys.argv[1]).read_bytes()).decode())
PY
)"

request_json="${WORK_DIR}/node-pool-create.json"
python3 - "$request_json" <<PY
import json, os, sys
request = {
    "clusterId": os.environ["CLUSTER_ID"],
    "compartmentId": os.environ["COMPARTMENT_ID"],
    "name": "${NODE_POOL_NAME}",
    "kubernetesVersion": os.environ["KUBERNETES_VERSION"],
    "nodeShape": "${NODE_SHAPE}",
    "nodeShapeConfig": {
        "ocpus": float("${NODE_OCPUS}"),
        "memoryInGBs": float("${NODE_MEMORY_GBS}"),
    },
    "nodeImageId": os.environ["NODE_IMAGE_ID"],
    "size": 1,
    "placementConfigs": [{
        "availabilityDomain": os.environ["AVAILABILITY_DOMAIN"],
        "subnetId": os.environ["WORKER_SUBNET_ID"],
    }],
    "cniType": "OCI_VCN_IP_NATIVE",
    "maxPodsPerNode": 31,
    "podSubnetIds": [os.environ["POD_SUBNET_ID"]],
    "initialNodeLabels": [
        {"key": "workload", "value": "m3db-btrfs"},
        {"key": "storage-test", "value": "btrfs-oci-block-volume"},
        {"key": "m3db-replica", "value": os.environ["REPLICA"]},
    ],
    "nodeMetadata": {"user_data": "${user_data}"},
}
Path = __import__("pathlib").Path
Path(sys.argv[1]).write_text(json.dumps(request, separators=(",", ":")))
PY

echo "Creating OKE node pool: ${NODE_POOL_NAME}"
oci ce node-pool create \
  --region "${OCI_REGION}" \
  --from-json "file://${request_json}" >/dev/null

node_pool_id=""
for _ in $(seq 1 60); do
  node_pool_id="$(
    oci ce node-pool list \
      --region "${OCI_REGION}" \
      --cluster-id "${CLUSTER_ID}" \
      --compartment-id "${COMPARTMENT_ID}" \
      --all | python3 -c 'import json,sys
name=sys.argv[1]
pools=[p for p in json.load(sys.stdin).get("data", []) if p.get("name")==name and p.get("lifecycle-state") not in ("DELETING","DELETED")]
if len(pools)>1:
    raise SystemExit("multiple matching node pools appeared after create")
print(pools[0].get("id","") if len(pools)==1 else "")' "${NODE_POOL_NAME}" 2>/dev/null || true
  )"
  [ -n "${node_pool_id}" ] && [ "${node_pool_id}" != "null" ] && break
  sleep 10
done
[ -n "${node_pool_id}" ] && [ "${node_pool_id}" != "null" ] || { echo "ERROR: could not find node pool ID" >&2; exit 1; }
echo "Node pool: ${node_pool_id}"

echo "Waiting for worker instance..."
instance_id=""
for _ in $(seq 1 120); do
  instance_id="$(
    oci ce node-pool get \
      --region "${OCI_REGION}" \
      --node-pool-id "${node_pool_id}" \
      --query 'data.nodes[0].id' \
      --raw-output 2>/dev/null || true
  )"
  [ -n "${instance_id}" ] && [ "${instance_id}" != "null" ] && break
  sleep 10
done
[ -n "${instance_id}" ] && [ "${instance_id}" != "null" ] || { echo "ERROR: worker instance did not appear" >&2; exit 1; }
echo "Worker instance: ${instance_id}"

echo "Attaching volume to worker..."
attachment_id="$(
  oci compute volume-attachment attach-paravirtualized-volume \
    --region "${OCI_REGION}" \
    --instance-id "${instance_id}" \
    --volume-id "${volume_id}" \
    --display-name "${VOLUME_NAME}-attachment" \
    --wait-for-state ATTACHED \
    --query 'data.id' \
    --raw-output
)"

echo "Outputs:"
echo "  replica=${REPLICA}"
echo "  node_pool_id=${node_pool_id}"
echo "  instance_id=${instance_id}"
echo "  volume_id=${volume_id}"
echo "  attachment_id=${attachment_id}"
echo "  mount_path=${MOUNT_PATH}"
echo "  rendered_cloud_init=${rendered_cloud_init}"

