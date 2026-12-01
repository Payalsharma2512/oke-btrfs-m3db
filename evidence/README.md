# Validation records

| Capture | Scope | Evidence |
| --- | --- | --- |
| Historical KubeCon implementation | Worker mounts, local storage bindings, three dbnodes, staged ingestion, dashboard visualization and controlled replacement of rep2 | [Historical records and sources](kubecon/README.md) |
| December 1, 2026 fresh deployment | Operator and worker installation, three mount probes, PV/PVC binding, dbnode readiness and a write/read-back through M3Coordinator | [Fresh core deployment](2026-12-01-core/README.md) |

The mount options show compression was enabled. Storage savings and comparative performance would require separate measurements. A recorded result belongs to the code, configuration and scope of that run.
