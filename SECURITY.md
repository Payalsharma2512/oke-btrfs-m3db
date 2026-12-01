# Security

For a suspected vulnerability, use GitHub's private vulnerability reporting option if the repository has enabled it. Otherwise contact the repository maintainer privately to arrange secure transfer. Keep credentials, kubeconfigs, private endpoints, cloud identifiers and raw cluster dumps out of public issues. For a credential exposure, revoke or rotate the credential through its issuing service.

The OCI CLI identity provisions workers and attaches data disks. Kubernetes permissions cover the operator, local PVs and temporary read-only host probes. The manual inspector has privileged access to the host root. Reserve it for authorized diagnostics and remove it afterward. Read [IAM requirements](iam/README.md) and [operational limits](docs/operations.md) before deploying.

A recovered disk must match its recorded filesystem UUID. Keep backups independent of the worker. Review disk identity, TLS, authentication, image provenance, etcd persistence and recovery testing before use with production data.
