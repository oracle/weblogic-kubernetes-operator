#!/bin/bash
# Copyright (c) 2024, 2026, Oracle and/or its affiliates.
# Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

set -euo pipefail

script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
oci_property_file=${1:-$PWD/oci.props}
terraform_script_dir=${2:-$PWD}

prop() {
  awk -F= -v key="$1" '$1 == key {print substr($0, index($0, "=") + 1)}' "$oci_property_file"
}

clusterName=$(prop 'okeclustername')
compartment_ocid=$(prop 'compartment.ocid')
if [[ -z "$clusterName" || -z "$compartment_ocid" ]]; then
  echo "[ERROR] Missing okeclustername or compartment.ocid in $oci_property_file" >&2
  exit 1
fi

cd -- "$terraform_script_dir"
export PATH="$PWD/terraforminstall:$PATH"
terraform init -input=false

# State is the ownership record; never infer deletion targets from a shared subnet or CIDR.
state=$(terraform state pull)
cluster_ids=$(jq -r --arg name "$clusterName" '
  [.resources[]? | select(.type == "oci_containerengine_cluster" and .mode == "managed")
   | .instances[]?.attributes
   | if .name != $name then error("Terraform state belongs to a different cluster") else .id end]
  | unique | .[]' <<< "$state")
if [[ "$cluster_ids" == *$'\n'* ]]; then
  echo "[ERROR] Expected at most one cluster in Terraform state" >&2
  exit 1
fi
if [[ -n "$cluster_ids" ]]; then
  bash "$script_dir/oke_delete_lbs_by_cluster_tag.sh" "$cluster_ids" "$compartment_ocid"
fi

# A normal plan can refresh kubeconfig data for an already deleted cluster and block recovery.
terraform destroy -input=false -auto-approve -var-file="$PWD/${clusterName}.tfvars"
remaining=$(terraform state list)
if [[ -n "$remaining" ]]; then
  echo "[ERROR] Terraform state still contains resources: $remaining" >&2
  exit 1
fi
