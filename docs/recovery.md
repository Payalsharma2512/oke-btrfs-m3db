# Recovery

The validated recovery workflow is manual by design. Do not automate destructive recovery steps until you have a runbook and approval model for your environment.

## Manual Workflow

1. Record the affected PV, claim, worker, volume OCID, filesystem UUID and a known proof series. Verify the other replicas and etcd have quorum. Confirm a restorable backup before changing bindings.
2. Coordinate the operator reconciliation pause and stop the affected replica. Fence the old worker and verify it cannot issue I/O before detaching. Preserve the operator and replica settings for restoration.
3. Confirm the OCI Block Volume used by that replica.
4. Detach the existing OCI Block Volume from the unavailable worker.
5. Attach the same volume to a replacement worker.
6. Use a recovery worker without fresh-disk formatting enabled. Inspect the attached device read-only and match its recorded Btrfs UUID and the OCI attachment before mounting. Stop on a blank disk, a mismatch or multiple candidates.
7. Mount the verified filesystem at the original replica path with the recorded mount options. Verify the existing data directory.
8. Confirm the filesystem UUID and label are the expected values.
9. Recreate the local PV object with the replacement worker node name.
10. Recreate or allow the PVC binding for the affected replica.
11. Resume or restart the affected M3DB replica.
12. Restore operator reconciliation and verify placement, all three Ready dbnodes and the retained filesystem UUID. Query the pre-replacement proof ID over its original time range, then run the fresh write/query check.

## Why Recreate the PV

Kubernetes local PV `spec.nodeAffinity` is immutable. Moving a recovered local PV to a replacement worker requires deleting and recreating the PV object with the same storage identity and a new `nodeAffinity` value.

Use `persistentVolumeReclaimPolicy: Retain` so deleting the PV object does not imply deleting the underlying OCI Block Volume or Btrfs filesystem.
