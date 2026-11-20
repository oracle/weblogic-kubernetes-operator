<!--
Copyright (c) 2026, Oracle and/or its affiliates.
Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.
-->

# OKE provisioning and cleanup

New workers and bastions must start with IMDSv1 disabled. Managed OKE workers
use `node_metadata.areLegacyImdsEndpointsDisabled = "true"`; compute instances
use `instance_options.are_legacy_imds_endpoints_disabled = true`.
The two settings are not interchangeable.

The OKE module is pinned to 5.4.2, the first release exposing the bastion and
operator IMDS controls. It requires Terraform >= 1.3, OCI provider >= 7.30,
and Helm provider >= 3.0.1. Review the plan before applying this module upgrade
to an existing deployment. Updating node-pool metadata affects new workers;
existing workers need replacement or separate instance remediation.

## Delete a deployment

Run with Bash and the original properties, tfvars, and Terraform state:

```sh
bash oke.delete.sh /path/to/oci.prop /path/to/terraform
```

The script reads the cluster OCID from Terraform state, deletes classic and
network load balancers whose `Oracle-Tags.CreatedBy` exactly matches that OCID,
waits for deletion, and destroys the remaining Terraform resources. A failed
list, delete, destroy, or nonempty final state fails the script. OCI CLI
authentication follows the standard environment/configuration, including
`OCI_CLI_AUTH=instance_principal`.

Preserve the working directory after failures, including state, its backup,
tfvars, provider lock file, and the original configuration. State and tfvars
can contain secrets; do not publish them as unrestricted Jenkins artifacts.
Fix the reported error and rerun against the same state. Do not delete state
or start another cluster over a failed deployment.

For an orphan load balancer after the cluster has already been removed from
state, first verify its owner OCID and compartment, then run:

```sh
bash oke_delete_lbs_by_cluster_tag.sh <cluster-ocid> <compartment-ocid>
```

Shared subnet membership, CIDR matches, cluster names, and resource age are
not sufficient ownership evidence. Resources without the cluster ownership
tag need separate investigation. This repository uses local Terraform state;
it does not create or delete OCI Resource Manager stack records.

## Local checks

```sh
bash tests/cleanup_test.sh
shellcheck oke.delete.sh oke_delete_lbs_by_cluster_tag.sh tests/cleanup_test.sh
terraform init -backend=false
terraform validate
```

The shell tests mock OCI and Terraform; they do not access or delete cloud resources.
