
#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

required=(
  bootstrap.sh verify.sh rollback.sh config.env.example
  lib/common.sh
  scripts/00-preflight.sh scripts/10-users.sh scripts/20-tailscale-install.sh
  scripts/30-firewall.sh scripts/40-tailscale-configure.sh scripts/50-failover.sh
  scripts/60-ssh-serve.sh scripts/70-openclaw.sh
  scripts/claw-killswitch-apply scripts/tailscale-claw-failover
  systemd/tailscale-claw.service systemd/claw-killswitch.service
  systemd/tailscale-claw-failover.service systemd/tailscale-claw-failover.timer
  systemd/kimi-claw-watchdog.service systemd/kimi-claw-watchdog.timer
  watchdog/watchdog.sh watchdog/watchdog.env.example watchdog/README.md
  openclaw/AGENTS_APPEND.md
  openclaw/skills/install-claw-app/SKILL.md
  openclaw/skills/run-claw-automation/SKILL.md
  openclaw/skills/playwright-on-claw/SKILL.md
)

for rel in "${required[@]}"; do
  [[ -f "${ROOT}/${rel}" ]] || { echo "MISSING: ${rel}" >&2; exit 1; }
done

while IFS= read -r -d '' f; do
  bash -n "${f}"
done < <(find "${ROOT}" -type f -name '*.sh' -print0)

grep -q -- '--tun=userspace-networking' "${ROOT}/systemd/tailscale-claw.service"
! grep -q -- '--tun=tailscale0' "${ROOT}/systemd/tailscale-claw.service"
grep -q 'claw_killswitch' "${ROOT}/scripts/claw-killswitch-apply"
grep -q 'ds223-fernando' "${ROOT}/config.env.example"
grep -q 'SECONDARY_EXIT_NODE=pi' "${ROOT}/config.env.example"
grep -q 'OnUnitInactiveSec=60s' "${ROOT}/systemd/kimi-claw-watchdog.timer"
grep -q 'gateway health --json' "${ROOT}/watchdog/watchdog.sh"

echo "Repo self-test: PASS"
