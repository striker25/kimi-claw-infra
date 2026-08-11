
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../lib/common.sh"
require_root
load_config

if systemctl list-unit-files ssh.socket >/dev/null 2>&1; then
  systemctl enable --now ssh.socket >/dev/null
else
  systemctl enable --now ssh.service >/dev/null
fi

systemctl start ssh.service >/dev/null 2>&1 || true

if ! ss -ltn | awk '{print $4}' | grep -Eq "(^|:)${LOCAL_SSH_PORT}$"; then
  warn "Nothing appears to listen on local SSH port ${LOCAL_SSH_PORT}."
fi

ts set --ssh=false

log "Publishing OpenSSH privately through Tailscale Serve"
ts serve --bg \
  "--tcp=${TAILSCALE_SSH_PORT}" \
  "tcp://${LOCAL_SSH_HOST}:${LOCAL_SSH_PORT}"

ok "Serve: tailnet TCP/${TAILSCALE_SSH_PORT} -> ${LOCAL_SSH_HOST}:${LOCAL_SSH_PORT}"
