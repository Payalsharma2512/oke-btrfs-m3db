# Deploy M3DB with Btrfs on OKE

For a new cluster, begin with the [networking and OKE foundation](../terraform/README.md). After verifying the operator and target context, run `bash scripts/deploy-core.sh` for a fresh installation, or follow the individual steps below. The operator reconciles the M3DB custom resource and exposes the coordinator service. Check its endpoints before adding writers.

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
bash scripts/deploy-workload.sh
```

The check finds one Ready worker per replica label and mounts its expected data directory read-only in a temporary pod. Kubernetes waits for the directory to exist. The probe checks the filesystem type before the script renders PV affinity using each worker's hostname label. A successful deployment finishes with three Ready dbnodes, bound storage claims, and a successful write and query through M3Coordinator.

## Deploy with Codex

After preparing the environment, open the clone in Codex and ask it to run the deployment.

> Deploy the Btrfs example using docs/deployment.md and my .work/config.env. Confirm that the active Kubernetes context targets the configured OKE cluster. Check the operator prerequisite, provision rep0 through rep2, then run bash scripts/deploy-workload.sh. Report the worker and PV for each bound claim, the dbnode readiness, and the value read back from M3Coordinator. If a step fails, identify the replica and any resources already created before retrying. Leave the deployment running for inspection.

## Optional load test

Run a single stage first. Additional supported stages use 24, 48, or 72 writers.

```bash
./scripts/run-load-stage.sh 12 100
```

See [validation](validation.md) for worker checks and [cleanup](cleanup.md) for removing the POC.

## Map the blog walkthrough to this clone

The blog's worker wrapper is `scripts/create-btrfs-worker.sh` here. It renders `cloud-init/m3db-btrfs-worker.yaml` locally before sending it to OKE. Use `scripts/check-workers-and-render.sh` for the read-only mount probes and PV hostname rendering. The optional manual inspector is `kubernetes/host-inspector.yaml`. On automated workers, the systemd service owns disk preparation. The numbered manifests from the lab are grouped by component under `kubernetes/`.

Continue with [Karpenter writers and Grafana](writers-and-grafana.md) for the telemetry extension.
