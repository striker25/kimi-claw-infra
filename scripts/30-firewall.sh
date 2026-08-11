
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../lib/common.sh"
require_root
load_config

install -d -o root -g root -m 0755 /etc/kimi-claw
install -o root -g root -m 0600 "${CONFIG_FILE}" /etc/kimi-claw/config.env

install -o root -g root -m 0755 \
  "${REPO_ROOT}/scripts/claw-killswitch-apply" \
  /usr/local/sbin/claw-killswitch-apply

install -o root -g root -m 0644 \
  "${REPO_ROOT}/systemd/claw-killswitch.service" \
  /etc/systemd/system/claw-killswitch.service

systemctl daemon-reload
systemctl enable claw-killswitch.service >/dev/null

log "Applying claw kill switch; proxy gate starts closed."
systemctl restart claw-killswitch.service
ok "Kill switch active."
