# December 1, 2026 · Fresh core deployment

The existing-cluster CLI workflow ran on a fresh OKE v1.36.4 cluster in Ashburn with M3DB operator v0.14.0. The deployment record reports three dedicated workers and Block Volumes.

The excerpt preserves selected lines from the original deployment log in their recorded order. It includes a successful mount probe for each worker, all three Ready dbnode names, the matching PV/PVC rows and a range query for the new proof series. M3Coordinator returned 123.45. Private cluster inputs, endpoint addresses and kubeconfig were excluded. [Original log excerpt](deployment-excerpt.txt) · [Run summary at the published revision](https://github.com/Payalsharma2512/oke-btrfs-m3db/blob/23219fa5f68c39e0eb29551bc81ef4f26429f007/README.md#live-test-result)

This run covered initial deployment and read-back. Karpenter scale stages, Grafana, controlled recovery, the repository cleanup script and the optional Terraform foundation were outside its scope. The recorded result predates the current agent skills and local packaging changes.
