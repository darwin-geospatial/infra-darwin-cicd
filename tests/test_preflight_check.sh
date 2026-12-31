#!/bin/bash
set -uo pipefail
# -------------------------------------------------------------------
# preflight_check.sh must check every added file with one gsutil call, report exactly the missing ones and abort on them.
# One call per file cost 5.3 min for 196 files at every training start (2026-12-22). gsutil is a stub, no network.
#
# Usage: bash tests/test_preflight_check.sh [CICD_ROOT]
# -------------------------------------------------------------------
CICD_ROOT="$(cd "${1:-$(dirname "${BASH_SOURCE[0]}")/..}" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT
mkdir -p "${TMP}/bin"
# stub: a uri with "absent" in it does not exist; `stat` of many lists the found ones and exits 1 when any is missing.
# MODE=no_batch: the many-file call fails outright (an old gsutil, a network error).
cat > "${TMP}/bin/gsutil" <<'STUB'
#!/bin/bash
echo "$1 $#" >> "$CALLS"
[ "$1" = "-q" ] && { case "$3" in *absent*) exit 1 ;; *) exit 0 ;; esac; }
[ "${MODE:-}" = "no_batch" ] && exit 1
shift; RC=0
for U in "$@"; do case "$U" in *absent*) RC=1 ;; *) printf '%s:\n    Creation time:  Tue\n' "$U" ;; esac; done
exit $RC
STUB
chmod +x "${TMP}/bin/gsutil"
export PATH="${TMP}/bin:${PATH}" CALLS="${TMP}/calls"
FAIL=0

# run_case LABEL EXPECTED_EXIT EXPECTED_CALLS EXPECTED_MISSING [N_FILES EXTRA_URI]
run_case() {
  : > "$CALLS"
  # as on the VM: set -e, and the check is the last command of the loop
  bash -c 'set -euo pipefail; source "$1/utils/preflight_check.sh"; preflight_start t
           for I in $(seq 1 "$2"); do preflight_check_file "gs://b/r_$I.tif" "r $I"; done
           [ -n "$3" ] && preflight_check_file "$3" "extra"
           preflight_finalize; echo REACHED' _ "$CICD_ROOT" "$5" "${6:-}" > "${TMP}/out" 2>&1
  local rc=$? calls missing
  calls="$(wc -l < "$CALLS" | tr -d ' ')"; missing="$(grep -c '^  MISSING' "${TMP}/out")"
  if [ "$rc" = "$2" ] && [ "$calls" = "$3" ] && [ "$missing" = "$4" ]; then echo "  ok: $1"
  else echo "  FAIL: $1: exit=$rc calls=$calls missing=$missing"; tail -5 "${TMP}/out"; FAIL=1; fi
}
run_case "197 files, one missing: 2 calls, aborts" 1 2 1 197 "gs://b/absent.tif"
run_case "all present: 1 call" 0 1 0 197 "gs://b/x.tif"
run_case "a name that is the start of another is not taken for it" 1 2 1 3 "gs://b/r_1.tif.absent"
MODE=no_batch run_case "the batch call fails: file by file, as before" 0 4 0 2 "gs://b/x.tif"
grep -q REACHED "${TMP}/out" || { echo "  FAIL: finalize did not go on"; FAIL=1; }
exit "$FAIL"
