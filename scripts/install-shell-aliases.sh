#!/usr/bin/env bash
# install-shell-aliases.sh -- idempotently install the thin agentstack() shell wrapper
# and its `agent` alias.
#
# Writes a managed block into ~/.bash_aliases that defines agentstack() -> bash scripts/agentstack.sh.
# All command logic lives in the repo (agentstack.sh + lib/agentstack-aliases.sh). Re-running replaces
# the managed block in place. Both init_*_session.sh call this; humans can run it directly.
#
# Machine-global and config-free: needs no .agentstack.env.
#
# Usage: install-shell-aliases.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/session-clones.sh
source "${SCRIPT_DIR}/lib/session-clones.sh"
AGENTSTACK_CLI="${SCRIPT_DIR}/agentstack.sh"

BEGIN_MARK="# >>> agentstack shell aliases >>>"
END_MARK="# <<< agentstack shell aliases <<<"

# Legacy marker from before the nut -> ask rename. A consumer that ran the old
# installer carries this orphaned block (defining nut/nutup/nutupyall); the new
# marker above differs, so a plain re-run would append the agentstack block and leave
# the stale nut block behind. Strip it whenever we install.
OLD_BEGIN_MARK="# >>> agentstartstack nut aliases >>>"
OLD_END_MARK="# <<< agentstartstack nut aliases <<<"

# Legacy marker from before the ass -> ask rename (same failure mode as the
# nut block above: a consumer that ran the old installer carries an orphaned
# ass() block under the old agentstartstack/ass marker). Strip it too.
PREV_BEGIN_MARK="# >>> agentstartstack ass aliases >>>"
PREV_END_MARK="# <<< agentstartstack ass aliases <<<"

# Legacy marker from before the ask -> agentstack rename: the orphaned ask()
# block points at the deleted scripts/ask.sh. Strip it too.
ASK_BEGIN_MARK="# >>> agentstack ask aliases >>>"
ASK_END_MARK="# <<< agentstack ask aliases <<<"

ALIASES_FILE="${HOME}/.bash_aliases"
BASHRC="${HOME}/.bashrc"

