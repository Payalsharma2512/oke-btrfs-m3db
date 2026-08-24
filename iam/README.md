# IAM Template

The validated reference flow uses the OCI CLI wrapper to create the Block Volume, create the OKE node pool, and attach the volume to the worker. In that model, the CLI principal running `scripts/create-btrfs-worker.sh` needs permissions to create node pools and volumes.

If you adapt the design so worker cloud-init creates or attaches the volume with Instance Principal authentication, create a dynamic group for the dedicated workers and apply least-privilege policies for your tenancy.

Template dynamic group rule:

```text
ALL {
  instance.compartment.id = '<compartment_ocid>',
  tag.poc.name.value = 'm3db-btrfs-oke'
}
```

Template policies:

```text
Allow dynamic-group <dynamic_group_name> to inspect instances in compartment <compartment_name>
Allow dynamic-group <dynamic_group_name> to use instance-family in compartment <compartment_name>
Allow dynamic-group <dynamic_group_name> to manage volume-family in compartment <compartment_name>
```

For the wrapper-driven flow, grant the human, CI user, or automation principal only the permissions needed to:

```text
inspect clusters
manage cluster-node-pools
manage volume-family
use subnets
use vnics
```

Adapt these templates to your tenancy, compartment model, tag namespace, and security standards. Do not paste real OCIDs into this repository.

