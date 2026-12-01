---
name: oke-btrfs-deploy
description: Prepare or deploy the three-worker M3DB and Btrfs example on an existing OKE cluster using the repository's OCI CLI scripts.
---

Run shell commands from the clone root. Follow [the deployment sequence](../../../docs/deployment.md) and the authorization boundaries in [AGENTS.md](../../../AGENTS.md).

1. Compare `.work/config.env` to [the example](../../../examples/config.example.env). If missing, create it from the example and identify the required target inputs. Inspect only trusted shell config before sourcing it. Keep authentication material outside the conversation. Check the configured shape, image, availability domain, both subnets, version and unique pool prefix. Keep the manifest namespace, mount base and storage size consistent.
2. Use the guide's cluster lookup, current context and readiness checks. Confirm the server belongs to that cluster and inspect the operator CRD, deployment and watch scope. Show the proposed changes: three single-worker pools with boot volumes, three 100 GiB data volumes, attachments, local PVs and a namespaced database. Include the operator install only if needed.
3. Once authorized, use the guide's pinned operator install, then `bash scripts/deploy-core.sh` for a fresh target. The wrapper invokes `scripts/create-btrfs-worker.sh` per replica. On a partial run, inventory pools and attachments by replica first. Resume only the missing verified step; an existing pool alone does not prove its disk is attached.
4. For three already provisioned workers with verified attachments, use `bash scripts/deploy-workload.sh` after confirming the target. The workflow checks each data directory via a transient read-only host mount before rendering the three local PVs. Report the binding, dbnode readiness and proof value.
5. If requested, use [writers and Grafana](../../../docs/writers-and-grafana.md) for optional Karpenter capacity, workload stages and visualization. Include requested stage, quota and retirement plan in the approval scope.
