# Btrfs-backed storage for M3DB on Oracle Kubernetes Engine

A telemetry platform needs to keep ingesting measurements as writers scale out. Its database also needs a predictable home for each replica's data when a worker is replaced. This KubeCon example puts each M3DB dbnode on a dedicated OKE worker with its own OCI Block Volume. Stateless writers can scale separately, and Grafana reads the resulting series through M3Coordinator.

Time-series ingestion repeatedly writes timestamped measurements. Btrfs gives the storage operator control over transparent compression on that write path and a filesystem UUID to verify when a disk moves to another worker. M3DB supplied a realistic validation workload: the test writes a uniquely tagged sample through M3Coordinator, then queries for that same sample and value.

[Quick start](#quick-start) · [Deployment guide](docs/deployment.md) · [Recorded results](evidence/README.md) · [Recovery](docs/recovery.md)

## Oracle technical articles

- [Part 1 · Building Btrfs-backed storage on OKE](https://blogs.oracle.com/cloud-infrastructure/btrfs-storage-on-oke-manual-automation)
- [Part 2 · Deploying replicated M3DB with Grafana observability](https://blogs.oracle.com/cloud-infrastructure/deploying-replicated-m3db-on-oke-grafana)

## Architecture

![Three M3DB dbnode pods, each using Btrfs on its own worker and OCI Block Volume](docs/m3db-storage-path.png)

The figure follows the persistent data path for each of the three dbnode pods. The diagram below adds the operator, metadata service and optional telemetry clients.

![M3DB on OKE architecture showing writers and Grafana using M3Coordinator, and three dbnodes with dedicated Btrfs-backed OCI Block Volumes](docs/m3db-oke-architecture.png)

Each dbnode runs on a dedicated worker. The validation covered controlled replacement of one worker; automated failover and availability targets remain untested. Each claim names a specific retained PV. Its hostname affinity directs Kubernetes to the worker where the filesystem is mounted. The example uses a single configured availability domain. M3Coordinator exposes the Prometheus-compatible API used by Grafana; the dashboard needs no separate Prometheus server.

<details>
<summary>See how one OCI volume becomes an M3DB data directory</summary>

![Blog figure showing volume attachment, worker disk checks, Btrfs mount and local PV](docs/btrfs-storage-architecture.png)

The provisioning wrapper attaches the data volume. Cloud-init preserves OKE bootstrap and installs a systemd service that discovers the disk, checks its signatures, mounts Btrfs with `compress=zstd:3,noatime`, and prepares the data directory. Kubernetes consumes that directory through a local PV. [Storage architecture](docs/architecture.md)

</details>

## Quick start

**Prerequisites.** Use Bash on Linux, Git, Python 3, authenticated OCI CLI and kubectl, a compatible Btrfs-capable OKE worker image, an Enhanced VCN-native cluster, and connectivity to the Kubernetes API, OCI services, package and image registries. Reserve quota for three dedicated workers and three 100 GiB data volumes plus boot volumes. Karpenter, its IAM policies and Helm are needed only for the scale demo. [IAM prerequisites](iam/README.md)

1. **Select the cluster.** The tested workflow starts with an existing Enhanced OKE cluster and VCN-native pod networking. If you need a new environment, provision the network and control plane separately before continuing. [Optional foundation](terraform/README.md)
2. **Configure the clone.** Run the block below. Edit the copied file with your region, compartment, cluster, subnets, availability domain, Kubernetes version, image and a unique pool prefix. Select the target kubeconfig.
3. **Install or verify the operator.** On a fresh cluster, install the pinned operator using the deployment guide. A compatible operator must watch `m3db-btrfs`. [Operator installation](docs/deployment.md#m3db-operator-prerequisite)
4. **Deploy on fresh workers.** Run `bash scripts/deploy-core.sh` from the clone. It checks the configured cluster against the Kubernetes server, creates the dedicated workers and attachments, probes each Btrfs path, renders the local PVs, deploys etcd and the M3DB custom resource, and runs storage and query checks. If provisioning stops partway, inspect the existing resources and resume the individual steps in the guide. The wrapper refuses duplicate pool names.

```bash
git clone https://github.com/Payalsharma2512/oke-btrfs-m3db.git
cd oke-btrfs-m3db
mkdir -p .work
cp examples/config.example.env .work/config.env
```

## Deploy with Codex

Open the clone in Codex. Repository instructions route deployment, diagnosis and lifecycle requests to skills under `.agents/skills/`. For a first run, ask:

> Use $oke-btrfs-deploy to check my configuration for an existing OKE cluster. Show me the target, the workers and volumes you would create, and the validation steps. Wait for my approval before deployment.

For an existing installation, ask `$oke-btrfs-validate` to inspect storage bindings and read the last proof, or `$oke-btrfs-lifecycle` to preview recovery or cleanup. [Repository instructions](AGENTS.md)

## Manual and automated preparation

| Approach | What the operator does | When to use it |
| --- | --- | --- |
| Manual | Identify the attached volume and boot disk, inspect partitions, mounts and signatures, prepare a confirmed blank data disk, record its UUID, and verify the Btrfs mount and data-directory ownership. | Learning the storage path on a disposable dedicated worker. |
| Automated | Supply the target configuration. The CLI wrapper creates or reuses a matching volume, creates the worker pool and attaches the disk. The worker service prepares the filesystem, and a read-only probe checks the path before PV creation. | Repeatable deployments on fresh dedicated workers with one data disk each. |
| Recovery | Fence the old writer, attach the retained volume, verify the **existing** filesystem UUID and remount it before rebinding the PV. | Controlled replacement of a single failed worker. |

## Run and verify the telemetry demo

| Step | What to run or inspect | Expected result |
| --- | --- | --- |
| Core storage | `bash scripts/validate-storage.sh` and the worker mount checks | Three 100 GiB claims bound to the corresponding local PVs. Each worker mount reports Btrfs. |
| Database | `bash scripts/validate-m3db.sh` | etcd rolls out, three dbnodes become Ready, and a fresh proof series returns the written value. |
| Writers | Install Karpenter Provider OCI, apply the configured writer pool and render one stage | The continuous writers target M3Coordinator; three share each anchor's worker. |
| Dashboard | Apply the Grafana datasource, dashboard and demo writer, then forward the internal service | Grafana displays recent measurements through M3Coordinator on port 7201. |

The historical scale run placed **72 writers on 24 Karpenter-managed E6 Flex workers**. The controlled replacement recovered rep2 and read samples written before replacement. A separate December 1 core deployment on OKE v1.36.4 returned **123.45** from the test query. These observations establish storage placement and application behavior. Compression savings, comparative performance and recovery time objectives remain unmeasured. [Writer and Grafana walkthrough](docs/writers-and-grafana.md) · [Validation records](evidence/README.md)

## Recovery, limitations and cleanup

For a single failed worker, record its volume identity and an existing proof series, fence the worker, move its volume, verify the Btrfs UUID and update local PV affinity before restarting the replica. Check both the pre-existing series and a new write. [Controlled recovery procedure](docs/recovery.md)

The demo uses a mutable M3DB image tag, an older etcd release with ephemeral data, and worker-local PV affinity. Backup/restore, TLS, least-privilege review, upgrades, availability-domain failure and automated replacement require further work. [Troubleshooting and readiness](docs/operations.md)

Stop any continuous writer stage and Grafana first. Preview core cleanup with `bash scripts/cleanup.sh`. After checking the target, use `APPLY_CLEANUP=true bash scripts/cleanup.sh` for the labeled Kubernetes resources. Review retained data and OCI attachments before retiring volumes, pools or a dedicated foundation stack. [Cleanup guide](docs/cleanup.md)

## Repository guide

| Directory | Contents |
| --- | --- |
| `AGENTS.md`, `.agents/skills/` | Guided deployment, verification, recovery and cleanup |
| `terraform/`, `examples/`, `iam/` | Optional OKE control-plane stack, environment settings and permissions |
| `cloud-init/`, `scripts/` | Worker bootstrap, provisioning, deployment, validation and cleanup |
| `kubernetes/` | Storage, M3DB, finite test Jobs, Karpenter writer pool and Grafana |
| `docs/`, `evidence/` | Operator guides, blog architecture figure and historical records |
| `.github/workflows/` | Offline manifest and shell checks plus Terraform provider validation |

## Local credential and secret scanning

Install [Gitleaks 8.30.1](https://github.com/gitleaks/gitleaks/releases/tag/v8.30.1), verify the release archive checksum, and put it on `PATH`. Use Bash (Git Bash on Windows) to run `git config --local core.hooksPath .githooks` from this checkout. If you have another hook configured, chain `bash scripts/security/scan.sh staged` into it instead. GitHub Actions checks new commits on pull requests and pushes.

Run `bash scripts/security/scan.sh staged` to check what is ready to commit or `bash scripts/security/scan.sh files` for a local file scan. The scanner reports status without printing matched text. When it blocks a commit, inspect the staged changes privately and move real credentials to your approved credential store. Keep generated diagnostics and credential-bearing files local and sanitize evidence before sharing it.

For workloads, use OCI instance principals when supported by the deployment. For operator-run OCI CLI commands, keep the OCI CLI profile, signing key and any kubeconfig outside the checkout. Point `key_file` at the protected local key and use restricted filesystem permissions. Populate `terraform/terraform.tfvars.example` only in an ignored local copy. OCI resource IDs, access endpoints and current credentials belong in environment-specific files.
