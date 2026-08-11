
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"
require_root
load_config

warn "ROLLBACK removes claw's fail-closed network restrictions."
warn "It does NOT delete /var/lib/tailscale-claw or Tailscale identity."

systemctl disable --now tailscale-claw-failover.timer 2>/dev/null || true
systemctl stop tailscale-claw-failover.service 2>/dev/null || true

nft delete table inet claw_proxy_gate 2>/dev/null || true
nft delete table inet claw_killswitch 2>/dev/null || true
systemctl disable --now claw-killswitch.service 2>/dev/null || true

systemctl disable --now tailscale-claw.service 2>/dev/null || true

ok "Custom fail-closed services disabled and nftables restrictions removed."
warn "OpenClaw policy/skills and Tailscale state were intentionally preserved."
