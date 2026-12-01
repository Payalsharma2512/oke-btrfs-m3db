# Validation

## Kubernetes Storage

```bash
./scripts/validate-storage.sh
```

Checks:

- Kubernetes API connectivity
- StorageClass exists
- POC PVs are visible
- PVCs are bound

## Btrfs Worker Mounts

Run `validate-btrfs.sh` on each worker, or through your approved remote execution method:

```bash
# On the rep0 worker (use rep1 or rep2 on the corresponding worker)
sudo MOUNT_BASE=/mnt/m3db-btrfs ./scripts/validate-btrfs.sh rep0
```

Checks:

- mount exists
- filesystem type is Btrfs
- `compress=zstd:3` is active
- `noatime` is active
- `btrfs filesystem show` succeeds
- `btrfs filesystem usage` succeeds

## M3DB

```bash
./scripts/validate-m3db.sh
```

Checks:

- `M3DBCluster` exists
- etcd rolls out
- dbnode pods become Ready
- query-proof job can write through M3Coordinator and query the metric back

## Reboot Persistence

After rebooting a disposable worker, confirm:

```bash
kubectl get nodes -l workload=m3db-btrfs,storage-test=btrfs-oci-block-volume -o wide
findmnt /mnt/m3db-btrfs/<replica>
df -Th /mnt/m3db-btrfs/<replica>
btrfs filesystem show /mnt/m3db-btrfs/<replica>
grep /mnt/m3db-btrfs/<replica> /etc/fstab
grep "Existing Btrfs filesystem detected" /var/log/prepare-btrfs-worker-volume.log
```

Expected result: the node returns Ready, the mount is automatic, the UUID is unchanged, Btrfs is preserved, and mount options still include `compress=zstd:3` and `noatime`.

