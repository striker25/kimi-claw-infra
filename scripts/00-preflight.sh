
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../lib/common.sh"
require_root
load_config

if [[ -r /etc/os-release ]]; then
  source /etc/os-release
  log "OS: ${PRETTY_NAME:-unknown}"
fi

[[ "$(uname -s)" == "Linux" ]] || die "Linux is required."
ensure_command systemctl || die "systemd is required."

required=(curl ca-certificates nftables openssh-server python3 util-linux iproute2)
missing=()
for pkg in "${required[@]}"; do
  dpkg -s "${pkg}" >/dev/null 2>&1 || missing+=("${pkg}")
done

if ((${#missing[@]})); then
  log "Installing missing prerequisites: ${missing[*]}"
  warn "On a fresh VM this root-level step uses native VM egress before Tailscale exists."
  apt-get update
  DEBIAN_FRONTEND=noninteractive apt-get install -y "${missing[@]}"
else
  ok "OS prerequisites present."
fi

for cmd in curl nft sshd python3 flock ip ss sha256sum tar; do
  ensure_command "${cmd}" || die "Missing required command: ${cmd}"
done

ok "Preflight complete."
