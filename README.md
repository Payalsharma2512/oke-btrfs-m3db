# M3DB on OKE with Btrfs-backed OCI Block Volumes

This repository is a reusable POC package for running M3DB on Oracle Kubernetes Engine with Kubernetes local PersistentVolumes backed by Btrfs-formatted OCI Block Volumes.

## Architecture

Each M3DB replica runs on a dedicated OKE worker. Its persistent volume claim (PVC) binds to a local persistent volume (PV) pinned to that worker. Btrfs stores the replica's data on the attached OCI Block Volume.

```mermaid
flowchart TB
    test["Write and query test"] --> coord["M3Coordinator"]
    coord --> r0["Worker 0: M3DB rep0"]
    coord --> r1["Worker 1: M3DB rep1"]
    coord --> r2["Worker 2: M3DB rep2"]
    r0 --> p0["PVC / local PV 0"]
    r1 --> p1["PVC / local PV 1"]
    r2 --> p2["PVC / local PV 2"]
    p0 --> v0[("OCI Block Volume 0 · Btrfs")]
    p1 --> v1[("OCI Block Volume 1 · Btrfs")]
    p2 --> v2[("OCI Block Volume 2 · Btrfs")]
```

### From an attached disk to a bound claim

```mermaid
flowchart TD
    provision["Create one worker and one OCI Block Volume per replica"]
    provision --> attach["Attach the volume to its worker"]
    provision --> bootstrap["Cloud-init bootstraps the OKE worker"]
    attach --> mount["Worker service prepares and mounts the Btrfs volume"]
    bootstrap --> mount
    mount --> check["Verify the replica data directory is on Btrfs"]
    check --> render["Render the local PV using the worker hostname label"]
    render --> bind["Apply storage and M3DB manifests; bind the replica PVC"]
```

The worker does not assume a Linux device name such as `/dev/sdb`. It discovers the attached data disk, protects the root disk, preserves existing Btrfs filesystems, and fails safely on any other filesystem signature.

This is a POC reference implementation. It does not make production-readiness claims.

## Deploy and validate

### 1. Configure access and verify the cluster

Use Bash on Linux with Git, Python 3, the authenticated OCI CLI, and kubectl. Use an existing VCN-native OKE cluster and install the M3DB operator in the prerequisite step below if needed. The operator must watch the `m3db-btrfs` namespace. The deploying principal needs the [OCI permissions](iam/README.md) and Kubernetes permissions to create the example resources, including temporary pods with read-only hostPath mounts. Allow pod traffic to the dbnode and coordinator services. The example provisions three workers and three 100 GiB volumes.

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

### 2. Install the M3DB operator

On a fresh test cluster with cluster-admin access, install the pinned operator after verifying the Kubernetes context. Skip installation if the cluster already has a compatible operator.

```bash
kubectl apply --server-side -f https://raw.githubusercontent.com/m3db/m3db-operator/v0.14.0/bundle.yaml
kubectl wait --for=condition=Established crd/m3dbclusters.operator.m3db.io --timeout=2m
```

The operator can remain Pending until the first workers register.

### 3. Provision the three workers

```bash
(
  for replica in rep0 rep1 rep2; do
    REPLICA="$replica" ./scripts/create-btrfs-worker.sh || exit 1
  done
)
```

Continue once all three volume attachments succeed. If a run stops, inspect the reported node pool and volume before retrying that replica. The wrapper refuses a duplicate pool name.

### 4. Check storage, deploy M3DB, and verify a write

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

### Live test result

On December 1, 2026, the deployment passed on a fresh OKE v1.36.4 cluster in Ashburn.

| Step | Observed result |
| --- | --- |
| Cluster access and operator installation | The API returned `ok`, and M3DB operator v0.14.0 was running. |
| Worker provisioning | Three workers each received a dedicated OCI Block Volume. |
| Btrfs and PV checks | All three data directories passed the Btrfs probe. All three 100 GiB claims bound to their corresponding local PVs. |
| M3DB write and query | All three replicas became Ready. M3Coordinator returned the written value `123.45` for the test metric. |

The run covered initial deployment and read-back. Load stages, worker replacement, and the repository cleanup script were outside its scope. OCI separately confirmed deletion of the temporary test infrastructure.

### Deploy with Codex

Open the clone in Codex after filling in the config. Use this prompt:

> Follow docs/deployment.md using my .work/config.env. Verify the target cluster and prerequisites, provision the three workers, check each Btrfs directory, deploy M3DB, and report the PVC bindings and write/query result. Stop on a failed check. Run load tests or cleanup only if I request them.

## Following the blog from a fresh clone

Start at [Prepare the environment](docs/deployment.md#prepare-the-environment). The blog illustrates the original lab layout. Use these equivalents in this repository.

| Blog reference | In this clone |
| --- | --- |
| `automation/create-btrfs-worker.sh` | [Worker provisioning script](scripts/create-btrfs-worker.sh) |
| `automation/cloud-init/btrfs-worker.yaml` | [Worker cloud-init](cloud-init/m3db-btrfs-worker.yaml), rendered and passed to OKE by the wrapper |
| `new-worker-host-inspector.yaml` | [Manual inspection template](kubernetes/host-inspector.yaml). The automated deployment uses temporary read-only probes. |
| Local Windows kubectl and kubeconfig paths | Run `kubectl` with the context for your OKE cluster. |
| Manual disk preparation or `50-prepare-worker-btrfs-volume.sh` | When following the automated flow, cloud-init discovers and prepares the attached disk. Skip the manual formatting commands. |
| Numbered manifests under `btrfs/k8s/` | Use the [storage and M3DB deployment block](docs/deployment.md#check-storage-and-deploy-m3db). It renders the three local PVs with your workers' hostname labels before applying the manifests. |

## Repository Structure

```text
oke-btrfs-m3db/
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
    check-workers-and-render.sh
    create-btrfs-worker.sh
    prepare-btrfs-volume.sh
    render-local-pvs.sh
    run-load-stage.sh
    validate-btrfs.sh
    validate-m3db.sh
    validate-storage.sh
```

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
