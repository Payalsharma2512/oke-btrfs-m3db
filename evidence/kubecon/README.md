# Historical KubeCon implementation

These records come from the lab runs used to develop the KubeCon example. The captures span several dates.

| Check | Observation and source |
| --- | --- |
| Btrfs storage | All three mount records show Btrfs with Zstandard level 3 and noatime. These are selected lines from the August 18 storage capture. [Worker mounts](worker-mounts.txt) |
| Placement and binding | The August 17 pre-recovery capture shows three Ready dbnode pods and three bound 100 GiB claims. The pod extract retains name, readiness, status and restart count. Host and address columns were omitted. [Dbnodes](dbnodes.txt) · [PVCs](claims.txt) |
| Writer scale | The original staged series used 4, 8, 16 and 24 writer nodes for 12, 24, 48 and 72 writers. On August 24 the observed writer distribution joined to the NodeClaims shows three writers on each of 24 E6 Flex nodes. Worker aliases replace addresses. [Stage record](scale72.json) · [Observed placement](scale72-placement.csv) |
| Application path | The August 24 run recorded zero writer errors and a successful proof query. [Capture excerpts](scale72-checks.txt) |
| Grafana | The KubeCon slide records the datasource configuration. The published dashboard screenshot shows the historical visualization. [KubeCon slide](grafana-demo-slide.png) The Grafana datasource queried M3Coordinator directly. [Original screenshot](https://blogs.oracle.com/cloud-infrastructure/wp-content/uploads/sites/83/2026/08/image-59.png) · [Oracle article and caption](https://blogs.oracle.com/cloud-infrastructure/deploying-replicated-m3db-on-oke-grafana) |
| Controlled recovery | After the rep2 volume was attached to a replacement worker and its local PV binding restored, the query for the earlier proof ID returned three samples of 123.45. The published recovery account describes the infrastructure operation. [Saved query response](recovered-query.json) · [Recovery account](https://blogs.oracle.com/cloud-infrastructure/deploying-replicated-m3db-on-oke-grafana) |

The August 24 placement record establishes the E6 Flex shape for that run. The procedure for replacing a worker was manual. The lab did not measure failover time or storage savings.
