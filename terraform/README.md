# Provision the OKE control plane

Use this directory for a new Enhanced OKE cluster in an existing, OKE-ready VCN. The API endpoint is private. Supply an endpoint subnet and use a shell with a route to that subnet. Prepare worker and pod subnets, routes, security rules and pod IP capacity before creating workers. Use Oracle's Terraform/Resource Manager VCN and OKE package for a greenfield deployment. Select one cluster creation path. [Oracle networking and OKE stack](https://docs.oracle.com/en/learn/oke-clstr-trfm/index.html)

**New VCN.** In the linked Oracle guide, choose the Resource Manager ZIP for an IPv4 VCN-native cluster. Configure non-overlapping VCN, worker, endpoint and pod CIDRs, enable the VCN, pod subnet and cluster creation flags, and choose an Enhanced cluster. Keep the optional general-purpose pool only if you need capacity for controllers. Review gateway routes, DNS and security rules for API-to-kubelet, node-to-pod and pod-to-pod connectivity. Allow workers to reach OCI services, package repositories and container registries. Record the resulting OCIDs for the configuration example and proceed directly to worker deployment.

**Resource Manager in an existing VCN.** Create a stack from a ZIP containing `main.tf` and, once generated with Terraform init, the reviewed provider lockfile at its root. Select the region and compartment, enter the VCN OCID, endpoint subnet OCID, a supported Kubernetes version and cluster name. Run **Plan**, review the single cluster addition, then **Apply** when authorized. Copy the `cluster_id` output into the deployment configuration. The stack owns the cluster only.

**Terraform CLI.** From this directory, use an authenticated OCI provider profile. Copy `terraform.tfvars.example` to the ignored `terraform.tfvars` and replace the placeholders, or supply the variables interactively.

```bash
terraform init
terraform validate
terraform plan -out=cluster.tfplan
terraform apply cluster.tfplan
terraform output -raw cluster_id
```

Use the Console's **Access cluster** instructions to configure kubectl. The worker wrapper owns the node pools, attachments and volumes. Remove any dependent resources before retiring a dedicated stack. Review a destroy plan separately.
