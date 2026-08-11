
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../lib/common.sh"
require_root
load_config

echo "=== OS ==="
cat /etc/os-release || true
uname -a
echo

echo "=== Resources ==="
df -h /
free -h
echo

echo "=== Users ==="
id "${CLAW_USER}" || true
id "${TAILSCALE_USER}" || true
echo

echo "=== Tailscale service ==="
systemctl --no-pager --full status tailscale-claw.service || true
echo

echo "=== Failover ==="
systemctl --no-pager --full status tailscale-claw-failover.timer || true
cat /run/tailscale-claw/failover.state 2>/dev/null || true
journalctl -t tailscale-claw-failover -n 30 --no-pager || true
echo

echo "=== Tailscale ==="
ts status || true
ts serve status || true
echo

echo "=== Interfaces/routes ==="
ip addr
ip route
ip link show tailscale0 2>&1 || true
echo

echo "=== Listening ==="
ss -ltnp
echo

echo "=== nftables managed tables ==="
nft list table inet claw_killswitch 2>&1 || true
nft list table inet claw_proxy_gate 2>&1 || true
