#!/usr/bin/env bash
# Load .agentstack.env from a host project repo root.
# Sourced by init scripts; do not execute directly.

agentstack_load_config() {
  local start_dir="${1:-}"
  local dir config_file top

  if [[ -z "$start_dir" ]]; then
    start_dir="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
  fi
  dir="$(readlink -f "$start_dir")"
  # Never look above the git root: a checkout nested in a consumer (its .agentstack
  # submodule) must not pick up that consumer's .agentstack.env.
  top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || top=""
  [[ -n "$top" ]] && top="$(readlink -f "$top")"

  while [[ "$dir" != "/" ]]; do
    config_file="${dir}/.agentstack.env"
    if [[ -f "$config_file" ]]; then
      _agentstack_source_env "$config_file"
      AGENTSTACK_HOST_ROOT="$dir"
      AGENTSTACK_CONFIG_FILE="$config_file"
      return 0
    fi
    [[ "$dir" == "$top" ]] && break
    dir="$(dirname "$dir")"
  done

  agentstack_infer_config "$start_dir" && return 0
  return 1
}

# Source an env file, reading ACTIVE_GUARD_PGREP separately: an unquoted pattern
# such as consumer_repo (build|flash) is a syntax error if sourced directly.
_agentstack_source_env() {
  local file="$1" pattern
  # shellcheck source=/dev/null
  source <(grep -v '^[[:space:]]*ACTIVE_GUARD_PGREP=' "$file")
  pattern=$(sed -n 's/^[[:space:]]*ACTIVE_GUARD_PGREP=//p' "$file" | tail -n 1)
  pattern="${pattern%\"}"; pattern="${pattern#\"}"
  pattern="${pattern%\'}"; pattern="${pattern#\'}"
  # shellcheck disable=SC2034  # read by the init_*_session.sh callers
  ACTIVE_GUARD_PGREP="$pattern"
}

# Infer identity when .agentstack.env is missing (template repo or legacy clone).
# Session clones: prefer local-sync -> canonical; copy canonical .env when present.
# Template canonical: synthesize PROJECT_NAME and paths from the repo tree.
agentstack_infer_config() {
  local start_dir="${1:-}" dir canonical origin env_file

  [[ -n "$start_dir" ]] || return 1
  dir="$(readlink -f "$start_dir")"
  git -C "$dir" rev-parse --is-inside-work-tree &>/dev/null || return 1
  # A submodule checkout has no session identity of its own.
  [[ -z "$(git -C "$dir" rev-parse --show-superproject-working-tree 2>/dev/null)" ]] || return 1

  canonical=""
  if canonical=$(git -C "$dir" remote get-url local-sync 2>/dev/null); then
    [[ -d "$canonical" ]] || canonical=""
    [[ -n "$canonical" ]] && canonical="$(readlink -f "$canonical")"
  fi

  if [[ -n "$canonical" && -f "${canonical}/.agentstack.env" ]]; then
    _agentstack_source_env "${canonical}/.agentstack.env"
    AGENTSTACK_HOST_ROOT="$dir"
    AGENTSTACK_CONFIG_FILE="${canonical}/.agentstack.env"
    CANONICAL_LOCAL_REPO="$(readlink -f "$canonical")"
    return 0
  fi

  env_file="${dir}/.agentstack.env"
  if [[ -f "$env_file" ]]; then
    _agentstack_source_env "$env_file"
    AGENTSTACK_HOST_ROOT="$dir"
    AGENTSTACK_CONFIG_FILE="$env_file"
    return 0
  fi

  # Template repo (agentstack itself) or a worktree before agentstack adopt writes .env.
  if [[ -f "${dir}/scripts/init_grok_session.sh" && -d "${dir}/docs" ]]; then
    AGENTSTACK_HOST_ROOT="$dir"
    AGENTSTACK_CONFIG_FILE=""
    PROJECT_NAME="$(basename "$dir")"
    DISPLAY_NAME="$PROJECT_NAME"
    CANONICAL_LOCAL_REPO="$dir"
    ORIGIN_URL="$(git -C "$dir" remote get-url origin 2>/dev/null || true)"
    return 0
  fi

  if [[ -n "$canonical" && -f "${canonical}/scripts/init_grok_session.sh" \
        && -d "${canonical}/docs" ]]; then
    AGENTSTACK_HOST_ROOT="$dir"
    AGENTSTACK_CONFIG_FILE=""
    PROJECT_NAME="$(basename "$canonical")"
    DISPLAY_NAME="$PROJECT_NAME"
    CANONICAL_LOCAL_REPO="$canonical"
    ORIGIN_URL="$(git -C "$dir" remote get-url origin 2>/dev/null || true)"
    return 0
  fi

  return 1
}

