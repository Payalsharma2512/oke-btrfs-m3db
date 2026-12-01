# Operations and publication readiness

| Symptom | Inspect | Proceed when |
| --- | --- | --- |
| Worker never registers | Node pool work request, region/image/version, subnet routes, pod IP capacity and cloud-init output | The expected replica label selects exactly one Ready worker |
| Worker Ready, probe Pending or failing | On that worker inspect `journalctl -u prepare-btrfs-worker-volume.service`, `lsblk -f` and `findmnt -M /mnt/m3db-btrfs/rep0` (substitute replica) | The intended volume UUID is mounted as Btrfs and its data directory exists |
| PVC Pending | Describe the claim and PV. Compare claimRef, class, size, access mode and hostname label | Each replica binds its own retained local PV |
| No write/read-back | Check etcd rollout, operator logs, dbnode readiness, M3 placement and endpoints for the coordinator service | A fresh proof ID returns the written value |
| Writer pods Pending | Inspect scheduling events, Karpenter pool conditions, NodeClaims, OCI shape quotas and available pod IPs | Each anchor has its own writer node |
| Grafana empty | Inspect datasource service DNS, port 7201, live-writer logs and dashboard time range | A query for `grafana_m3db_btrfs_value` returns recent samples |

## Security and durability

### Deployment dependencies

| Component | Version or selection |
| --- | --- |
| Core operator and cluster | December core run used M3DB operator v0.14.0 on OKE v1.36.4. Choose an OKE-supported worker image compatible with the cluster and shape. |
| Workload images | The manifests select M3DB `latest`, etcd v3.3.10 and BusyBox 1.36. Record resolved image digests when reproducing a run. |
| Local tools | Linux Bash 4+, Python 3, OCI CLI and kubectl configured for the target. PyYAML 6.0.3 is needed by the offline tests. Worker preparation uses systemd, btrfs-progs and util-linux. |
| Optional workloads | Grafana 11.2.0 ships in the example. Choose a Helm chart for Karpenter Provider OCI compatible with the target Kubernetes version. |

Use a dedicated compartment and cluster for the example. The operator install needs cluster-level privileges. The optional manual host inspector mounts the host root with bidirectional propagation, host PID/network and privileged access. Restrict it to an authorized administrator, remove it after inspection, and use the temporary read-only deployment probes for routine checks. The original manual lab used mode 0777 on the data directory. That allowed any local process to write. The automation uses UID/GID 1000 and mode 0750 on data directories. Verify the image's runtime UID before changing permissions. Avoid recursive ownership changes on a recovered volume.

The worker prepares a blank whole disk and preserves existing Btrfs. Discovery can fall back to a single non-root disk of the expected size when an OCI disk ID link is unavailable. Use a fresh single-data-disk worker and verify the OCI attachment identity. For mixed-disk fleets, require stable device-to-volume identity before permitting formatting. A matching size alone cannot establish ownership.

The demo etcd StatefulSet lacks durable volume claims and uses plaintext peer/client URLs. The M3DB image uses a mutable latest tag. The example targets one configured availability domain, and a local PV pins each dbnode to its worker. Grafana uses ephemeral application storage, an internal service and a provisioned dashboard. Limit administrator access and keep Terraform state, local configuration and rendered request payloads private.

## Before wider publication

- Repeat installation from a clean clone in a second OCI environment, retain exact image digests and versions, and exercise the Terraform/ORM path, optional components, failed provisioning and cleanup.
- Pin reviewed images, review upstream maintenance and vulnerabilities, design durable etcd and test backups, restore, fencing and measured recovery objectives.
- Review TLS, authentication, network policies, least-privilege IAM/RBAC, pod security exceptions, audit logging and secret rotation. Validate quota, subnet sizing, storage growth, maintenance and cost limits.
- Confirm license and reuse rights for the blog figure, verify the release evidence and complete the intended Oracle channel's technical and editorial review. The repository is a community reference implementation.
