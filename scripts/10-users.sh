
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../lib/common.sh"
require_root
load_config

if id "${CLAW_USER}" >/dev/null 2>&1; then
  ok "User ${CLAW_USER} exists."
else
  log "Creating workload user ${CLAW_USER}"
  useradd --create-home --shell /bin/bash "${CLAW_USER}"
fi

CLAW_HOME="$(getent passwd "${CLAW_USER}" | cut -d: -f6)"

if id "${TAILSCALE_USER}" >/dev/null 2>&1; then
  ok "User ${TAILSCALE_USER} exists."
else
  log "Creating unprivileged Tailscale daemon user ${TAILSCALE_USER}"
  useradd \
    --system \
    --home-dir /var/lib/tailscale-claw \
    --shell /usr/sbin/nologin \
    "${TAILSCALE_USER}"
fi

install -d -o "${CLAW_USER}" -g "${CLAW_USER}" -m 0755 \
  "${CLAW_HOME}/apps" \
  "${CLAW_HOME}/.local/bin" \
  "${CLAW_HOME}/.config/environment.d"

cat > "${CLAW_HOME}/.config/environment.d/90-tailscale-proxy.conf" <<EOF
HTTP_PROXY=http://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}
HTTPS_PROXY=http://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}
ALL_PROXY=socks5h://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}
http_proxy=http://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}
https_proxy=http://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}
all_proxy=socks5h://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}
NO_PROXY=localhost,127.0.0.1,::1
no_proxy=localhost,127.0.0.1,::1
EOF
chown "${CLAW_USER}:${CLAW_USER}" "${CLAW_HOME}/.config/environment.d/90-tailscale-proxy.conf"

PROFILE="${CLAW_HOME}/.profile"
touch "${PROFILE}"
chown "${CLAW_USER}:${CLAW_USER}" "${PROFILE}"

python3 - "${PROFILE}" "${TAILSCALE_PROXY_IP}" "${TAILSCALE_PROXY_PORT}" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
ip, port = sys.argv[2], sys.argv[3]
begin = "# >>> KIMI_CLAW_PROXY >>>"
end = "# <<< KIMI_CLAW_PROXY <<<"
text = path.read_text() if path.exists() else ""

block = f"""{begin}
export HTTP_PROXY="http://{ip}:{port}"
export HTTPS_PROXY="http://{ip}:{port}"
export ALL_PROXY="socks5h://{ip}:{port}"
export http_proxy="$HTTP_PROXY"
export https_proxy="$HTTPS_PROXY"
export all_proxy="$ALL_PROXY"
export NO_PROXY="localhost,127.0.0.1,::1"
export no_proxy="$NO_PROXY"
{end}"""

if begin in text and end in text:
    prefix, rest = text.split(begin, 1)
    _, suffix = rest.split(end, 1)
    text = prefix.rstrip() + "\n\n" + block + suffix
else:
    text = text.rstrip() + "\n\n" + block + "\n"

path.write_text(text)
PY

if [[ -n "${CLAW_SSH_PUBLIC_KEY:-}" ]]; then
  log "Installing configured SSH public key for ${CLAW_USER}"
  install -d -o "${CLAW_USER}" -g "${CLAW_USER}" -m 0700 "${CLAW_HOME}/.ssh"
  AUTH="${CLAW_HOME}/.ssh/authorized_keys"
  touch "${AUTH}"
  if ! grep -Fqx "${CLAW_SSH_PUBLIC_KEY}" "${AUTH}"; then
    printf '%s\n' "${CLAW_SSH_PUBLIC_KEY}" >> "${AUTH}"
  fi
  chown "${CLAW_USER}:${CLAW_USER}" "${AUTH}"
  chmod 0600 "${AUTH}"
else
  warn "CLAW_SSH_PUBLIC_KEY empty; preserving any existing authorized_keys."
fi

ok "Users and proxy environment reconciled."
