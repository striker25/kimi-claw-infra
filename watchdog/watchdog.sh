#!/usr/bin/env bash
# External functional watchdog for a root-managed OpenClaw Gateway.
# It deliberately uses the installed OpenClaw CLI instead of assuming a port,
# service name, or authentication scheme.
set -Eeuo pipefail

CONFIG_FILE="${WATCHDOG_CONFIG_FILE:-/etc/kimi-claw-watchdog/watchdog.env}"
if [[ -r "${CONFIG_FILE}" ]]; then
  # shellcheck disable=SC1090
  source "${CONFIG_FILE}"
fi

OPENCLAW_BIN="${OPENCLAW_BIN:-/usr/bin/openclaw}"
STATE_DIR="${STATE_DIR:-/var/lib/kimi-claw-watchdog}"
DIAGNOSTICS_DIR="${DIAGNOSTICS_DIR:-/var/lib/kimi-claw-watchdog/diagnostics}"
PROBE_TIMEOUT_MS="${PROBE_TIMEOUT_MS:-15000}"
FAILURE_THRESHOLD="${FAILURE_THRESHOLD:-3}"
RESTART_COOLDOWN_SECONDS="${RESTART_COOLDOWN_SECONDS:-180}"
MAX_RESTARTS="${MAX_RESTARTS:-3}"
RESTART_WINDOW_SECONDS="${RESTART_WINDOW_SECONDS:-1800}"
POST_RESTART_WAIT_SECONDS="${POST_RESTART_WAIT_SECONDS:-20}"
POST_RESTART_PROBES="${POST_RESTART_PROBES:-3}"
POST_RESTART_PROBE_INTERVAL_SECONDS="${POST_RESTART_PROBE_INTERVAL_SECONDS:-10}"
DIAGNOSTIC_RETENTION_DAYS="${DIAGNOSTIC_RETENTION_DAYS:-14}"
DIAGNOSTIC_MAX_DIRECTORIES="${DIAGNOSTIC_MAX_DIRECTORIES:-30}"
DIAGNOSTIC_TIMEOUT_SECONDS="${DIAGNOSTIC_TIMEOUT_SECONDS:-90}"
GATEWAY_UNIT="${GATEWAY_UNIT:-}"
GATEWAY_SYSTEMD_SCOPE="${GATEWAY_SYSTEMD_SCOPE:-}"
ALLOW_PAIRING_REQUIRED_HEALTH="${ALLOW_PAIRING_REQUIRED_HEALTH:-true}"

umask 077
mkdir -p "${STATE_DIR}" "${DIAGNOSTICS_DIR}"
LOCK_FILE="${STATE_DIR}/watchdog.lock"
exec 9>"${LOCK_FILE}"
if ! flock -n 9; then
  echo "$(date -Is) watchdog: another invocation is still running; skipping" >&2
  exit 0
fi

FAILURES_FILE="${STATE_DIR}/consecutive_failures"
RESTARTS_FILE="${STATE_DIR}/restart_epochs"
LAST_RESTART_FILE="${STATE_DIR}/last_restart_epoch"
LAST_PROBE_FILE="${STATE_DIR}/last_probe.txt"

read_number() {
  local file="$1"
  local default="$2"
  if [[ -r "${file}" ]] && [[ "$(<"${file}")" =~ ^[0-9]+$ ]]; then
    cat "${file}"
  else
    printf '%s\n' "${default}"
  fi
}

write_number() {
  local target="$1" value="$2" temporary
  temporary="${target}.tmp.$$"
  printf '%s\n' "${value}" >"${temporary}"
  mv "${temporary}" "${target}"
}
log() { printf '%s watchdog: %s\n' "$(date -Is)" "$*"; }

