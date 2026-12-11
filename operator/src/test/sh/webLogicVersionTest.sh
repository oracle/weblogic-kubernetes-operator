#!/usr/bin/env bash
# Copyright (c) 2026, Oracle and/or its affiliates.
# Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

. "${SCRIPTPATH}/utils.sh"

getWebLogicVersion() {
  echo "$lookupResult"
}

testSuccessfulIntrospectionLookupIsReused() {
  local weblogicVersion=
  local lookupResult=14.1.2.0.0
  resolveWebLogicVersion
  assertEquals "$lookupResult" "$weblogicVersion"

  lookupResult=10.3.6.0
  resolveWebLogicVersion
  assertEquals "14.1.2.0.0" "$weblogicVersion"
  checkWebLogicVersion "$weblogicVersion"
  assertEquals "version check uses the introspected version" 0 "$?"
  checkWebLogicVersion
  assertEquals "standalone version check reads its own installation" 1 "$?"
}

testUnknownIntrospectionVersionIsRetried() {
  local weblogicVersion=
  local lookupResult=9999.9999.9999.9999
  resolveWebLogicVersion
  assertEquals "$lookupResult" "$weblogicVersion"

  lookupResult=14.1.2.0.0
  resolveWebLogicVersion
  assertEquals "$lookupResult" "$weblogicVersion"
}

. "${SHUNIT2_PATH}"
