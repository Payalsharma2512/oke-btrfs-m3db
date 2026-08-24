# M3DB on OKE with Btrfs-backed OCI Block Volumes

This repository is a reusable POC package for running M3DB on Oracle Kubernetes Engine with Kubernetes local PersistentVolumes backed by Btrfs-formatted OCI Block Volumes.

The validated flow is intentionally simple:

```text
OCI CLI wrapper creates Block Volume and OKE worker node pool
  -> wrapper attaches the volume to the worker
  -> OKE cloud-init runs the normal OKE bootstrap
  -> systemd prepares the attached volume as Btrfs
  -> Kubernetes Local PV exposes the Btrfs data directory
  -> M3DB PVC binds to the Local PV
```

The worker does not assume a Linux device name such as `/dev/sdb`. It discovers the attached data disk, protects the root disk, preserves existing Btrfs filesystems, and fails safely on any other filesystem signature.

This is a POC reference implementation. It does not make production-readiness claims.

## Repository Structure

```text
m3db-btrfs-oke-poc/
  cloud-init/
    m3db-btrfs-worker.yaml
  docs/
    architecture.md
    cleanup.md
    deployment.md
    recovery.md
    validation.md
  examples/
    config.example.env
  iam/
    README.md
  kubernetes/
    namespace.yaml
    storageclass.yaml
    local-pv-example.yaml
    m3db/
      etcd.yaml
      m3db-cluster.yaml
    load-test/
      query-proof-job.yaml
      writer-job.yaml
  scripts/
    cleanup.sh
    create-btrfs-worker.sh
    prepare-btrfs-volume.sh
    render-local-pvs.sh
    run-load-stage.sh
    validate-btrfs.sh
    validate-m3db.sh
    validate-storage.sh
```

## Prerequisites

- Existing OKE cluster.
- OCI CLI authenticated for the target tenancy.
- `kubectl` configured for the cluster.
- Python 3 on the machine running the wrapper scripts.
- M3DB operator installed before applying the `M3DBCluster` manifest.
- Network rules that allow pods to reach M3DB dbnode and coordinator service ports.

## IAM Setup

See [iam/README.md](iam/README.md).

The validated flow uses the OCI CLI principal to create the Block Volume, create the OKE node pool, and attach the volume. Instance Principal policies are documented as a template only if you move those OCI operations into worker-side automation.

## Configure

```bash
cp examples/config.example.env .work/config.env
edit .work/config.env
source .work/config.env
```

Do not commit `.work/config.env`.

## Create Dedicated Workers and Volumes

Create one dedicated worker and one OCI Block Volume per M3DB replica:

```bash
REPLICA=rep0 ./scripts/create-btrfs-worker.sh
REPLICA=rep1 ./scripts/create-btrfs-worker.sh
REPLICA=rep2 ./scripts/create-btrfs-worker.sh
```

Wait for the workers:

```bash
kubectl get nodes -l workload=m3db-btrfs,storage-test=btrfs-oci-block-volume -o wide
```

## Deploy Kubernetes Storage

Set node names for the three replica workers:

```bash
export REP0_NODE_NAME="<rep0_node_name>"
export REP1_NODE_NAME="<rep1_node_name>"
export REP2_NODE_NAME="<rep2_node_name>"
```

Render and apply Local PVs:

```bash
./scripts/render-local-pvs.sh
kubectl apply -f kubernetes/namespace.yaml
kubectl apply -f kubernetes/storageclass.yaml
kubectl apply -f .work/local-pvs.rendered.yaml
```

The StorageClass uses:

```text
provisioner: kubernetes.io/no-provisioner
volumeBindingMode: WaitForFirstConsumer
```

Each PV uses `ReadWriteOnce`, `Retain`, `local.path`, and `nodeAffinity`.

## Deploy M3DB

Install the M3DB operator first. Then:

```bash
kubectl apply -f kubernetes/m3db/etcd.yaml
kubectl -n m3db-btrfs rollout status statefulset/etcd --timeout=10m
kubectl apply -f kubernetes/m3db/m3db-cluster.yaml
kubectl -n m3db-btrfs get pods,pvc -o wide
```

The M3DB volume claim template requests `m3db-btrfs-local`.

## Run Load Test

The reference POC used staged writer counts. These are reproduction stages, not performance guarantees:

```bash
./scripts/run-load-stage.sh 12 100
./scripts/run-load-stage.sh 24 100
./scripts/run-load-stage.sh 48 100
./scripts/run-load-stage.sh 72 100
```

## Validate

Kubernetes storage:

```bash
./scripts/validate-storage.sh
```

M3DB health and write/query path:

```bash
./scripts/validate-m3db.sh
```

Btrfs on each worker:

```bash
sudo MOUNT_BASE=/mnt/m3db-btrfs ./scripts/validate-btrfs.sh
```

The Btrfs validation checks filesystem type, mount presence, `compress=zstd:3`, `noatime`, `btrfs filesystem show`, and `btrfs filesystem usage`.

## Recovery

See [docs/recovery.md](docs/recovery.md).

The validated manual path is:

```text
worker unavailable
  -> detach existing OCI Block Volume
  -> attach same volume to replacement worker
  -> preserve existing Btrfs filesystem
  -> remount filesystem
  -> recreate Local PV with replacement nodeAffinity
  -> reschedule/restart M3DB replica
  -> validate replica health and data access
```

Recovery operations are not automated by default.

## Cleanup

Preview:

```bash
./scripts/cleanup.sh
```

Apply Kubernetes cleanup:

```bash
APPLY_CLEANUP=true ./scripts/cleanup.sh
```

The namespace is not deleted unless `DELETE_POC_NAMESPACE=true` is also set.

OCI resource deletion is intentionally manual after reviewing the candidate node pools and volumes.

## Known Limitations

- This POC uses Kubernetes Local PVs, so PV `nodeAffinity` ties each replica to a worker.
- Local PV `nodeAffinity` is immutable; recovery requires PV recreation for replacement workers.
- The package assumes a pre-existing OKE cluster and M3DB operator.
- The load stages are validation stages, not benchmark claims.
- The wrapper-driven flow creates and attaches volumes before worker-side Btrfs preparation; worker-side Instance Principal volume creation is documented as an adaptation, not the validated default.
