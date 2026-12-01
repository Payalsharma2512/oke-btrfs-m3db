# Working with the OKE storage example

The default target is an existing Enhanced OKE cluster with VCN-native pod networking. Work from the repository root in Bash. Use the checked-in CLI and Kubernetes workflow in [deployment](docs/deployment.md). A new cluster, Karpenter scale test, recovery drill or teardown is a separate operation with its own cost and impact.

| Operator request | Repository skill |
| --- | --- |
| Configure or deploy dedicated workers and M3DB | [Deploy](.agents/skills/oke-btrfs-deploy/SKILL.md) |
| Verify the installation or diagnose a failure | [Validate and troubleshoot](.agents/skills/oke-btrfs-validate/SKILL.md) |
| Replace a worker or retire a deployment | [Recover and clean up](.agents/skills/oke-btrfs-lifecycle/SKILL.md) |

Local file review, rendering and static tests can proceed immediately. For live work, use the operator's existing authentication and verify the target context against the configured cluster. Establish explicit authorization for the named target and changes before provisioning, installing operators, generating load, writing test data, replacing resources or deleting anything. Honor an approval already given for that scope. If only a review was requested, report the commands and expected effects.

Keep private inputs and rendered requests under ignored `.work/`. Keep credentials in their configured stores. Report results with logical replica names and redacted identifiers. Use [evidence](evidence/README.md) to distinguish historical observations, the December core run and a new run. Record a failed check as a failure.
