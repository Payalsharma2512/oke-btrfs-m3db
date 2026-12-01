# Scale telemetry writers and query them in Grafana

Complete the core deployment and write/query check first. Run the examples from the clone in Bash. Karpenter launches billable workers. The core storage validation runs independently of this extension.

## Install Karpenter Provider OCI

On the Enhanced cluster, configure workload identity policies scoped to its OCID, the `karpenter` namespace and service account. Grant access to the worker image, instance and network resources in the appropriate compartments. Keep controller capacity available on regular managed workers. The provider publishes IAM policy examples and a Kubernetes compatibility matrix. [Karpenter Provider OCI](https://github.com/oracle/karpenter-provider-oci#installation)

Set `VCN_COMPARTMENT_ID` and `API_SERVER_IP` for your cluster. Select a compatible Helm chart version in `KPO_VERSION`; record it with the test result. For an existing installation, inspect its values, CRDs and controller health before adding the writer pool.

```bash
source .work/config.env
helm repo add karpenter-provider-oci https://oracle.github.io/karpenter-provider-oci/charts
helm repo update karpenter-provider-oci
helm install karpenter karpenter-provider-oci/karpenter \
  --version "${KPO_VERSION:?select a compatible chart}" -n karpenter --create-namespace \
  --set-string settings.clusterCompartmentId="$COMPARTMENT_ID" \
  --set-string settings.vcnCompartmentId="${VCN_COMPARTMENT_ID:?}" \
  --set-string settings.apiserverEndpoint="${API_SERVER_IP:?}" \
  --set settings.ociVcnIpNative=true
kubectl -n karpenter rollout status deployment/karpenter
kubectl get crd ocinodeclasses.oci.oraclecloud.com nodepools.karpenter.sh
sed -e "s/__NODE_IMAGE_ID__/$NODE_IMAGE_ID/g" \
    -e "s/__WORKER_SUBNET_ID__/$WORKER_SUBNET_ID/g" \
    -e "s/__POD_SUBNET_ID__/$POD_SUBNET_ID/g" \
    kubernetes/karpenter/writer-pool.yaml > .work/writer-pool.yaml
kubectl apply -f .work/writer-pool.yaml
kubectl describe nodepool btrfs-writer-e6-flex
```

Review E6 shape availability, image compatibility, VNIC limits, pod subnet addresses, pool limits and tenancy quotas. The writer template requests on-demand capacity. Coordinate any existing pool with the same name.

## Run one stage

The renderer creates one anchor per three writers. Anti-affinity places anchors on different hosts. Each group of three writers follows its anchor and selects the writer pool. Use 6, 12, 24, 48 or 72. The baseline in the historical lab had a different placement.

```bash
bash scripts/render-writers.sh 12 > .work/writers.yaml
kubectl apply -f .work/writers.yaml
kubectl -n m3db-btrfs rollout status deployment -l workload=btrfs-scale --timeout=30m
kubectl -n m3db-btrfs get pods -l app=btrfs-scale-writer \
  -o 'custom-columns=NODE:.spec.nodeName' --no-headers | sort | uniq -c
kubectl get nodes -l karpenter.sh/nodepool=btrfs-writer-e6-flex
kubectl -n m3db-btrfs logs -l app=btrfs-scale-writer --prefix --tail=5
bash scripts/validate-m3db.sh
```

Expect three **Ready** writers per assigned worker. Check the writer logs for successful samples and query `btrfs_scale_writer_value` in Grafana. The proof Job separately verifies its own sample. Stop the current stage with `kubectl delete -f .work/writers.yaml` before rendering another stage. This avoids immutable selector conflicts and leaves the dedicated storage workers in place. The separate `scripts/run-load-stage.sh` runs a finite direct-dbnode Job with no Karpenter placement guarantee.

## View the demo dashboard

Create a Kubernetes Secret named `grafana-admin` with key `password` in `m3db-btrfs` through your approved secret manager. For a local test, the following reads a password without echoing it or passing it on a process command line.

```bash
read -rsp 'Grafana admin password: ' grafana_password && printf '\n'
printf '%s' "$grafana_password" | kubectl -n m3db-btrfs create secret generic grafana-admin --from-file=password=/dev/stdin
unset grafana_password
kubectl apply -f kubernetes/grafana/grafana.yaml
kubectl -n m3db-btrfs rollout status deploy/grafana-m3db
kubectl -n m3db-btrfs port-forward svc/grafana-m3db 3000:3000
```

Open `http://127.0.0.1:3000`, sign in as `admin` and select **M3DB Btrfs Live Data**. A small live writer supplies the app, API and queue series. The Prometheus datasource queries M3Coordinator on port 7201. The scale panel needs an active or recent writer stage. Choose a time window covering your writes.

## Stop the extension

Stop the rendered writer stage, delete the Grafana manifest and delete the dedicated Grafana secret. Review NodeClaims and OCI instances as empty writer nodes consolidate. Remove the writer pool and OCINodeClass using the saved pool manifest after workloads have drained. Uninstall the controller only if this dedicated installation has no remaining NodeClaims. Confirm instance and boot Volume retirement in OCI before removing IAM or the network.
