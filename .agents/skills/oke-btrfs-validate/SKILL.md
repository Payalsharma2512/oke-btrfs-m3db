---
name: oke-btrfs-validate
description: Verify worker storage, claim bindings and M3DB queries or diagnose Pending pods, empty Grafana panels and failed writer placement in this OKE example.
---

Use [AGENTS.md](../../../AGENTS.md) for scope and [operations](../../../docs/operations.md) for symptom-specific checks.

- For an offline review, run `python3 scripts/check-manifests.py` with PyYAML installed and `bash -n` on each shell entry point. This exercises rendering without accessing a cluster.
- For read-only cluster validation, verify the context, run `bash scripts/validate-storage.sh`, inspect `kubectl -n m3db-btrfs get pods,pvc -o wide`, and inspect the three PVs' hostname affinity. For a Pending claim, compare its name, class and requested size to its reserved PV and the worker's hostname label.
- On each authorized worker, run `sudo bash scripts/validate-btrfs.sh rep0` with the corresponding replica argument. Compare the actual mount options and filesystem UUID to the recorded volume identity. A Ready node alone does not establish mount readiness.
- Read existing proof output with `kubectl -n m3db-btrfs logs job/m3db-query-proof`. A fresh `bash scripts/validate-m3db.sh` replaces the proof Job and writes a sample. Run it only with that scope authorized. Report the proof ID and actual returned value.
- For writer placement, group Ready writer pods by host and check their NodeClaims. For Grafana, inspect the service endpoints, datasource on port 7201, writer logs and dashboard time range. A finite direct-dbnode Job cannot establish Karpenter placement or coordinator write behavior.
- For failures, identify the first failing layer, observed state and next inspection. Keep new run results separate from [archived evidence](../../../evidence/README.md).
