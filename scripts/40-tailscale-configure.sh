
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../lib/common.sh"
require_root
load_config

systemctl restart tailscale-claw.service

for _ in $(seq 1 30); do
  [[ -S "${TS_SOCKET}" ]] && break
  sleep 1
done
[[ -S "${TS_SOCKET}" ]] || die "Tailscale socket did not appear: ${TS_SOCKET}"

state="$(ts status --json 2>/dev/null | python3 -c '
import json,sys
try:
    print(json.load(sys.stdin).get("BackendState",""))
except Exception:
    print("")
' || true)"

if [[ "${state}" == "NeedsLogin" || -z "${state}" ]]; then
  log "Tailscale authentication required."
  args=(
    up
    "--hostname=${TAILSCALE_HOSTNAME}"
    "--accept-dns=false"
    "--accept-routes=false"
    "--ssh=false"
  )

  if [[ -n "${TS_AUTHKEY:-}" ]]; then
    log "Using TS_AUTHKEY from process environment; it is not persisted."
    args+=("--auth-key=${TS_AUTHKEY}")
    ts "${args[@]}"
  else
    warn "Complete the interactive Tailscale login URL shown below."
    ts "${args[@]}"
  fi
else
  ok "Existing Tailscale identity detected (${state}); preserving it."
  ts set \
    "--hostname=${TAILSCALE_HOSTNAME}" \
    "--accept-dns=false" \
    "--accept-routes=false" \
    "--ssh=false"
fi

if ip link show tailscale0 >/dev/null 2>&1; then
  die "SAFETY INVARIANT VIOLATED: tailscale0 exists."
fi

ok "Tailscale configured as ${TAILSCALE_HOSTNAME}; Tailscale SSH disabled."
