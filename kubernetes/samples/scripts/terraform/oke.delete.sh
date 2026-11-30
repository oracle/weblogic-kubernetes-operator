#!/bin/bash
# Copyright (c) 2020, 2026, Oracle and/or its affiliates.
# Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.
#
# This script deletes provisioned OKE Kubernetes cluster using terraform (https://www.terraform.io/)
#

set -o errexit
set -o pipefail

prop() {
  grep "${1}" ${oci_property_file}| grep -v "#" | cut -d'=' -f2
}

cleanupLB() {
  local vcns vcn_id subnets subnet_ids lbs lb_ids lb_id
  vcns=$(oci network vcn list --compartment-id "$compartment_ocid" --display-name="${clusterName}_vcn" --all)
  vcn_id=$(jq -r '.data | if length > 1 then error("Ambiguous cluster VCN") else .[0].id // empty end' <<< "$vcns")
  [[ -n "$vcn_id" ]] || return 0
  subnets=$(oci network subnet list --vcn-id="$vcn_id" --display-name="${clusterName}-LB-${1}" --compartment-id "$compartment_ocid" --all)
  subnet_ids=$(jq '[.data[].id]' <<< "$subnets")
  lbs=$(oci lb load-balancer list --compartment-id "$compartment_ocid" --all)
  lb_ids=$(jq -r --argjson subnets "$subnet_ids" '
    .data[] | select(any(."subnet-ids"[]; . as $id | $subnets | index($id))) | .id' <<< "$lbs")
  while IFS= read -r lb_id; do
    [[ -z "$lb_id" ]] && continue
    oci lb load-balancer delete --load-balancer-id="$lb_id" --force --wait-for-state SUCCEEDED
  done <<< "$lb_ids"
}

deleteOKE() {
  cd ${terraform_script_dir}
  terraform init -var-file=${terraform_script_dir}/${tfvars_filename}.tfvars
  terraform destroy -auto-approve -var-file=${terraform_script_dir}/${tfvars_filename}.tfvars
}

#MAIN
oci_property_file=${1:-$PWD/oci.props}
terraform_script_dir=${2:-$PWD}
clusterName=$(prop 'okeclustername')
compartment_ocid=$(prop 'compartment.ocid')
vcn_cidr_prefix=$(prop 'vcn.cidr.prefix')
terraform_installdir=$(prop 'terraform.installdir')
tfvars_filename=$(prop 'tfvars.filename')
export KUBECONFIG=${terraform_script_dir}/${clusterName}_kubeconfig
export PATH=${terraform_installdir}:$PATH
echo 'Deleting cluster'
#check and cleanup any left over running Load Balancers
cleanupLB Subnet01
cleanupLB Subnet02
deleteOKE
