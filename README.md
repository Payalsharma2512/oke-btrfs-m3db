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

## Deploy and validate

Start with the [deployment guide](docs/deployment.md) for fresh-clone setup, Codex instructions, worker provisioning, mount checks, and the M3DB write/query test.

Each of the three M3DB replicas runs on a dedicated worker with its own OCI Block Volume. Kubernetes binds each replica's claim to a local PV on that worker. Stateless writers send metrics to M3DB. M3Coordinator serves queries against the stored data.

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
