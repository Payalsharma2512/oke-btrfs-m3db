terraform {
  required_version = ">= 1.5, < 2.0"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 7.0"
    }
  }
}

provider "oci" {
  region = var.region
}

variable "region" { type = string }
variable "compartment_ocid" { type = string }
variable "vcn_id" { type = string }
variable "endpoint_subnet_id" { type = string }
variable "kubernetes_version" { type = string }
variable "cluster_name" {
  type    = string
  default = "m3db-btrfs"
}

resource "oci_containerengine_cluster" "m3db" {
  compartment_id     = var.compartment_ocid
  kubernetes_version = var.kubernetes_version
  name               = var.cluster_name
  vcn_id             = var.vcn_id
  type               = "ENHANCED_CLUSTER"

  cluster_pod_network_options {
    cni_type = "OCI_VCN_IP_NATIVE"
  }

  endpoint_config {
    subnet_id            = var.endpoint_subnet_id
    is_public_ip_enabled = false
  }
}

output "cluster_id" {
  value = oci_containerengine_cluster.m3db.id
}
