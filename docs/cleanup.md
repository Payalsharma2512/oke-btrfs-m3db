# Cleanup

Cleanup must be scoped to resources created by this POC.

The cleanup script removes Kubernetes resources labeled:

```text
app.kubernetes.io/name=m3db-btrfs-oke-poc
```

It does not delete:

- the OKE cluster
- unrelated node pools
- unrelated Block Volumes
- unrelated namespaces
- unrelated Kubernetes resources

Preview:

```bash
./scripts/cleanup.sh
```

Apply Kubernetes cleanup:

```bash
APPLY_CLEANUP=true ./scripts/cleanup.sh
```

The namespace is left in place by default. Delete it only if it is dedicated to this POC:

```bash
APPLY_CLEANUP=true DELETE_POC_NAMESPACE=true ./scripts/cleanup.sh
```

OCI node pool and Block Volume deletion is intentionally left as a listed/manual step. Review the displayed candidate resources before deletion.

Stop the optional writer deployments and Grafana first using the [extension cleanup](writers-and-grafana.md#stop-the-extension). Source your configuration before previewing OCI candidates. Confirm retained PVCs, data volumes, worker boot volumes and attachments in OCI. For a dedicated Terraform foundation, review its retirement plan only after dependent resources are gone.
