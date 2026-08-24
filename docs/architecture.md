# Architecture

This POC uses one dedicated OKE worker and one OCI Block Volume per M3DB replica:

```text
metric writers
  -> M3Coordinator
  -> M3DB dbnodes
  -> PVC
  -> local PersistentVolume
  -> Btrfs mount on the worker
  -> OCI Block Volume
```

The storage path is intentionally explicit. Kubernetes does not dynamically provision the Btrfs filesystem. Instead:

1. The OCI CLI wrapper creates or reuses a Block Volume.
2. The wrapper creates a dedicated OKE node pool for one replica.
3. The wrapper attaches that exact volume to the worker.
4. Cloud-init installs a systemd unit on the worker.
5. The systemd unit discovers the attached disk without assuming a device name.
6. The unit formats only a blank disk, preserves existing Btrfs, and fails on any other signature.
7. Kubernetes local PVs bind M3DB PVCs to the mounted Btrfs data directories.

The Local PV uses `kubernetes.io/no-provisioner` and `WaitForFirstConsumer`. Each PV has `nodeAffinity` for the worker hosting that replica's Btrfs mount.

This is a POC reference implementation, not a turnkey production architecture.