agentstack_apply_defaults() {
  PROJECT_NAME="${PROJECT_NAME:-}"
  DISPLAY_NAME="${DISPLAY_NAME:-$PROJECT_NAME}"
  CANONICAL_LOCAL_REPO="${CANONICAL_LOCAL_REPO:-}"
  ORIGIN_URL="${ORIGIN_URL:-}"
  ACTIVE_GUARD_PGREP="${ACTIVE_GUARD_PGREP:-}"

  if [[ -z "$PROJECT_NAME" ]]; then
    echo "[ERR]  PROJECT_NAME not set in .agentstack.env" >&2
    return 1
  fi

  # Default the canonical repo to the host project root (where .agentstack.env
  # lives) -- no assumption about where the human keeps their checkouts. Override
  # by setting CANONICAL_LOCAL_REPO in .agentstack.env.
  if [[ -z "$CANONICAL_LOCAL_REPO" ]]; then
    CANONICAL_LOCAL_REPO="${AGENTSTACK_HOST_ROOT:-}"
  fi

  CANONICAL_LOCAL_REPO="$(cd "$CANONICAL_LOCAL_REPO" 2>/dev/null && pwd)" || {
    echo "[ERR]  CANONICAL_LOCAL_REPO not found: ${CANONICAL_LOCAL_REPO:-<unset>}" >&2
    return 1
  }

  # Colon-separated parent dirs under which agent session worktrees live -- the
  # agents' own defaults (~/.claude/worktrees, ~/.grok/worktrees). Single source of
  # truth for both the init scripts and agentstack's worktree discovery (which matches by
  # git origin URL -- no project-specific subdir naming assumed).
  AGENT_SESSION_CLONE_PARENT="${AGENT_SESSION_CLONE_PARENT:-${HOME}/.claude/worktrees:${HOME}/.grok/worktrees}"

  return 0
}

# Set GENERIC_GUIDANCE_DIR and PROJECT_GUIDANCE_DIR from host repo layout.
agentstack_resolve_guidance_paths() {
  local root="${1:-${AGENTSTACK_HOST_ROOT:-}}"

  [[ -n "$root" ]] || return 1

  # Generic guidance: the submodule's docs (consumer) or this template's own.
  # The nested/bare "agentstartstack" branches below detect genuinely old,
  # not-yet-migrated consumer layouts (pre-dating both the docs/ flattening
  # and the agentstartstack -> agentstack rename) -- they must keep matching
  # the literal old on-disk directory name, not today's brand.
  if [[ -d "${root}/.agentstartstack/agentstartstack" ]]; then
    GENERIC_GUIDANCE_DIR=".agentstartstack/agentstartstack"
  elif [[ -d "${root}/agentstartstack/agentstartstack" ]]; then
    GENERIC_GUIDANCE_DIR="agentstartstack/agentstartstack"
  elif [[ -d "${root}/docs" ]]; then
    GENERIC_GUIDANCE_DIR="docs"
  elif [[ -d "${root}/docs" ]]; then
    GENERIC_GUIDANCE_DIR="docs"
  elif [[ -d "${root}/agentstartstack" ]]; then
    GENERIC_GUIDANCE_DIR="agentstartstack"
  else
    echo "[ERR]  No agentstack guidance directory found under: $root" >&2
    return 1
  fi

  # Project-specific guidance SHALL live in docs/ (CANONICAL_LOCAL_REPO/docs).
  # The legacy name was agentstartstack/, which collides with the template and
  # confuses contributors; fall back to it only for not-yet-migrated consumers.
  if [[ -d "${root}/docs" ]]; then
    PROJECT_GUIDANCE_DIR="docs"
  elif [[ "$GENERIC_GUIDANCE_DIR" != "agentstartstack" && -d "${root}/agentstartstack" ]]; then
    PROJECT_GUIDANCE_DIR="agentstartstack"
  else
    PROJECT_GUIDANCE_DIR="docs"
  fi

  return 0
}

# Backstop for the bump-delta protocol: detect a pending agentstack reconcile
# even when no .agentstack-bump watch file is present -- e.g. agentstack publish
# deferred an action-bearing bump (it does not auto-commit those). Echoes the
# range "OLD..NEW" and returns 0 if the .agentstack submodule is behind its
# remote; returns 1 (no output) otherwise, including the template repo (no
# submodule) and offline.
agentstack_pending_reconcile() {
  local root="${1:-${AGENTSTACK_HOST_ROOT:-}}"
  local sub head upstream
  sub="${root}/.agentstack"

  [[ -e "${sub}/.git" ]] || return 1
  git -C "$sub" fetch -q origin main 2>/dev/null || return 1
  head=$(git -C "$sub" rev-parse HEAD 2>/dev/null) || return 1
  upstream=$(git -C "$sub" rev-parse origin/main 2>/dev/null) || return 1

  [[ "$head" != "$upstream" ]] || return 1
  if [[ -n "$(git -C "$sub" rev-list "${head}..${upstream}" 2>/dev/null)" ]]; then
    printf '%s..%s\n' "$head" "$upstream"
    return 0
  fi
  return 1
}

