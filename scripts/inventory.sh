
#!/usr/bin/env bash
set -Eeuo pipefail
[[ "${EUID}" -eq 0 ]] || { echo "Run as root." >&2; exit 1; }

echo "# Kimi VM inventory"
echo "# Generated: $(date -Is)"
echo

echo "## OS"
cat /etc/os-release || true
uname -a
echo

echo "## Resources"
df -h
free -h
echo

echo "## Commands"
for c in node npm pnpm bun python3 pip3 git curl nft sshd systemctl docker podman; do
  printf '%-12s ' "${c}"
  if command -v "${c}" >/dev/null 2>&1; then
    command -v "${c}"
  else
    echo "MISSING"
  fi
done
echo

echo "## Versions"
node --version 2>/dev/null || true
npm --version 2>/dev/null || true
pnpm --version 2>/dev/null || true
python3 --version 2>/dev/null || true
git --version 2>/dev/null || true
echo

echo "## Custom users"
id claw 2>/dev/null || true
id tailscale-claw 2>/dev/null || true
echo

echo "## Custom systemd units"
find /etc/systemd/system -maxdepth 2 -type f \
  \( -name '*claw*' -o -name '*tailscale*' \) -print 2>/dev/null | sort
echo

echo "## Managed nftables"
nft list table inet claw_killswitch 2>/dev/null || true
nft list table inet claw_proxy_gate 2>/dev/null || true
echo

echo "## OpenClaw workspace candidates"
find /root /home -maxdepth 4 -type f -name AGENTS.md 2>/dev/null | sort || true
