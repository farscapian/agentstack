#!/usr/bin/env bash
# agentstack.sh -- deprecated path; forwards to the entrypoint at the repo root.
# Kept so shell wrappers installed before the move keep working.
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
printf '[WARN] scripts/agentstack.sh is deprecated -- use %s/agentstack.sh\n' "$ROOT" >&2
printf '[WARN]   to update your shell: %s/setup.sh, then open a new terminal\n' "$ROOT" >&2
exec bash "${ROOT}/agentstack.sh" "$@"