# True if commit $2 in repo $1 carries a CONSUMER-ACTION: line in its message.
agentstack_commit_has_consumer_action() {
  local repo="$1" sha="$2"
  git -C "$repo" log -1 --format='%B' "$sha" 2>/dev/null \
    | grep -q '^[[:space:]]*CONSUMER-ACTION:'
}

# Echo the newest (latest) producer commit in $2 that carries CONSUMER-ACTION:.
# $1 = path to .agentstack checkout; $2 = git revision range (e.g. OLD..NEW).
agentstack_latest_action_commit_in_range() {
  local sub="$1" range="$2" sha last=""

  [[ -n "$range" ]] || return 1
  while IFS= read -r sha; do
    [[ -n "$sha" ]] || continue
    if agentstack_commit_has_consumer_action "$sub" "$sha"; then
      last="$sha"
    fi
  done < <(git -C "$sub" log --reverse --format='%H' "$range" 2>/dev/null)

  [[ -n "$last" ]] && printf '%s\n' "$last"
}

# Read the consumer's CONSUMER-ACTION watermark (full SHA) from repo root.
# Echoes nothing and returns 1 when missing or invalid.
agentstack_read_action_seen() {
  local root="${1:-${AGENTSTACK_HOST_ROOT:-}}"
  local seen_file="${root}/.agentstack-action-seen" seen

  [[ -f "$seen_file" ]] || return 1
  seen=$(tr -d '[:space:]' < "$seen_file")
  [[ "$seen" =~ ^[0-9a-f]{40}$ ]] || return 1
  printf '%s\n' "$seen"
}

# After reconciling OLD..NEW, record the latest action-bearing producer commit.
# No-op when the delta has no CONSUMER-ACTION commits. Returns 0 either way.
agentstack_record_action_seen_from_delta() {
  local root="$1" old="$2" new="$3"
  local sub="${root}/.agentstack" latest

  [[ -e "${sub}/.git" ]] || return 1
  latest=$(agentstack_latest_action_commit_in_range "$sub" "${old}..${new}") || true
  [[ -n "$latest" ]] || return 0

  printf '%s\n' "$latest" > "${root}/.agentstack-action-seen"
  return 0
}

# Backstop: submodule pointer is current but CONSUMER-ACTION(s) after the recorded
# watermark were never performed (e.g. a pre-action-aware blind bump). Echoes
# "OLD..NEW" for the pending action delta and returns 0; returns 1 otherwise.
agentstack_pending_consumer_actions() {
  local root="${1:-${AGENTSTACK_HOST_ROOT:-}}"
  local sub="${root}/.agentstack" head seen seen_file range start

  [[ -e "${sub}/.git" ]] || return 1
  head=$(git -C "$sub" rev-parse HEAD 2>/dev/null) || return 1

  seen=""
  if seen_file=$(agentstack_read_action_seen "$root" 2>/dev/null); then
    seen="$seen_file"
  fi

  if [[ -n "$seen" ]]; then
    if ! git -C "$sub" cat-file -e "${seen}^{commit}" 2>/dev/null; then
      seen=""
    elif [[ "$seen" == "$head" ]]; then
      return 1
    elif ! git -C "$sub" merge-base --is-ancestor "$seen" "$head" 2>/dev/null; then
      seen=""
    else
      range="${seen}..${head}"
    fi
  fi

  if [[ -z "$seen" ]]; then
    start=$(git -C "$sub" rev-list --max-parents=0 HEAD 2>/dev/null | head -1) || return 1
    [[ -n "$start" ]] || return 1
    if [[ "$start" == "$head" ]]; then
      range="$head"
    else
      range="${start}..${head}"
    fi
  fi

  if ! git -C "$sub" log --format='%B' "$range" 2>/dev/null \
        | grep -q '^[[:space:]]*CONSUMER-ACTION:'; then
    return 1
  fi

  printf '%s\n' "$range"
  return 0
}

