# Deployment

## 1. Configure Environment

```bash
cp examples/config.example.env .work/config.env
edit .work/config.env
source .work/config.env
```

## 2. Create Dedicated Workers

Run one worker/volume flow per replica:

```bash
REPLICA=rep0 ./scripts/create-btrfs-worker.sh
REPLICA=rep1 ./scripts/create-btrfs-worker.sh
REPLICA=rep2 ./scripts/create-btrfs-worker.sh
```

Wait for the workers:

```bash
kubectl get nodes -l workload=m3db-btrfs,storage-test=btrfs-oci-block-volume -o wide
```

Optionally taint the dedicated workers:

```bash
kubectl taint node <replica_node_name> storage-test=btrfs:NoSchedule
```

## 3. Deploy Storage

Set the Kubernetes node names for each replica:

```bash
export REP0_NODE_NAME="<rep0_node_name>"
export REP1_NODE_NAME="<rep1_node_name>"
export REP2_NODE_NAME="<rep2_node_name>"
```

Render and apply the local PVs:

```bash
./scripts/render-local-pvs.sh
kubectl apply -f kubernetes/namespace.yaml
kubectl apply -f kubernetes/storageclass.yaml
kubectl apply -f .work/local-pvs.rendered.yaml
```

## 4. Deploy M3DB

Install the M3DB operator before applying the `M3DBCluster` custom resource. Use the operator version and installation method approved for your cluster.

```bash
kubectl apply -f kubernetes/m3db/etcd.yaml
kubectl -n m3db-btrfs rollout status statefulset/etcd --timeout=10m
kubectl apply -f kubernetes/m3db/m3db-cluster.yaml
```

Watch M3DB:

```bash
kubectl -n m3db-btrfs get pods,pvc -o wide
kubectl -n m3db-btrfs get m3dbcluster simple-cluster-btrfs
```

## 5. Run Load Stages

The reference validation used staged writer counts. These are validation stages, not portable performance claims.

```bash
./scripts/run-load-stage.sh 12 100
./scripts/run-load-stage.sh 24 100
./scripts/run-load-stage.sh 48 100
./scripts/run-load-stage.sh 72 100
```

Run a coordinator write/query proof:

```bash
./scripts/validate-m3db.sh
```

