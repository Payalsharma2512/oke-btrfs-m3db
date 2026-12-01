---
name: oke-btrfs-lifecycle
description: Guide a controlled single-worker replacement or scoped cleanup of the OKE M3DB demo while preserving retained volumes and recording the affected resources.
---

Determine whether the request is for inspection, recovery or retirement. Default to a read-only inventory until the target and intended mutation are authorized under [AGENTS.md](../../../AGENTS.md).

**Recover one worker.** Follow [controlled recovery](../../../docs/recovery.md). Map the replica's PVC and local PV to its worker, attached volume and filesystem UUID. Capture the original proof ID/time range and verify the remaining dbnodes and etcd quorum. Present the fencing, operator reconciliation, backup and retained-volume plan. Stop if the old worker can still write or the UUID is unknown. After authorization, follow the runbook to move the same volume, verify its existing filesystem and data, then rebind the PV to the replacement hostname. Never invoke fresh-disk formatting during recovery. Verify both the old series and a fresh authorized write.

**Retire a deployment.** Source the trusted target configuration and run `bash scripts/cleanup.sh` for the Kubernetes preview. Inspect any optional Grafana resources, writer stages, NodeClaims, PVCs and OCI attachments separately. Show the namespace, labeled Kubernetes objects, ownership and retention decision for each volume. After approval for the selected scope, use [cleanup](../../../docs/cleanup.md) and the optional extension shutdown sequence. Namespace deletion and OCI volume deletion require explicit inclusion. Check for unbound retained PVs, surviving volumes and running or terminating worker pools. Report remaining resources and possible costs.
