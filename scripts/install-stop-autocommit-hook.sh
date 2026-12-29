#!/usr/bin/env bash
# install-stop-autocommit-hook.sh -- wire the Claude Code Stop auto-commit hook
# into a repo's .claude/settings.json (idempotent). Works for a consumer repo
# (entrypoint under the .agentstack submodule) and for the agentstack template
# repo itself (entrypoint under its own scripts/).
#
# The hook runs scripts/claude-stop-autocommit.sh after every agent turn, which
# commits any dirty work in the current session clone -- so agent edits never
# sit uncommitted between the one-time align-time auto-commit and whenever the
# agent next remembers to commit by hand (see docs/workflow.md HARD RULE 2).
#
# Usage: install-stop-autocommit-hook.sh [consumer-repo-root]
#   Defaults to the current git toplevel. Run it from (or point it at) the
#   consumer repo -- in an agent session, the consumer session clone -- so the
#   committed .claude/settings.json flows to canonical via agentstack sync.
#
# Requires jq. Safe to re-run: a matching Stop hook is not duplicated.

set -euo pipefail

info() { printf '[INFO] %s\n' "$*"; }
ok()   { printf '[OK]   %s\n' "$*"; }
err()  { printf '[ERR]  %s\n' "$*" >&2; exit 1; }

command -v jq >/dev/null 2>&1 || err "jq is required (install jq, then re-run)."

ROOT="${1:-$(git rev-parse --show-toplevel 2>/dev/null || true)}"
[[ -n "$ROOT" ]] || err "Not inside a git repo; pass the consumer repo root."
ROOT="$(cd "$ROOT" && pwd)"
# Accept two layouts: a consumer repo (entrypoint under the .agentstack
# submodule) or the agentstack template repo itself (entrypoint under its own
# scripts/). Either is valid; only reject a repo that has neither.
if [[ -x "${ROOT}/.agentstack/scripts/claude-stop-autocommit.sh" ]]; then
  info "Consumer repo detected (.agentstack submodule)."
elif [[ -x "${ROOT}/scripts/claude-stop-autocommit.sh" ]]; then
  info "agentstack template repo detected (self-install)."
else
  err "No claude-stop-autocommit.sh under ${ROOT}/.agentstack/scripts or ${ROOT}/scripts; is this a consumer or the template repo?"
fi

SETTINGS_DIR="${ROOT}/.claude"
SETTINGS="${SETTINGS_DIR}/settings.json"
mkdir -p "$SETTINGS_DIR"
[[ -f "$SETTINGS" ]] || printf '{}\n' > "$SETTINGS"

# Resolve the entrypoint via CLAUDE_PROJECT_DIR (set by the harness for hooks),
# falling back to the git toplevel. Try the consumer path (.agentstack
# submodule) first, then the template repo's own scripts/; no-op if neither is
# present or executable, so a hook hiccup never fails the session.
CMD='d="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)}"; for f in "$d/.agentstack/scripts/claude-stop-autocommit.sh" "$d/scripts/claude-stop-autocommit.sh"; do [ -x "$f" ] && { bash "$f"; break; }; done; true'

if jq -e '[.hooks.Stop[]?.hooks[]?.command // empty] | any(test("claude-stop-autocommit\\.sh"))' \
     "$SETTINGS" >/dev/null 2>&1; then
  ok "Stop auto-commit hook already present in ${SETTINGS}"
  exit 0
fi

tmp="$(mktemp "${TMPDIR:-/tmp}/asac-settings.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
jq --arg cmd "$CMD" '
  .hooks = (.hooks // {})
  | .hooks.Stop = (.hooks.Stop // [])
  | .hooks.Stop += [ { "hooks": [ { "type": "command", "command": $cmd } ] } ]
' "$SETTINGS" > "$tmp" || err "Failed to update ${SETTINGS} (invalid JSON?)"

# Validate the result parses and the hook is present before replacing.
jq -e '[.hooks.Stop[]?.hooks[]?.command // empty] | any(test("claude-stop-autocommit\\.sh"))' \
   "$tmp" >/dev/null || err "Post-write validation failed; left ${SETTINGS} unchanged."
cat "$tmp" > "$SETTINGS"

ok "Added Stop auto-commit hook to ${SETTINGS}"
info "Claude Code sessions in this repo now auto-commit session-clone work after every turn."
info "Review or disable it anytime via the /hooks menu."
