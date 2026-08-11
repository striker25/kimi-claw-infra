
#!/usr/bin/env bash
set -Eeuo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_FILE="${CONFIG_FILE:-${REPO_ROOT}/config.env}"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2; exit 1; }

require_root() {
  [[ "${EUID}" -eq 0 ]] || die "Run this command as root."
}

load_config() {
  [[ -f "${CONFIG_FILE}" ]] || die "Missing ${CONFIG_FILE}. Copy config.env.example to config.env first."
  # shellcheck disable=SC1090
  source "${CONFIG_FILE}"

  : "${CLAW_USER:?}"
  : "${TAILSCALE_USER:?}"
  : "${TAILSCALE_VERSION:?}"
  : "${TAILSCALE_HOSTNAME:?}"
  : "${TAILSCALE_PROXY_IP:?}"
  : "${TAILSCALE_PROXY_PORT:?}"
  : "${PRIMARY_EXIT_NODE:?}"
  : "${SECONDARY_EXIT_NODE:?}"
  : "${FAILOVER_HEALTH_SECONDS:?}"
  : "${PRIMARY_RETRY_SECONDS:?}"
  : "${TAILSCALE_PING_TIMEOUT:?}"
  : "${TAILSCALE_SSH_PORT:?}"
  : "${LOCAL_SSH_HOST:?}"
  : "${LOCAL_SSH_PORT:?}"
  : "${OPENCLAW_WORKSPACE:?}"
  : "${IP_ECHO_URL:?}"

  CLAW_HOME="$(getent passwd "${CLAW_USER}" 2>/dev/null | cut -d: -f6 || true)"
  [[ -n "${CLAW_HOME}" ]] || CLAW_HOME="/home/${CLAW_USER}"

  TS_ROOT="/opt/tailscale-claw"
  TS_BIN_DIR="${TS_ROOT}/bin"
  TS_STATE_DIR="/var/lib/tailscale-claw"
  TS_RUNTIME_DIR="/run/tailscale-claw"
  TS_SOCKET="${TS_RUNTIME_DIR}/tailscaled.sock"
  TS_BIN="${TS_BIN_DIR}/tailscale"
  TSD_BIN="${TS_BIN_DIR}/tailscaled"

  export REPO_ROOT CONFIG_FILE CLAW_HOME TS_ROOT TS_BIN_DIR TS_STATE_DIR
  export TS_RUNTIME_DIR TS_SOCKET TS_BIN TSD_BIN
}

ensure_command() {
  command -v "$1" >/dev/null 2>&1
}

ts() {
  "${TS_BIN}" --socket="${TS_SOCKET}" "$@"
}
