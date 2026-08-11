
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../lib/common.sh"
require_root
load_config

case "$(uname -m)" in
  x86_64|amd64) TS_ARCH="amd64" ;;
  aarch64|arm64) TS_ARCH="arm64" ;;
  *) die "Unsupported architecture: $(uname -m)" ;;
esac

install -d -o root -g root -m 0755 "${TS_ROOT}" "${TS_BIN_DIR}"

current=""
if [[ -x "${TS_BIN}" ]]; then
  current="$("${TS_BIN}" version 2>/dev/null | head -n1 || true)"
fi

if [[ "${current}" == "${TAILSCALE_VERSION}" ]]; then
  ok "Pinned Tailscale ${TAILSCALE_VERSION} already installed."
else
  log "Installing pinned Tailscale ${TAILSCALE_VERSION} (${TS_ARCH})"
  tmp="$(mktemp -d)"
  trap 'rm -rf "${tmp}"' EXIT

  pkg="tailscale_${TAILSCALE_VERSION}_${TS_ARCH}.tgz"
  url="https://pkgs.tailscale.com/stable/${pkg}"

  curl -fL --retry 3 "${url}" -o "${tmp}/${pkg}"
  curl -fL --retry 3 "${url}.sha256" -o "${tmp}/${pkg}.sha256"

  (
    cd "${tmp}"
    sha256sum -c "${pkg}.sha256"
  )

  tar -xzf "${tmp}/${pkg}" -C "${tmp}"
  src="${tmp}/tailscale_${TAILSCALE_VERSION}_${TS_ARCH}"

  install -o root -g root -m 0755 "${src}/tailscale" "${TS_BIN}"
  install -o root -g root -m 0755 "${src}/tailscaled" "${TSD_BIN}"
  ok "Installed Tailscale $("${TS_BIN}" version | head -n1)."
fi

TS_UID="$(id -u "${TAILSCALE_USER}")"
TS_GID="$(id -g "${TAILSCALE_USER}")"
install -d -o "${TS_UID}" -g "${TS_GID}" -m 0700 "${TS_STATE_DIR}"

# Migration from the original per-claw userspace setup, if encountered.
LEGACY_STATE="/home/${CLAW_USER}/.local/share/tailscale"
if [[ ! -e "${TS_STATE_DIR}/tailscaled.state" && -e "${LEGACY_STATE}/tailscaled.state" ]]; then
  log "Migrating existing Tailscale identity from ${LEGACY_STATE}"
  cp -a "${LEGACY_STATE}/." "${TS_STATE_DIR}/"
  chown -R "${TS_UID}:${TS_GID}" "${TS_STATE_DIR}"
  chmod 0700 "${TS_STATE_DIR}"
fi

sed \
  -e "s/__TAILSCALE_USER__/${TAILSCALE_USER}/g" \
  -e "s/__PROXY_IP__/${TAILSCALE_PROXY_IP}/g" \
  -e "s/__PROXY_PORT__/${TAILSCALE_PROXY_PORT}/g" \
  "${REPO_ROOT}/systemd/tailscale-claw.service" \
  > /etc/systemd/system/tailscale-claw.service
chmod 0644 /etc/systemd/system/tailscale-claw.service

systemctl daemon-reload
systemctl enable tailscale-claw.service >/dev/null
ok "Tailscale userspace systemd unit installed."
