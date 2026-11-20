#!/bin/bash
# Copyright (c) 2026, Oracle and/or its affiliates.
# Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

set -euo pipefail

TARGET_CLUSTER_OCID="${1:-}"
COMPARTMENT_OCID="${2:-}"
if [[ "$TARGET_CLUSTER_OCID" != ocid1.cluster.* || "$COMPARTMENT_OCID" != ocid1.compartment.* ]]; then
  echo "[ERROR] Usage: $0 <cluster-ocid> <compartment-ocid>" >&2
  exit 1
fi

# OCI emits JSON arrays even with --raw-output; decode IDs before passing them to delete.
for service in lb nlb; do
  if [[ "$service" == lb ]]; then
    resource=load-balancer
    id_option=--load-balancer-id
    items='.data'
  else
    resource=network-load-balancer
    id_option=--network-load-balancer-id
    items='.data.items'
  fi
  response=$(oci "$service" "$resource" list --compartment-id "$COMPARTMENT_OCID" --all)
  ids=$(jq -r --arg cluster "$TARGET_CLUSTER_OCID" "
    $items // [] | .[]
    | select(.\"defined-tags\".\"Oracle-Tags\".\"CreatedBy\" == \$cluster)
    | .id" <<< "$response")
  while IFS= read -r id; do
    [[ -z "$id" ]] && continue
    echo "[INFO] Deleting $resource $id for $TARGET_CLUSTER_OCID"
    oci "$service" "$resource" delete "$id_option" "$id" --force \
      --wait-for-state SUCCEEDED --max-wait-seconds 1200
  done <<< "$ids"
done
