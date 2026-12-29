#!/usr/bin/env bash
# agentstack.sh -- deprecated path; forwards to the entrypoint at the repo root.
# Kept so shell wrappers installed before the move keep working.
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
exec bash "${ROOT}/agentstack.sh" "$@"
