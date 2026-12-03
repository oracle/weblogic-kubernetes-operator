# Copyright (c) 2024, 2026, Oracle and/or its affiliates.
# Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl

#Terraform and provider version to use
terraform {
  required_providers {
    oci = {
      source = "oracle/oci"
      version = ">= 7.30.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = ">= 3.0.1"
    }
  }
  required_version = ">= 1.3.0"
}

