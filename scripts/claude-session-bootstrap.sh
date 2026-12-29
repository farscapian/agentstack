#!/usr/bin/env bash
# claude-session-bootstrap.sh -- SessionStart hook entrypoint for Claude Code.
#
# Guarantees the mandated AI git workflow step 1 (session align) happens
# deterministically, without relying on the agent reading CLAUDE.md prose:
#
#   - If already inside a session clone -> emit that path as context; do nothing.
#   - Else (in the canonical repo) -> reuse the newest existing Claude session
#     (safe fast-forward only, never destructive), or create one with 'agentstack new',
#     then emit its path as context so the agent works there, and add the
#     clone's parent to canonical's .claude/settings.local.json
#     permissions.additionalDirectories so the agent can read it unprompted.
#
# Contract with the harness: STDOUT carries ONLY the SessionStart additionalContext
# JSON. All tool chatter goes to STDERR (visible with `claude --debug`, never
# injected into the model context). The hook never fails the session -- any error
# degrades to "no context added".
#
# Wire it up (consumer .claude/settings.json) with install-session-start-hook.sh.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=lib/session-clones.sh
source "${SCRIPT_DIR}/lib/session-clones.sh"
# shellcheck source=lib/agentstack-config.sh
source "${SCRIPT_DIR}/lib/agentstack-config.sh"

log() { printf '[bootstrap] %s\n' "$*" >&2; }

# Emit a SessionStart additionalContext payload (JSON) on stdout, then exit 0.
# $1 is the context string; backslashes, quotes, and newlines are escaped.
emit_context() {
  local msg="$1" esc
  esc=${msg//\\/\\\\}
  esc=${esc//\"/\\\"}
  esc=${esc//$'\n'/\\n}
  printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' "$esc"
  exit 0
}

# Emit nothing (valid: no context added) and exit 0. Used for any non-consumer or
# error path so a hook hiccup never blocks or noisily fails the session.
emit_nothing() { exit 0; }

toplevel="$(git rev-parse --show-toplevel 2>/dev/null)" || emit_nothing
[[ -n "$toplevel" ]] || emit_nothing
toplevel="$(readlink -f "$toplevel")"

# In the shared clone itself: it stays on main, sessions work in worktrees of it.
if _agent_session_is_shared_clone "$toplevel"; then
  emit_context "agentstack: ${toplevel} is the shared agent clone; do not edit it directly. Ask the human to run 'agentstack new <branch> --claude' from canonical, then work in the worktree it creates."
fi

# Already in a session clone: confirm it, do not spawn another.
if agent_session_under_clone_parent "$toplevel"; then
  emit_context "agentstack: you are already in your Claude Code session clone at ${toplevel}. Work here (absolute paths); never edit the canonical repo. The human lands work with 'agentstack sync'."
fi

# In canonical (or an unrelated dir). Load consumer identity; a repo with no
# .agentstack.env (e.g. the template itself) is not a consumer -- do nothing.
agentstack_load_config "$toplevel" 2>/dev/null || emit_nothing
agentstack_apply_defaults 2>/dev/null || emit_nothing
canonical="$(readlink -f "$CANONICAL_LOCAL_REPO")"
origin="$(git -C "$canonical" remote get-url origin 2>/dev/null)" || emit_nothing
[[ -n "$origin" ]] || emit_nothing

# Reuse the newest existing Claude session for this repo, if any. Skip the shared
# clone and other agents' sessions: two agents must not share a working tree.
clone=""
while IFS= read -r _c; do
  _agent_session_is_shared_clone "$_c" && continue
  _kind="$(cat "$(_agent_session_gitdir "$_c")/agentstack-session-agent" 2>/dev/null || true)"
  [[ "$_kind" == grok || ( -z "$_kind" && "$_c" == *"/.grok/"* ) ]] && continue
  clone="$_c"
  break
done < <(agent_session_clones_list "$origin")
if [[ -n "$clone" ]]; then
  log "reusing newest session clone: ${clone}"
  # Safe fast-forward only when clean -- never hard-reset (would drop unlanded
  # commits or dirty work). ff-only cannot lose work; ignore failure (diverged/ahead).
  if [[ -z "$(git -C "$clone" status --porcelain 2>/dev/null)" ]]; then
    git -C "$clone" fetch --quiet local-sync main >&2 2>&1 || true
    if git -C "$clone" merge --ff-only local-sync/main >/dev/null 2>&1; then
      log "fast-forwarded ${clone} to canonical"
    else
      log "left ${clone} as-is (diverged/ahead or no local-sync)"
    fi
  else
    log "left ${clone} as-is (has uncommitted work)"
  fi
else
  branch="claude-$(date +%s)-$$"
  clone="${AGENTSTACK_SESSION_WORKTREES_DIR}/$(basename "$canonical")/${branch}"
  log "no Claude session found; creating ${clone}"
  if ! (cd "$canonical" && bash "${SCRIPT_DIR}/../agentstack.sh" new "$branch" --claude) >&2; then
    log "agentstack new failed; no context added"
    emit_nothing
  fi
fi

[[ -n "$clone" && -d "$clone" ]] || emit_nothing

# Grant the session read access to the clone without per-file permission
# prompts: the Claude Code session is rooted at canonical, so the clone sits
# outside its working directory. Record the clone's per-project parent (covers
# this clone and every later one for this project) in canonical's
# .claude/settings.local.json as permissions.additionalDirectories -- the
# settings form of /add-dir. settings.local.json is per-user and untracked; keep
# it out of git via .git/info/exclude in case no global ignore covers it.
# Best effort: needs jq, never fails the hook.
grant_clone_dir_access() {
  local dir="$1" settings="${canonical}/.claude/settings.local.json" tmp
  command -v jq >/dev/null 2>&1 || { log "jq not found; skipping additionalDirectories for ${dir}"; return 0; }
  mkdir -p "${canonical}/.claude" || return 0
  if ! git -C "$canonical" check-ignore -q .claude/settings.local.json 2>/dev/null; then
    printf '.claude/settings.local.json\n' >> "${canonical}/.git/info/exclude" 2>/dev/null || true
  fi
  [[ -s "$settings" ]] || printf '{}\n' > "$settings" || return 0
  if jq -e --arg d "$dir" '(.permissions.additionalDirectories // []) | index($d)' "$settings" >/dev/null 2>&1; then
    return 0
  fi
  tmp="$(mktemp "${settings}.XXXXXX")" || return 0
  if jq --arg d "$dir" '.permissions.additionalDirectories = ((.permissions.additionalDirectories // []) + [$d])' \
       "$settings" > "$tmp" 2>/dev/null; then
    mv "$tmp" "$settings" && log "added ${dir} to additionalDirectories in ${settings}"
  else
    rm -f "$tmp"
    log "could not update ${settings} (invalid JSON?); skipping additionalDirectories"
  fi
}
grant_clone_dir_access "$(dirname "$clone")"

finish=""
_branch="$(git -C "$clone" branch --show-current)"
if [[ -n "$_branch" && "$_branch" != main ]] && _agent_session_is_clone_worktree "$clone"; then
  finish="When a task is finished and committed, run in the clone: git rebase main && git -C $(_agent_session_repo_root "$clone") merge --ff-only ${_branch}. Never run agentstack commands yourself; they are for the human. "
fi
emit_context "agentstack: your Claude Code session clone is ready at ${clone}. Work there using ABSOLUTE paths -- never edit the canonical repo at ${canonical}. This is AI git workflow step 1 (session align), done for you. ${finish}Landing work in canonical is the human's step: agentstack sync."