probe_gateway() {
  local output status raw_status classification
  if [[ "${WATCHDOG_TEST_MODE:-}" == "1" ]]; then
    case "${WATCHDOG_TEST_PROBE_RESULT:-healthy}" in
      healthy) output='WATCHDOG_TEST_MODE=1 (healthy)'; status=0 ;;
      pairing-required) output='Error: gateway closed (1008): pairing required'; status=1 ;;
      *) output="WATCHDOG_TEST_MODE=1 (${WATCHDOG_TEST_PROBE_RESULT})"; status=1 ;;
    esac
  else
    set +e
    output="$(timeout --kill-after=5s 25s "${OPENCLAW_BIN}" gateway health --json --timeout "${PROBE_TIMEOUT_MS}" 2>&1)"
    status=$?
    set -e
  fi
  raw_status="${status}"
  classification="unhealthy"
  if [[ "${status}" -eq 0 ]]; then
    classification="healthy-rpc"
  elif [[ "${ALLOW_PAIRING_REQUIRED_HEALTH}" == "true" ]] \
    && grep -Fq 'gateway closed (1008): pairing required' <<<"${output}"; then
    # The socket accepted and the Gateway's auth/event-loop returned a defined
    # protocol response. Root's local CLI is intentionally not paired on this VM.
    classification="healthy-websocket-pairing-required"
    status=0
  fi
  {
    printf 'classification=%s\n' "${classification}"
    printf 'timestamp=%s\n' "$(date -Is)"
    printf 'command_exit_status=%s\n' "${raw_status}"
    printf 'health_result_status=%s\n' "${status}"
    printf '%s\n' "${output}"
  } >"${LAST_PROBE_FILE}.tmp.$$"
  mv "${LAST_PROBE_FILE}.tmp.$$" "${LAST_PROBE_FILE}"
  if [[ "${classification}" == "healthy-websocket-pairing-required" ]]; then
    log "Gateway returned explicit pairing-required WebSocket response; transport/event loop is healthy, but this CLI is not paired"
  fi
  [[ "${status}" -eq 0 ]]
}

