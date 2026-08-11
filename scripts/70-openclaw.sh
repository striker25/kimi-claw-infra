
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../lib/common.sh"
require_root
load_config

if [[ ! -d "${OPENCLAW_WORKSPACE}" ]]; then
  warn "OpenClaw workspace not found at ${OPENCLAW_WORKSPACE}; skipping policy/skills."
  warn "Rerun bootstrap after Kimi/OpenClaw has created the workspace."
  exit 0
fi

AGENTS="${OPENCLAW_WORKSPACE}/AGENTS.md"
SKILLS="${OPENCLAW_WORKSPACE}/skills"
POLICY="${REPO_ROOT}/openclaw/AGENTS_APPEND.md"
MARKER="<!-- BEGIN CLAW_VM_NETWORK_POLICY -->"

touch "${AGENTS}"
mkdir -p "${SKILLS}"

if grep -Fq "${MARKER}" "${AGENTS}"; then
  ok "OpenClaw network policy already present."
else
  backup="${AGENTS}.backup-$(date +%Y%m%d-%H%M%S)"
  cp -a "${AGENTS}" "${backup}"
  printf '\n\n' >> "${AGENTS}"
  cat "${POLICY}" >> "${AGENTS}"
  printf '\n' >> "${AGENTS}"
  ok "Appended network policy; backup: ${backup}"
fi

for skill in install-claw-app run-claw-automation playwright-on-claw; do
  src="${REPO_ROOT}/openclaw/skills/${skill}"
  dst="${SKILLS}/${skill}"
  rm -rf "${dst}"
  cp -a "${src}" "${dst}"
  ok "Installed OpenClaw skill: ${skill}"
done
