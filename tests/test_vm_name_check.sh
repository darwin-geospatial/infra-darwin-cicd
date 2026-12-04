#!/bin/bash
set -uo pipefail
# -------------------------------------------------------------------
# Unit tests for utils/vm_name_check.sh (pure logic only — no gcloud).
# Verifies GCE instance-name validation: 63-char limit + RFC1035.
# Includes a regression case for the 2026-06 incident where a
# multi-area suffix overflowed the limit and the zone-fallback loop
# mis-reported it as GPU capacity exhaustion.
#
# Usage: bash tests/test_vm_name_check.sh [CICD_ROOT]
# -------------------------------------------------------------------

CICD_ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
# shellcheck disable=SC1091
source "${CICD_ROOT}/utils/vm_name_check.sh"

PASS=0
FAIL=0

# rc_is NAME EXPECT_RC MESSAGE   (EXPECT_RC: 0=valid, 1=invalid)
rc_is() {
  vm_name_check "$1" 2>/dev/null
  local rc=$?
  if [ "$rc" -eq "$2" ]; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
    echo "  FAIL: $3 (name='$1' expected rc=$2, got rc=$rc)"
  fi
}

# --- valid names ---
rc_is "ml-prithvi-finetuning-prithvi-20260601-043450" 0 "real historical VM name"
rc_is "a" 0 "single letter"
rc_is "vm1" 0 "letters + digit"
NAME_63="$(printf 'a%.0s' $(seq 1 63))"
rc_is "$NAME_63" 0 "exactly 63 chars"

# --- length regression: the 2026-06 four-park incident shape ---
# 4 areas concatenated into one suffix + timestamp blows past 63 chars.
rc_is "ml-prithvi-predict-aracena-geres-ordesa-quercy-2025-20260603-120000" 1 \
  "REGRESSION: 4-park suffix overflow (68 chars) must be invalid, not 'no capacity'"
NAME_64="$(printf 'a%.0s' $(seq 1 64))"
rc_is "$NAME_64" 1 "64 chars rejected"

# --- RFC1035 violations ---
rc_is "" 1 "empty name rejected"
rc_is "9vm" 1 "leading digit rejected"
rc_is "-vm" 1 "leading hyphen rejected"
rc_is "vm-" 1 "trailing hyphen rejected"
rc_is "VM-upper" 1 "uppercase rejected"
rc_is "vm_underscore" 1 "underscore rejected"
rc_is "vm.dot" 1 "dot rejected"

# --- vm_name_error returns "" for valid, reason for invalid ---
ERR_VALID="$(vm_name_error "ok-name")"
if [ -z "$ERR_VALID" ]; then PASS=$((PASS + 1)); else
  FAIL=$((FAIL + 1)); echo "  FAIL: vm_name_error empty for valid name (got '$ERR_VALID')"
fi
ERR_LONG="$(vm_name_error "$NAME_64")"
case "$ERR_LONG" in
  *"exceeds the GCE limit"*) PASS=$((PASS + 1)) ;;
  *) FAIL=$((FAIL + 1)); echo "  FAIL: vm_name_error mentions GCE limit (got '$ERR_LONG')" ;;
esac

echo "vm_name_check: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
