
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../lib/common.sh"
require_root
load_config

install -o root -g root -m 0755 \
  "${REPO_ROOT}/scripts/tailscale-claw-failover" \
  /usr/local/sbin/tailscale-claw-failover

sed "s/OnUnitActiveSec=10s/OnUnitActiveSec=${FAILOVER_HEALTH_SECONDS}s/" \
  "${REPO_ROOT}/systemd/tailscale-claw-failover.timer" \
  > /etc/systemd/system/tailscale-claw-failover.timer
chmod 0644 /etc/systemd/system/tailscale-claw-failover.timer

install -o root -g root -m 0644 \
  "${REPO_ROOT}/systemd/tailscale-claw-failover.service" \
  /etc/systemd/system/tailscale-claw-failover.service

systemctl daemon-reload
systemctl enable --now tailscale-claw-failover.timer >/dev/null

rm -f /run/tailscale-claw/failover.state
systemctl start tailscale-claw-failover.service || true

ok "Exit-node watchdog installed."
