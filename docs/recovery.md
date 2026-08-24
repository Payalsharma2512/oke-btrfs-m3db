# Recovery

The validated recovery workflow is manual by design. Do not automate destructive recovery steps until you have a runbook and approval model for your environment.

## Manual Workflow

1. Confirm the affected worker is unavailable.
2. Pause or scale down only the affected M3DB replica.
3. Confirm the OCI Block Volume used by that replica.
4. Detach the existing OCI Block Volume from the unavailable worker.
5. Attach the same volume to a replacement worker.
6. Run the Btrfs preparation script on the replacement worker.
7. Confirm the script reports `Existing Btrfs filesystem detected; preserving it.`
8. Confirm the filesystem UUID and label are the expected values.
9. Recreate the local PV object with the replacement worker node name.
10. Recreate or allow the PVC binding for the affected replica.
11. Resume or restart the affected M3DB replica.
12. Validate pod health, Btrfs mount health, and write/query behavior.

## Why Recreate the PV

Kubernetes local PV `spec.nodeAffinity` is immutable. Moving a recovered local PV to a replacement worker requires deleting and recreating the PV object with the same storage identity and a new `nodeAffinity` value.

Use `persistentVolumeReclaimPolicy: Retain` so deleting the PV object does not imply deleting the underlying OCI Block Volume or Btrfs filesystem.

