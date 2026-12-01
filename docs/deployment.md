# Deploy M3DB with Btrfs on OKE

## Prepare the environment

Use Bash on Linux with Git, Python 3, the authenticated OCI CLI, and kubectl. Use an existing VCN-native OKE cluster and install the M3DB operator in the prerequisite step below if needed. The operator must watch the `m3db-btrfs` namespace. The deploying principal needs the [OCI permissions](../iam/README.md) and Kubernetes permissions to create the example resources, including temporary pods with read-only hostPath mounts. Allow pod traffic to the dbnode and coordinator services. The example provisions three workers and three 100 GiB volumes.

```bash
git clone https://github.com/Payalsharma2512/oke-btrfs-m3db.git
cd oke-btrfs-m3db
mkdir -p .work
cp examples/config.example.env .work/config.env
```

Open `.work/config.env` in your editor. Replace each angle-bracket value with the target region, compartment and cluster OCIDs, availability domain, worker and pod subnet OCIDs, cluster Kubernetes version, and compatible Btrfs-capable OKE image OCID. Choose an available worker shape and a unique `NODE_POOL_NAME_PREFIX` for this deployment. The wrapper looks up existing volumes by name in the compartment and availability domain. Keep the supplied namespace, storage class, size, and mount base for the included manifests.

```bash
source .work/config.env
oci ce cluster get --region "$OCI_REGION" --cluster-id "$CLUSTER_ID" --query data.name
kubectl config current-context
kubectl --request-timeout=20s get --raw=/readyz
```

Confirm that kubectl points to that same OKE cluster and that the API returns `ok` before provisioning. On a workstation that requires an HTTPS proxy, configure kubectl to use the approved proxy for this endpoint. Run the following blocks from the repository root in the same shell.

### M3DB operator prerequisite

On a fresh test cluster with cluster-admin access, install the pinned operator after verifying the Kubernetes context. Skip installation if the cluster already has a compatible operator.

```bash
kubectl apply --server-side -f https://raw.githubusercontent.com/m3db/m3db-operator/v0.14.0/bundle.yaml
kubectl wait --for=condition=Established crd/m3dbclusters.operator.m3db.io --timeout=2m
```

The operator can remain Pending until the first workers register.

## Provision the three workers

```bash
(
  for replica in rep0 rep1 rep2; do
    REPLICA="$replica" ./scripts/create-btrfs-worker.sh || exit 1
  done
)
```

Continue once all three volume attachments succeed. If a run stops, inspect the reported node pool and volume before retrying that replica. The wrapper refuses a duplicate pool name.

## Check storage and deploy M3DB

```bash
(
  set -e
  kubectl apply -f kubernetes/namespace.yaml
  ./scripts/check-workers-and-render.sh
  kubectl apply -f kubernetes/storageclass.yaml
  kubectl apply -f .work/local-pvs.rendered.yaml
  kubectl apply -f kubernetes/m3db/etcd.yaml
  kubectl -n m3db-btrfs rollout status statefulset/etcd --timeout=10m
  kubectl apply -f kubernetes/m3db/m3db-cluster.yaml
  ./scripts/validate-m3db.sh
  ./scripts/validate-storage.sh
)
```

The check finds one Ready worker per replica label and mounts its expected data directory read-only in a temporary pod. Kubernetes waits for the directory to exist. The probe checks the filesystem type before the script renders PV affinity using each worker's hostname label. A successful deployment finishes with three Ready dbnodes, bound storage claims, and a successful write and query through M3Coordinator.

## Deploy with Codex

Open the clone in Codex after filling in the config. Use this prompt:

> Follow docs/deployment.md using my .work/config.env. Verify the target cluster and prerequisites, provision the three workers, check each Btrfs directory, deploy M3DB, and report the PVC bindings and write/query result. Stop on a failed check. Run load tests or cleanup only if I request them.

## Optional load test

Run a single stage first. Additional supported stages use 24, 48, or 72 writers.

```bash
./scripts/run-load-stage.sh 12 100
```

See [validation](validation.md) for worker checks and [cleanup](cleanup.md) for removing the POC.