rotate_diagnostics() {
  find "${DIAGNOSTICS_DIR}" -mindepth 1 -maxdepth 1 -type d -mtime "+${DIAGNOSTIC_RETENTION_DAYS}" -exec rm -rf -- {} +
  local count excess paths
  count=$(find "${DIAGNOSTICS_DIR}" -mindepth 1 -maxdepth 1 -type d -printf '.' | wc -c)
  excess=$((count - DIAGNOSTIC_MAX_DIRECTORIES))
  if (( excess > 0 )); then
    paths=$(find "${DIAGNOSTICS_DIR}" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %p\n' | sort -n | head -n "${excess}" | cut -d' ' -f2-)
    while IFS= read -r path; do rm -rf -- "${path}"; done <<<"${paths}"
  fi
}

capture_diagnostics_inner() {
  # This runs in a bounded background process; errors are intentionally best-effort.
  set +e
  local stamp dir
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  dir="${DIAGNOSTICS_DIR}/before-restart-${stamp}"
  mkdir -p "${dir}"
  cp "${LAST_PROBE_FILE}" "${dir}/health-probe.txt" 2>/dev/null || true
  {
    date -Is
    timeout --kill-after=2s 10s uptime
    timeout --kill-after=2s 10s free -h
    timeout --kill-after=2s 15s df -h
    timeout --kill-after=2s 15s ps -eo user,pid,ppid,stat,etime,%cpu,%mem,cmd --forest
    timeout --kill-after=2s 15s ss -ltnp
  } >"${dir}/system.txt" 2>&1 || true
  if [[ "${WATCHDOG_TEST_MODE:-}" != "1" ]]; then
    timeout --kill-after=5s 35s "${OPENCLAW_BIN}" gateway status --json --require-rpc --timeout "${PROBE_TIMEOUT_MS}" >"${dir}/gateway-status.json" 2>&1 || true
  fi
  if [[ "${WATCHDOG_TEST_MODE:-}" != "1" && -n "${GATEWAY_UNIT}" && "${GATEWAY_SYSTEMD_SCOPE}" == "system" ]]; then
    timeout --kill-after=3s 20s systemctl --no-pager --full status "${GATEWAY_UNIT}" >"${dir}/gateway-service.txt" 2>&1 || true
    timeout --kill-after=3s 25s journalctl --no-pager -u "${GATEWAY_UNIT}" -n 300 >"${dir}/gateway-journal.txt" 2>&1 || true
  elif [[ "${WATCHDOG_TEST_MODE:-}" != "1" && -n "${GATEWAY_UNIT}" && "${GATEWAY_SYSTEMD_SCOPE}" == "user" ]]; then
    timeout --kill-after=3s 20s env XDG_RUNTIME_DIR=/run/user/0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/0/bus systemctl --user --no-pager --full status "${GATEWAY_UNIT}" >"${dir}/gateway-service.txt" 2>&1 || true
    timeout --kill-after=3s 25s env XDG_RUNTIME_DIR=/run/user/0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/0/bus journalctl --user --no-pager -u "${GATEWAY_UNIT}" -n 300 >"${dir}/gateway-journal.txt" 2>&1 || true
  elif [[ "${WATCHDOG_TEST_MODE:-}" != "1" ]]; then
    timeout --kill-after=3s 25s journalctl --no-pager --since '-20 min' | grep -Ei 'openclaw|gateway|kimi' >"${dir}/gateway-journal.txt" 2>&1 || true
  fi
  log "diagnostics saved in ${dir}"
  rotate_diagnostics
}

capture_diagnostics() {
  # Evidence collection must never block recovery (for example on a full disk).
  local diagnostics_pid elapsed
  # Close fd 9 so a timed-out collector or one of its descendants cannot hold
  # the watchdog flock after this invocation continues.
  capture_diagnostics_inner 9>&- &
  diagnostics_pid=$!
  for ((elapsed = 0; elapsed < DIAGNOSTIC_TIMEOUT_SECONDS; elapsed++)); do
    if ! kill -0 "${diagnostics_pid}" 2>/dev/null; then
      wait "${diagnostics_pid}" || true
      return 0
    fi
    sleep 1
  done
  log "diagnostic collection exceeded ${DIAGNOSTIC_TIMEOUT_SECONDS}s; terminating it and continuing recovery"
  kill -TERM "${diagnostics_pid}" 2>/dev/null || true
  sleep 2
  kill -KILL "${diagnostics_pid}" 2>/dev/null || true
  wait "${diagnostics_pid}" 2>/dev/null || true
  return 0
}

prune_restart_history() {
  local now cutoff
  now="$(date +%s)"; cutoff=$((now - RESTART_WINDOW_SECONDS))
  touch "${RESTARTS_FILE}"
  awk -v cutoff="${cutoff}" '$1 ~ /^[0-9]+$/ && $1 >= cutoff' "${RESTARTS_FILE}" >"${RESTARTS_FILE}.tmp"
  mv "${RESTARTS_FILE}.tmp" "${RESTARTS_FILE}"
}

restart_allowed() {
  prune_restart_history
  [[ "$(wc -l <"${RESTARTS_FILE}")" -lt "${MAX_RESTARTS}" ]]
}

verify_after_restart() {
  local attempt
  sleep "${POST_RESTART_WAIT_SECONDS}"
  for ((attempt = 1; attempt <= POST_RESTART_PROBES; attempt++)); do
    if probe_gateway; then return 0; fi
    [[ "${attempt}" -lt "${POST_RESTART_PROBES}" ]] && sleep "${POST_RESTART_PROBE_INTERVAL_SECONDS}"
  done
  return 1
}

restart_gateway() {
  if [[ "${WATCHDOG_TEST_MODE:-}" == "1" ]]; then
    log "test mode: simulated Gateway restart; no external command executed"
    return 0
  fi
  if [[ -z "${GATEWAY_UNIT}" || ( "${GATEWAY_SYSTEMD_SCOPE}" != "system" && "${GATEWAY_SYSTEMD_SCOPE}" != "user" ) ]]; then
    log "restart refused: configure GATEWAY_UNIT and GATEWAY_SYSTEMD_SCOPE=system|user"
    return 1
  fi
  if [[ "${GATEWAY_SYSTEMD_SCOPE}" == "system" ]]; then
    timeout --kill-after=10s 60s systemctl restart "${GATEWAY_UNIT}"
  else
    timeout --kill-after=10s 60s env XDG_RUNTIME_DIR=/run/user/0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/0/bus systemctl --user restart "${GATEWAY_UNIT}"
  fi
}

now="$(date +%s)"
last_restart="$(read_number "${LAST_RESTART_FILE}" 0)"
if (( now - last_restart < RESTART_COOLDOWN_SECONDS )); then
  log "cooldown active ($((RESTART_COOLDOWN_SECONDS - (now - last_restart)))s remaining); skipping probe"
  exit 0
fi

if probe_gateway; then
  write_number "${FAILURES_FILE}" 0
  log "healthy; consecutive failures reset to 0"
  exit 0
fi

failures=$(( $(read_number "${FAILURES_FILE}" 0) + 1 ))
write_number "${FAILURES_FILE}" "${failures}"
log "functional health probe failed; consecutive failures=${failures}/${FAILURE_THRESHOLD}"
if (( failures < FAILURE_THRESHOLD )); then exit 0; fi

if ! restart_allowed; then
  log "restart circuit breaker open: ${MAX_RESTARTS} restarts within ${RESTART_WINDOW_SECONDS}s; no restart attempted"
  exit 1
fi

capture_diagnostics
log "restarting configured Gateway systemd unit"
restart_epoch="$(date +%s)"
printf '%s\n' "${restart_epoch}" >>"${RESTARTS_FILE}"
write_number "${LAST_RESTART_FILE}" "${restart_epoch}"
if ! restart_gateway; then
  log "gateway restart command failed or is not configured; diagnostics retained"
  exit 1
fi
if verify_after_restart; then
  write_number "${FAILURES_FILE}" 0
  log "Gateway recovered and passed functional health check"
  exit 0
fi
log "Gateway remains unhealthy after restart; cooldown and circuit breaker prevent restart loops"
exit 1