info() { printf '[INFO] %s\n' "$*"; }
ok()   { printf '[OK]   %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
err()  { printf '[ERR]  %s\n' "$*" >&2; exit 1; }

[[ -f "$AGENTSTACK_CLI" ]] || err "agentstack CLI not found: $AGENTSTACK_CLI"

_under_session_clone_parent() {
  local path="$1" parents base
  [[ -n "$path" ]] || return 1
  path="$(readlink -f "$path" 2>/dev/null || echo "$path")"
  parents="${AGENT_SESSION_CLONE_PARENT}"
  local IFS=:
  for base in $parents; do
    [[ -n "$base" ]] || continue
    base="$(readlink -f "$base" 2>/dev/null || echo "$base")"
    [[ "$path" == "$base" || "$path" == "$base"/* ]] && return 0
  done
  return 1
}

_project_roots_valid() {
  local roots="$1" r
  [[ -n "$roots" ]] || return 1
  local IFS=:
  for r in $roots; do
    [[ -n "$r" ]] || continue
    _under_session_clone_parent "$r" && return 1
  done
  return 0
}

detect_default_roots() {
  local super top roots canonical
  super="$(git -C "$SCRIPT_DIR" rev-parse --show-superproject-working-tree 2>/dev/null || true)"
  if [[ -n "$super" ]]; then
    roots="$(dirname "$(cd "$super" && pwd)")"
    _under_session_clone_parent "$roots" || { printf '%s\n' "$roots"; return 0; }
  fi
  top="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
  if [[ -n "$top" ]]; then
    roots="$(dirname "$(cd "$top" && pwd)")"
    if ! _under_session_clone_parent "$roots"; then
      printf '%s\n' "$roots"
      return 0
    fi
    canonical=$(git -C "$top" remote get-url local-sync 2>/dev/null || true)
    if [[ -n "$canonical" && -d "$canonical" ]]; then
      roots="$(dirname "$(readlink -f "$canonical")")"
      _under_session_clone_parent "$roots" || { printf '%s\n' "$roots"; return 0; }
    fi
  fi
  return 1
}

DEFAULT_ROOTS="$(detect_default_roots || true)"
if [[ -n "$DEFAULT_ROOTS" ]] && ! _project_roots_valid "$DEFAULT_ROOTS"; then
  warn "Computed AGENTSTACK_PROJECT_ROOTS is under a session-clone parent -- ignoring: ${DEFAULT_ROOTS}"
  DEFAULT_ROOTS=""
fi
if [[ -z "$DEFAULT_ROOTS" && -n "${AGENTSTACK_PROJECT_ROOTS:-}" ]] \
   && _project_roots_valid "${AGENTSTACK_PROJECT_ROOTS}"; then
  DEFAULT_ROOTS="${AGENTSTACK_PROJECT_ROOTS}"
fi

resolve_agentstack_cli() {
  local roots r cand parents base in_clone=0
  roots="${AGENTSTACK_PROJECT_ROOTS:-$DEFAULT_ROOTS}"
  local IFS=:
  for r in $roots; do
    [[ -n "$r" ]] || continue
    cand="${r}/agentstack/scripts/agentstack.sh"
    [[ -f "$cand" ]] && { readlink -f "$cand"; return 0; }
  done
  parents="${AGENT_SESSION_CLONE_PARENT}"
  for base in $parents; do
    [[ -n "$base" ]] || continue
    [[ "$SCRIPT_DIR" == "$base"/* ]] && { in_clone=1; break; }
  done
  [[ "$in_clone" == 0 ]] && { readlink -f "$AGENTSTACK_CLI"; return 0; }
  return 1
}

AGENTSTACK_CLI_PATH="$(resolve_agentstack_cli || true)"
[[ -n "$AGENTSTACK_CLI_PATH" ]] || err "Cannot resolve agentstack.sh from a non-clone checkout. Run from canonical agentstack or set AGENTSTACK_PROJECT_ROOTS."

tmp="$(mktemp "${TMPDIR:-/tmp}/agentstack-cli.XXXXXX")"
trap 'rm -f "$tmp"' EXIT

{
  printf '%s\n' "$BEGIN_MARK"
  printf '%s\n' "# Managed by agentstack scripts/install-shell-aliases.sh -- do not edit."
  printf '%s\n' "# Thin wrapper: agentstack() -> bash scripts/agentstack.sh (all logic in the repo)."
  if [[ -n "$DEFAULT_ROOTS" ]] && _project_roots_valid "$DEFAULT_ROOTS"; then
    printf '%s\n' "# Default project-roots search path (computed at install time)."
    printf ': "${AGENTSTACK_PROJECT_ROOTS:=%s}"\n' "$DEFAULT_ROOTS"
    printf '%s\n' "export AGENTSTACK_PROJECT_ROOTS"
  fi
  printf '%s\n' ": \"\${AGENTSTACK_CLI:=$AGENTSTACK_CLI_PATH}\""
  printf '%s\n' "agentstack() { bash \"\${AGENTSTACK_CLI}\" \"\$@\"; }"
  printf '%s\n' "alias agent=agentstack"
  printf '%s\n' "$END_MARK"
} > "$tmp"

# Purge the orphaned pre-rename nut block if present (idempotent: no-op when absent).
if [[ -f "$ALIASES_FILE" ]] && grep -qF "$OLD_BEGIN_MARK" "$ALIASES_FILE"; then
  stripped="$(mktemp "${TMPDIR:-/tmp}/agentstack-cli-strip.XXXXXX")"
  trap 'rm -f "$tmp" "$stripped"' EXIT
  awk -v b="$OLD_BEGIN_MARK" -v e="$OLD_END_MARK" '
    $0 == b { skip=1; next }
    $0 == e { skip=0; next }
    skip != 1 { print }
  ' "$ALIASES_FILE" > "$stripped"
  cat "$stripped" > "$ALIASES_FILE"
  rm -f "$stripped"
  ok "Removed legacy 'nut' alias block from ${ALIASES_FILE}"
fi

# Purge the orphaned pre-rename ass block if present (idempotent: no-op when absent).
if [[ -f "$ALIASES_FILE" ]] && grep -qF "$PREV_BEGIN_MARK" "$ALIASES_FILE"; then
  stripped="$(mktemp "${TMPDIR:-/tmp}/agentstack-cli-strip.XXXXXX")"
  trap 'rm -f "$tmp" "$stripped"' EXIT
  awk -v b="$PREV_BEGIN_MARK" -v e="$PREV_END_MARK" '
    $0 == b { skip=1; next }
    $0 == e { skip=0; next }
    skip != 1 { print }
  ' "$ALIASES_FILE" > "$stripped"
  cat "$stripped" > "$ALIASES_FILE"
  rm -f "$stripped"
  ok "Removed legacy 'ass' alias block from ${ALIASES_FILE}"
fi

# Purge the orphaned pre-rename ask block if present (idempotent: no-op when absent).
if [[ -f "$ALIASES_FILE" ]] && grep -qF "$ASK_BEGIN_MARK" "$ALIASES_FILE"; then
  stripped="$(mktemp "${TMPDIR:-/tmp}/agentstack-cli-strip.XXXXXX")"
  trap 'rm -f "$tmp" "$stripped"' EXIT
  awk -v b="$ASK_BEGIN_MARK" -v e="$ASK_END_MARK" '
    $0 == b { skip=1; next }
    $0 == e { skip=0; next }
    skip != 1 { print }
  ' "$ALIASES_FILE" > "$stripped"
  cat "$stripped" > "$ALIASES_FILE"
  rm -f "$stripped"
  ok "Removed legacy 'ask' alias block from ${ALIASES_FILE}"
fi

if [[ -f "$ALIASES_FILE" ]] && grep -qF "$BEGIN_MARK" "$ALIASES_FILE"; then
  merged="$(mktemp "${TMPDIR:-/tmp}/agentstack-cli-merged.XXXXXX")"
  trap 'rm -f "$tmp" "$merged"' EXIT
  awk -v b="$BEGIN_MARK" -v e="$END_MARK" -v blockfile="$tmp" '
    $0 == b { while ((getline line < blockfile) > 0) print line; close(blockfile); skip=1; next }
    $0 == e { skip=0; next }
    skip != 1 { print }
  ' "$ALIASES_FILE" > "$merged"
  cat "$merged" > "$ALIASES_FILE"
  rm -f "$merged"
  ok "Updated managed agentstack block in ${ALIASES_FILE}"
else
  [[ -s "$ALIASES_FILE" ]] && printf '\n' >> "$ALIASES_FILE"
  cat "$tmp" >> "$ALIASES_FILE"
  ok "Added managed agentstack block to ${ALIASES_FILE}"
fi

if awk -v b="$BEGIN_MARK" -v e="$END_MARK" '
    $0 == b { skip=1; next } $0 == e { skip=0; next }
    skip != 1 && /(^|[^_[:alnum:]])(nut|nutup|nutupyall|ass|assup|assitup|ask)[[:space:]]*\(\)/ { found=1 }
    END { exit(found ? 0 : 1) }
  ' "$ALIASES_FILE"; then
  warn "Legacy nut/ass/ask wrappers remain outside the managed block in ${ALIASES_FILE}"
  warn "  Delete them so only agentstack() and its agent alias are defined."
fi

SRC_LINE='[ -f ~/.bash_aliases ] && . ~/.bash_aliases'
if [[ -f "$BASHRC" ]] && grep -qE '(^|[^#]).*\.bash_aliases' "$BASHRC"; then
  info "${BASHRC} already sources ~/.bash_aliases"
else
  {
    printf '%s\n' "$BEGIN_MARK"
    printf '%s\n' "$SRC_LINE"
    printf '%s\n' "$END_MARK"
  } >> "$BASHRC"
  ok "Added ~/.bash_aliases sourcing to ${BASHRC}"
fi

echo ""
info "Done. Load the updated alias with:"
info "  source ~/.bashrc"