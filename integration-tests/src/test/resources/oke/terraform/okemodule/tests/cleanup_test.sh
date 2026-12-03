#!/bin/bash
# Copyright (c) 2026, Oracle and/or its affiliates.
# Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

set -euo pipefail
scripts=$(cd -- "$(dirname -- "$0")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
export CALL_LOG="$test_dir/calls"
export FAIL_COMMAND="" STATE_NAME=test REMAINING="" NO_CLUSTER=""
printf 'okeclustername=test\ncompartment.ocid=ocid1.compartment.test\n' > "$test_dir/oci.props"

terraform() {
  echo "terraform $*" >> "$CALL_LOG"
  [[ "$FAIL_COMMAND" != "terraform $1" ]] || return 1
  case "$*" in
    "state pull")
      if [[ -n "$NO_CLUSTER" ]]; then
        echo '{"resources":[]}'
      else
        printf '{"resources":[{"mode":"managed","type":"oci_containerengine_cluster","instances":[{"attributes":{"id":"ocid1.cluster.test","name":"%s"}}]}]}\n' "$STATE_NAME"
      fi
      ;;
    "state list") printf '%s' "$REMAINING" ;;
  esac
}

oci() {
  echo "oci $*" >> "$CALL_LOG"
  [[ "$FAIL_COMMAND" != "oci $1 $3" ]] || return 1
  if [[ "$1 $2" == "network vcn" ]]; then
    echo '{"data":[{"id":"vcn"}]}'
    return
  elif [[ "$1 $2" == "network subnet" ]]; then
    echo '{"data":[{"id":"subnet"}]}'
    return
  fi
  if [[ "$3" == list ]]; then
    local items='[{"id":"owned","subnet-ids":["subnet"],"defined-tags":{"Oracle-Tags":{"CreatedBy":"ocid1.cluster.test"}}},{"id":"foreign","subnet-ids":["other"],"defined-tags":{"Oracle-Tags":{"CreatedBy":"ocid1.cluster.other"}}},{"id":"untagged","subnet-ids":["other"]}]'
    if [[ "$1" == lb ]]; then
      printf '{"data":%s}\n' "$items"
    else
      printf '{"data":{"items":%s}}\n' "$items"
    fi
  fi
}
export -f terraform oci

run_delete() {
  : > "$CALL_LOG"
  bash "$scripts/oke.delete.sh" "$test_dir/oci.props" "$test_dir" > "$test_dir/output" 2>&1
}

run_delete
grep -q 'oci lb load-balancer delete --load-balancer-id owned --force --wait-for-state SUCCEEDED' "$CALL_LOG"
grep -q 'oci nlb network-load-balancer delete --network-load-balancer-id owned --force --wait-for-state SUCCEEDED' "$CALL_LOG"
if grep -Eq 'foreign|untagged|terraform plan' "$CALL_LOG"; then exit 1; fi
[[ $(grep -n 'oci nlb.*delete' "$CALL_LOG" | cut -d: -f1) -lt $(grep -n 'terraform destroy' "$CALL_LOG" | cut -d: -f1) ]]

for FAIL_COMMAND in 'terraform init' 'terraform state' 'oci lb list' 'oci lb delete' 'oci nlb list' 'oci nlb delete'; do
  if run_delete; then
    echo "Expected failure: $FAIL_COMMAND" >&2
    exit 1
  fi
  if grep -q 'terraform destroy' "$CALL_LOG"; then exit 1; fi
done

FAIL_COMMAND='terraform destroy'
if run_delete; then exit 1; fi
FAIL_COMMAND=""
STATE_NAME=other
if run_delete; then exit 1; fi
if grep -q 'oci ' "$CALL_LOG"; then exit 1; fi
STATE_NAME="test"
REMAINING=module.c1.leftover
if run_delete; then exit 1; fi
REMAINING=""
NO_CLUSTER=true
run_delete
if grep -q 'oci ' "$CALL_LOG"; then exit 1; fi
grep -q 'terraform destroy' "$CALL_LOG"
if bash "$scripts/oke_delete_lbs_by_cluster_tag.sh" > "$test_dir/output" 2>&1; then exit 1; fi

repo=$(git -C "$scripts" rev-parse --show-toplevel)
printf 'terraform.installdir=/usr/bin\ntfvars.filename=test\nvcn.cidr.prefix=10.0\n' >> "$test_dir/oci.props"
for legacy in "$scripts/../okeint/oke.delete.sh" "$scripts/../okeintdev/oke.delete.sh" "$repo/kubernetes/samples/scripts/terraform/oke.delete.sh"; do
  : > "$CALL_LOG"
  bash "$legacy" "$test_dir/oci.props" "$test_dir" > "$test_dir/output" 2>&1
  grep -q 'oci lb load-balancer delete --load-balancer-id=owned --force --wait-for-state SUCCEEDED' "$CALL_LOG"
  if grep -Eq 'foreign|untagged|terraform plan' "$CALL_LOG"; then exit 1; fi
  for FAIL_COMMAND in 'oci lb list' 'oci lb delete' 'terraform destroy'; do
    if bash "$legacy" "$test_dir/oci.props" "$test_dir" > "$test_dir/output" 2>&1; then
      echo "Expected failure in $legacy: $FAIL_COMMAND" >&2
      exit 1
    fi
  done
  FAIL_COMMAND=""
done
echo "Cleanup tests passed."
