
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

require_root
load_config

log "kimi-claw-infra bootstrap"
"${REPO_ROOT}/scripts/00-preflight.sh"
"${REPO_ROOT}/scripts/10-users.sh"
"${REPO_ROOT}/scripts/20-tailscale-install.sh"
"${REPO_ROOT}/scripts/30-firewall.sh"
"${REPO_ROOT}/scripts/40-tailscale-configure.sh"
"${REPO_ROOT}/scripts/50-failover.sh"
"${REPO_ROOT}/scripts/60-ssh-serve.sh"
"${REPO_ROOT}/scripts/70-openclaw.sh"

log "Running final verification"
if "${REPO_ROOT}/verify.sh"; then
  ok "Bootstrap completed and verification passed."
else
  warn "Bootstrap completed, but verification needs attention."
  warn "This can happen if Tailscale still needs login, an exit node is offline, or no SSH public key is configured."
  exit 2
fi
