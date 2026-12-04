# ========================================
# VM NAME CHECK (Reusable Module)
# ========================================
# GCE rejects instance names longer than 63 characters or not matching
# RFC1035 (^[a-z]([-a-z0-9]*[a-z0-9])?$). A bad name fails IDENTICALLY in
# every zone, so the create-loop's zone fallback can never fix it — it only
# buries the real error under "zone unavailable" noise. (A 4-park suffix
# overflowing the 63-char limit was once mis-diagnosed as west4 GPU
# capacity exhaustion because of exactly this.) Validate BEFORE any create
# attempt so naming bugs die in 0 seconds with the real reason.
#
# This file performs DETECTION ONLY — no gcloud, no side effects. Safe to
# source in any context.
#
# No shebang — may be concatenated onto scripts that have their own
# (same convention as region_guard.sh).
#
# API:
#   vm_name_error "<name>"  -> prints a human-readable reason, or "" if valid
#   vm_name_check "<name>"  -> 0 if valid; 1 if invalid (reason on stderr)
# ========================================

VM_NAME_MAX_LEN=63

vm_name_error() {
  local name="${1:-}"
  local len=${#name}
  if [ "$len" -eq 0 ]; then
    echo "name is empty"
    return 0
  fi
  if [ "$len" -gt "$VM_NAME_MAX_LEN" ]; then
    echo "${len} chars exceeds the GCE limit of ${VM_NAME_MAX_LEN}"
    return 0
  fi
  if ! printf '%s' "$name" | grep -qE '^[a-z]([-a-z0-9]*[a-z0-9])?$'; then
    echo "not RFC1035: must start with a lowercase letter, contain only lowercase letters/digits/hyphens, and not end with a hyphen"
    return 0
  fi
  echo ""
}

vm_name_check() {
  local name="${1:-}"
  local reason
  reason="$(vm_name_error "$name")"
  if [ -n "$reason" ]; then
    echo "ERROR: invalid GCE instance name '${name}': ${reason}" >&2
    return 1
  fi
  return 0
}
