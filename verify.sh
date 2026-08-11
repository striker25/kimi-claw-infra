
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"
require_root
load_config

PASS=0
FAIL=0
WARN=0

pass() { printf '\033[1;32mPASS\033[0m %-34s %s\n' "$1" "${2:-}"; PASS=$((PASS+1)); }
fail() { printf '\033[1;31mFAIL\033[0m %-34s %s\n' "$1" "${2:-}"; FAIL=$((FAIL+1)); }
warning() { printf '\033[1;33mWARN\033[0m %-34s %s\n' "$1" "${2:-}"; WARN=$((WARN+1)); }

printf '\nKIMI CLAW INFRA VERIFICATION\n'
printf '%s\n' '------------------------------------------------------------'

if systemctl is-active --quiet tailscale-claw.service; then
  pass "tailscaled service"
else
  fail "tailscaled service" "not active"
fi

if ss -ltn | grep -q "${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}"; then
  pass "SOCKS/HTTP proxy" "${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}"
else
  fail "SOCKS/HTTP proxy" "not listening"
fi

if ip link show tailscale0 >/dev/null 2>&1; then
  fail "tailscale0 absent" "tailscale0 EXISTS"
else
  pass "tailscale0 absent"
fi

if nft list table inet claw_killswitch >/dev/null 2>&1; then
  pass "claw kill switch"
else
  fail "claw kill switch" "table missing"
fi

if nft list table inet claw_proxy_gate >/dev/null 2>&1; then
  pass "proxy gate"
else
  fail "proxy gate" "table missing"
fi

if runuser -u "${CLAW_USER}" -- env \
    -u ALL_PROXY -u all_proxy \
    -u HTTP_PROXY -u http_proxy \
    -u HTTPS_PROXY -u https_proxy \
    curl -fsS --max-time 5 "${IP_ECHO_URL}" >/dev/null 2>&1; then
  fail "claw direct Internet blocked" "direct request unexpectedly succeeded"
else
  pass "claw direct Internet blocked"
fi

proxy_ip="$(
  runuser -u "${CLAW_USER}" -- env \
    HTTP_PROXY="http://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}" \
    HTTPS_PROXY="http://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}" \
    ALL_PROXY="socks5h://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}" \
    http_proxy="http://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}" \
    https_proxy="http://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}" \
    all_proxy="socks5h://${TAILSCALE_PROXY_IP}:${TAILSCALE_PROXY_PORT}" \
    curl -fsS --max-time 12 "${IP_ECHO_URL}" 2>/dev/null || true
)"
proxy_ip="$(printf '%s' "${proxy_ip}" | tr -d '[:space:]')"

if [[ -n "${proxy_ip}" ]]; then
  pass "claw proxied Internet" "public IP ${proxy_ip}"
else
  fail "claw proxied Internet" "request failed"
fi

if [[ -f /run/tailscale-claw/failover.state ]]; then
  state="$(tr '\n' ' ' < /run/tailscale-claw/failover.state)"
  pass "exit-node watchdog state" "${state}"
else
  warning "exit-node watchdog state" "runtime state file absent"
fi

if systemctl is-active --quiet tailscale-claw-failover.timer; then
  pass "failover timer"
else
  fail "failover timer" "not active"
fi

if [[ -S "${TS_SOCKET}" ]]; then
  backend="$(ts status --json 2>/dev/null | python3 -c '
import json,sys
try:
    print(json.load(sys.stdin).get("BackendState",""))
except Exception:
    print("")
' || true)"
  if [[ "${backend}" == "Running" ]]; then
    pass "Tailscale backend" "${backend}"
  else
    fail "Tailscale backend" "${backend:-unknown}"
  fi
else
  fail "Tailscale socket" "missing"
fi

serve_status="$(ts serve status 2>/dev/null || true)"
if grep -q "${LOCAL_SSH_HOST}:${LOCAL_SSH_PORT}" <<<"${serve_status}"; then
  pass "SSH Tailscale Serve" "tailnet :${TAILSCALE_SSH_PORT} -> ${LOCAL_SSH_HOST}:${LOCAL_SSH_PORT}"
else
  warning "SSH Tailscale Serve" "mapping not detected"
fi

if [[ -d "${OPENCLAW_WORKSPACE}" ]]; then
  if grep -Fq "<!-- BEGIN CLAW_VM_NETWORK_POLICY -->" "${OPENCLAW_WORKSPACE}/AGENTS.md" 2>/dev/null; then
    pass "OpenClaw AGENTS policy"
  else
    fail "OpenClaw AGENTS policy" "marker missing"
  fi

  missing_skill=0
  for skill in install-claw-app run-claw-automation playwright-on-claw; do
    [[ -f "${OPENCLAW_WORKSPACE}/skills/${skill}/SKILL.md" ]] || missing_skill=1
  done
  if [[ "${missing_skill}" -eq 0 ]]; then
    pass "OpenClaw skills" "3/3"
  else
    fail "OpenClaw skills" "one or more missing"
  fi
else
  warning "OpenClaw workspace" "${OPENCLAW_WORKSPACE} absent"
fi

printf '%s\n' '------------------------------------------------------------'
printf 'RESULT: %d PASS / %d WARN / %d FAIL\n\n' "${PASS}" "${WARN}" "${FAIL}"

[[ "${FAIL}" -eq 0 ]]