# True if any producer commit in range $2 (evaluated in the .agentstack
# submodule under root $1) carries a CONSUMER-ACTION: line. Returns 1 otherwise
# (including a missing submodule or unfetched range).
agentstack_range_has_consumer_action() {
  local root="$1" range="$2"
  local sub="${root}/.agentstack"

  [[ -n "$range" ]] || return 1
  [[ -e "${sub}/.git" ]] || return 1
  git -C "$sub" log --format='%B' "$range" 2>/dev/null \
    | grep -q '^[[:space:]]*CONSUMER-ACTION:'
}

# True if repo $1 is eligible for the Claude Code SessionStart bootstrap hook
# (has claude-session-bootstrap.sh under either the .agentstack submodule
# (consumer) or its own scripts/ (template self-install) -- same two layouts
# install-session-start-hook.sh accepts) but .claude/settings.json does not
# actually wire it. Catches consumers integrated before add-to-project.sh
# started calling the installer, and a settings.json that has the key but not
# a matching command (e.g. a stale/hand-edited hook). Returns 1 (nothing to
# flag) when the repo is not hook-eligible, the hook is already wired, or jq
# is unavailable to check reliably (avoid a false positive we cannot verify).
agentstack_missing_session_start_hook() {
  local root="${1:-${CANONICAL_LOCAL_REPO:-}}"
  local settings

  [[ -n "$root" ]] || return 1

  if [[ ! -x "${root}/.agentstack/scripts/claude-session-bootstrap.sh" \
        && ! -x "${root}/scripts/claude-session-bootstrap.sh" ]]; then
    return 1
  fi

  settings="${root}/.claude/settings.json"
  [[ -f "$settings" ]] || return 0

  command -v jq >/dev/null 2>&1 || return 1

  ! jq -e '[.hooks.SessionStart[]?.hooks[]?.command // empty] | any(test("claude-session-bootstrap\\.sh"))' \
      "$settings" >/dev/null 2>&1
}

# Same check as agentstack_missing_session_start_hook, for the Claude Code Stop
# auto-commit hook (claude-stop-autocommit.sh / install-stop-autocommit-hook.sh).
# Without it, session-clone work made after the one-time align-time auto-commit
# sits uncommitted until an agent remembers to commit it by hand.
agentstack_missing_stop_autocommit_hook() {
  local root="${1:-${CANONICAL_LOCAL_REPO:-}}"
  local settings

  [[ -n "$root" ]] || return 1

  if [[ ! -x "${root}/.agentstack/scripts/claude-stop-autocommit.sh" \
        && ! -x "${root}/scripts/claude-stop-autocommit.sh" ]]; then
    return 1
  fi

  settings="${root}/.claude/settings.json"
  [[ -f "$settings" ]] || return 0

  command -v jq >/dev/null 2>&1 || return 1

  ! jq -e '[.hooks.Stop[]?.hooks[]?.command // empty] | any(test("claude-stop-autocommit\\.sh"))' \
      "$settings" >/dev/null 2>&1
}

# Drop the .agentstack-bump watch file at repo root $1 so the pre-commit
# reminder keeps resurfacing on every commit until the agent reconciles and
# removes it (it never blocks the commit). This is the init-side backstop for a
# deferred action-bearing bump when there was no
# in-flight clone for agentstack publish to flag at publish time. Mirrors the writer in
# agentstack-aliases.sh (_agentstack_publish_flag_clone): excluded via .git/info/exclude so it
# never shows in git status, is never committed, and survives reset --hard +
# clean -fd. $2 is a one-line headline; $3 (optional) is extra guidance appended
# before the footer. No-op returning 1 if a watch file already exists.
agentstack_drop_bump_flag() {
  local root="$1" headline="$2" extra="${3:-}"
  local flag="${root}/.agentstack-bump"
  local exclude="${root}/.git/info/exclude"

  [[ -f "$flag" ]] && return 1
  # Full-clone worktrees have a .git directory; skip the exclude quietly on the
  # niche linked-worktree case (.git is a gitfile), where handoff is manual.
  if [[ -d "${root}/.git" ]]; then
    mkdir -p "${root}/.git/info"
    grep -qxF '/.agentstack-bump' "$exclude" 2>/dev/null \
      || printf '/.agentstack-bump\n' >> "$exclude"
  fi
  {
    printf '%s\n\n' "$headline"
    printf '%s\n' "Do NOT just bump the pointer. Read the producer commits you are adopting,"
    printf '%s\n' "reconcile this consumer (wrappers, hooks, docs, config), run every"
    printf '%s\n' "CONSUMER-ACTION in the delta, then commit and remove this file. Procedure:"
    printf '%s\n' "  docs/workflow.md -> \"The .agentstack-bump watch file\""
    [[ -n "$extra" ]] && printf '\n%s\n' "$extra"
    printf '\n%s\n' "Dropped by init_*_session.sh backstop at $(date -Is)."
  } > "$flag"
  return 0
}