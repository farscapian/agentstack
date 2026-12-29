#!/usr/bin/env bash
# claude-stop-autocommit.sh -- Stop hook entrypoint for Claude Code.
#
# Closes a gap left by align-time auto-commit: init_*_session.sh only runs
# auto-commit-session-work.sh once, as the last step of session align (see HARD
# RULE 2 in docs/workflow.md). Work an agent makes mid-session, after that one
# align, sits uncommitted in the working tree until the agent remembers to
# commit it by hand -- easy to forget, and exactly the state a mistaken hard
# reset (or session end) could destroy.
#
# This hook runs after every agent turn (Stop event) and, if the current
# directory is inside a session clone (never canonical -- both are structurally
# ordinary full clones, so the path is what distinguishes them), commits any
# dirty work via auto-commit-session-work.sh.
#
# Contract with the harness: never blocks the session from stopping and never
# fails it -- a hook hiccup degrades to "nothing committed", same failure mode
# as align-time auto-commit. All chatter goes to STDERR.
#
# Wire it up (consumer .claude/settings.json) with install-stop-autocommit-hook.sh.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=lib/session-clones.sh
source "${SCRIPT_DIR}/lib/session-clones.sh"

log() { printf '[stop-autocommit] %s\n' "$*" >&2; }

toplevel="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
[[ -n "$toplevel" ]] || exit 0
toplevel="$(readlink -f "$toplevel")"

# Only ever commit inside a session clone -- never canonical, never an
# unrelated repo the agent happened to be poking around in.
agent_session_under_clone_parent "$toplevel" || exit 0
# A detached worktree of a session clone is for running tests; leave it alone.
! _agent_session_is_test_worktree "$toplevel" || exit 0

if [[ -x "${SCRIPT_DIR}/auto-commit-session-work.sh" ]]; then
  bash "${SCRIPT_DIR}/auto-commit-session-work.sh" "$toplevel" >&2 || true
else
  log "auto-commit-session-work.sh missing or not executable at ${SCRIPT_DIR}; skipping"
fi

exit 0
