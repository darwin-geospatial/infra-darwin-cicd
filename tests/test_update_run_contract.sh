#!/bin/bash
set -uo pipefail
# -------------------------------------------------------------------
# update_run_contract() (utils/startup_common.sh) must hand the verification
# JSON to `finalize` unchanged. "${4:-{}}" appended a stray '}' to every JSON
# passed in, finalize failed ("Extra data") and contracts stayed at STARTED.
# Local files only: gsutil and gcloud are stubbed, no network.
#
# Usage: bash tests/test_update_run_contract.sh [CICD_ROOT]
# -------------------------------------------------------------------

CICD_ROOT="$(cd "${1:-$(dirname "${BASH_SOURCE[0]}")/..}" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

mkdir -p "${TMP}/bin"
for tool in gsutil gcloud; do
  printf '#!/bin/bash\nexit 1\n' > "${TMP}/bin/${tool}"
  chmod +x "${TMP}/bin/${tool}"
done
export PATH="${TMP}/bin:${PATH}"

# shellcheck disable=SC1091
source "${CICD_ROOT}/utils/startup_common.sh"
set +e
# The VM runs an executable copy of utils/ (git keeps run_contract.sh as 100644).
cp -R "${CICD_ROOT}/utils" "${TMP}/utils"
chmod +x "${TMP}/utils/run_contract.sh"
export RUN_CONTRACT_CLI="${TMP}/utils/run_contract.sh"

FAIL=0

# check_finalize LABEL EXPECTED_CHECKED [VERIFICATION_JSON]
check_finalize() {
  local label="$1" expected="$2"
  shift 2
  local contract="${TMP}/${label}.json"
  echo '[{"asset_id": "out", "task_id": "t", "uri": "'"${TMP}"'/out.txt"}]' > "${TMP}/expected.json"
  echo ok > "${TMP}/out.txt"
  if ! bash "${CICD_ROOT}/utils/run_contract.sh" init --contract-file "${contract}" --job-id selftest \
      --run-id "${label}" --pipeline-title selftest --output-location "${TMP}" \
      --expected-assets-file "${TMP}/expected.json" > "${TMP}/log" 2>&1; then
    echo "  FAIL: ${label}: init failed"; cat "${TMP}/log"; FAIL=1; return
  fi
  if ! update_run_contract "${contract}" "${TMP}" "COMPLETE" "$@" > "${TMP}/log" 2>&1; then
    echo "  FAIL: ${label}: finalize failed"; tail -3 "${TMP}/log"; FAIL=1; return
  fi
  if python3 - "${contract}" "${expected}" <<'PY'
import json, sys
c = json.load(open(sys.argv[1]))
status = c.get("status") or c.get("run", {}).get("status")
checked = str(c.get("verification", {}).get("checked"))
if status == "STARTED" or checked != sys.argv[2]:
    sys.exit(f"status={status} verification.checked={checked}, expected {sys.argv[2]}")
PY
  then echo "  ok: ${label}"; else echo "  FAIL: ${label}"; FAIL=1; fi
}

check_finalize "json_passed" "3" '{"checked": 3, "nested": {"a": 1}}'
check_finalize "json_omitted" "None"

exit "${FAIL}"
