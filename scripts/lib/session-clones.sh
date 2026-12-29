#!/usr/bin/env bash
# session-clones.sh -- single source for agent session worktree discovery.
#
# All agentstack commands that need session worktrees MUST call agent_session_clones_list().
# Same function, same order everywhere (newest HEAD commit first; agentstack status #1).
# Worktrees are matched by git origin URL under AGENT_SESSION_CLONE_PARENT (any depth
# up to 6 path segments below each parent; no directory-naming scheme assumed).
#
# Layout created by 'agentstack new':
#   ~/.agentstack/clones/<repo>              the shared clone (one per canonical, on main)
#   ~/.agentstack/worktrees/<repo>/<branch>  one linked worktree of it per agent session
# A shared-clone worktree with a detached HEAD is a throwaway test worktree, not a
# session: it is never listed, synced, or auto-committed.
#
# Sessions the agents created themselves under ~/.claude/worktrees and
# ~/.grok/worktrees are discovered too: full clones, or linked worktrees of
# canonical (adopted, but their handoff is not supported). Consumer .agentstack
# submodule checkouts are excluded. Make such a session agentstack-aware with
# 'agentstack adopt'; list unrecognized ones with 'agentstack discover'.
#
# shellcheck shell=bash

AGENTSTACK_SHARED_CLONES_DIR="${HOME}/.agentstack/clones"
AGENTSTACK_SESSION_WORKTREES_DIR="${HOME}/.agentstack/worktrees"

_agent_session_clone_parents_default() {
  printf '%s:%s:%s:%s\n' \
    "$AGENTSTACK_SHARED_CLONES_DIR" \
    "$AGENTSTACK_SESSION_WORKTREES_DIR" \
    "${HOME}/.claude/worktrees" \
    "${HOME}/.grok/worktrees"
}

# Default AGENT_SESSION_CLONE_PARENT, and make sure agentstack's own dirs are always
# searched: a value written before 'agentstack new' existed lists only the agents' dirs.
agent_session_clone_parents_normalize() {
  local dir
  if [[ -z "${AGENT_SESSION_CLONE_PARENT:-}" ]]; then
    AGENT_SESSION_CLONE_PARENT=$(_agent_session_clone_parents_default)
  fi
  for dir in "$AGENTSTACK_SHARED_CLONES_DIR" "$AGENTSTACK_SESSION_WORKTREES_DIR"; do
    case ":${AGENT_SESSION_CLONE_PARENT}:" in
      *":${dir}:"*) ;;
      *) AGENT_SESSION_CLONE_PARENT="${AGENT_SESSION_CLONE_PARENT}:${dir}" ;;
    esac
  done
  export AGENT_SESSION_CLONE_PARENT
}
agent_session_clone_parents_normalize

# True if $1 resolves to a path under one of AGENT_SESSION_CLONE_PARENT's dirs.
# Shared by any hook entrypoint that must tell a session clone apart from
# canonical (both are ordinary full clones structurally -- only the path
# distinguishes them): claude-session-bootstrap.sh (SessionStart) and
# claude-stop-autocommit.sh (Stop).
agent_session_under_clone_parent() {
  local path parents base
  path="$(readlink -f "$1" 2>/dev/null)" || return 1
  [[ -n "$path" ]] || return 1
  parents="${AGENT_SESSION_CLONE_PARENT}"
  local IFS=:
  for base in $parents; do
    [[ -n "$base" ]] || continue
    base="$(readlink -f "$base" 2>/dev/null || echo "$base")"
    [[ "$path" == "$base" || "$path" == "$base"/* ]] && return 0
  done
  return 1
}

# Absolute git dir for a repo or worktree. For a linked git worktree (.git is a
# gitfile) this is <canonical>/.git/worktrees/<name>, NOT <path>/.git -- so agentstack
# markers (agentstack-session-init/-agent) must be read/written here, not under
# <path>/.git which is a file. Falls back to <path>/.git if git cannot resolve it.
_agent_session_gitdir() {
  git -C "$1" rev-parse --absolute-git-dir 2>/dev/null || printf '%s\n' "${1}/.git"
}

# True if $1 is a linked git worktree (of any repo).
_agent_session_is_linked_worktree() {
  case "$(_agent_session_gitdir "$1")" in
    */.git/worktrees/*) return 0 ;;
    *) return 1 ;;
  esac
}

# Root of the repo that owns $1's git data: the main worktree for a linked
# worktree, $1 itself for a full clone.
_agent_session_repo_root() {
  local common
  common=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  readlink -f "$(dirname "$common")"
}

# True if $1 is a linked worktree of a session clone ('agentstack new'). Its remotes
# belong to that clone, so the local-sync handoff works as for a full clone.
_agent_session_is_clone_worktree() {
  local root
  _agent_session_is_linked_worktree "$1" || return 1
  root=$(_agent_session_repo_root "$1") || return 1
  agent_session_under_clone_parent "$root"
}

# True if $1 is a linked worktree of CANONICAL, sharing its config/remotes -- so
# agentstack must NOT harden origin or push a local-sync handoff there.
_agent_session_shares_canonical() {
  _agent_session_is_linked_worktree "$1" && ! _agent_session_is_clone_worktree "$1"
}

# True if $1 is a shared clone itself (~/.agentstack/clones/<repo>).
_agent_session_is_shared_clone() {
  [[ "$(dirname "$(readlink -f "$1")")" == "$(readlink -f "$AGENTSTACK_SHARED_CLONES_DIR")" ]]
}

# True if $1 is a throwaway test worktree: a session-clone worktree, detached HEAD.
_agent_session_is_test_worktree() {
  _agent_session_is_clone_worktree "$1" && ! git -C "$1" symbolic-ref -q HEAD >/dev/null
}

# True for agent session worktree roots: a full clone (.git is a directory) or a
# linked git worktree (.git is a gitfile -> <repo>/.git/worktrees/<name>).
# Excludes test worktrees (see _agent_session_is_test_worktree), consumer .agentstack submodule checkouts (git dir is .git/modules/*)
# and any dir literally named .agentstack. Origin matching is enforced by the
# caller (agent_session_clones_list), so no directory-naming scheme is assumed.
_agent_session_clone_is_valid() {
  local candidate="$1"
  local gitdir

  candidate=$(readlink -f "$candidate")
  [[ -n "$candidate" && -d "$candidate" ]] || return 1
  [[ "$(basename "$candidate")" != ".agentstack" ]] || return 1
  [[ -e "${candidate}/.git" ]] || return 1

  # Resolve the real git dir to classify: full clone (.git dir), linked worktree
  # (.git/worktrees/<name>), or submodule checkout (.git/modules/<name> -- excluded).
  gitdir=$(git -C "$candidate" rev-parse --absolute-git-dir 2>/dev/null) || return 1
  case "$gitdir" in
    */.git/modules/*|*/.git/worktrees/*/modules/*) return 1 ;;
  esac
  ! _agent_session_is_test_worktree "$candidate"
}

# Session-age key for tiebreaking agent_session_clones_list (newest session first):
# the init-marker time, else a numeric worktree-dir basename, else the git-dir mtime.
# Resolves the real git dir so linked worktrees (.git is a gitfile) work too.
# Returns a single integer.
_agent_session_clone_sort_key() {
  local clone="$1"
  local v base gitdir marker
  gitdir=$(_agent_session_gitdir "$clone")
  marker="${gitdir}/agentstack-session-init"
  if [[ -f "$marker" ]]; then
    v=$(tr -d '[:space:]' < "$marker" 2>/dev/null)
    [[ "$v" =~ ^[0-9]+$ ]] && { printf '%s\n' "$v"; return 0; }
  fi
  base=$(basename "$clone")
  if [[ "$base" =~ ^[0-9]+$ ]]; then printf '%s\n' "$base"; return 0; fi
  stat -c %Y "$gitdir" 2>/dev/null || echo 0
}

# agent_session_clones_list WANT
#
# WANT: canonical git origin URL (exact string match to each worktree's origin remote).
# Prints absolute worktree paths, one per line, newest HEAD commit first. Deduped.
# Full clones and linked git worktrees; not nested .agentstack submodules. A shared
# clone is listed last: agents work in its worktrees, so it is never the primary (#1).
# Ties on commit time (e.g. all aligned to the same canonical HEAD) break by newest
# session, so agentstack status #1 is the active/most-recent worktree.
agent_session_clones_list() {
  local want="$1" parents base candidate got gitref
  declare -A seen=()
  local -a clones=()

  [[ -n "$want" ]] || return 0

  parents="${AGENT_SESSION_CLONE_PARENT:-$(_agent_session_clone_parents_default)}"
  local IFS=:
  for base in $parents; do
    [[ -n "$base" && -d "$base" ]] || continue
    # Match .git as a directory (full clone) OR a file (linked worktree gitfile).
    while IFS= read -r gitref; do
      [[ -n "$gitref" ]] || continue
      candidate=$(readlink -f "$(dirname "$gitref")")
      [[ -n "$candidate" ]] || continue
      [[ -n "${seen[$candidate]:-}" ]] && continue
      _agent_session_clone_is_valid "$candidate" || continue
      got=$(git -C "$candidate" remote get-url origin 2>/dev/null) || continue
      if [[ "$got" == "$want" ]]; then
        seen[$candidate]=1
        clones+=("$candidate")
      fi
    done < <(
      find "$base" -mindepth 1 -maxdepth 6 \( -type d -o -type f \) -name .git \
        ! -path '*/.git/*' -printf '%p\n' 2>/dev/null
    )
  done
  unset IFS

  [[ ${#clones[@]} -gt 0 ]] || return 0

  for candidate in "${clones[@]}"; do
    if _agent_session_is_shared_clone "$candidate"; then
      printf '0 0 %s\n' "$candidate"
      continue
    fi
    printf '%s %s %s\n' \
      "$(git -C "$candidate" log -1 --format=%ct HEAD 2>/dev/null || echo 0)" \
      "$(_agent_session_clone_sort_key "$candidate")" \
      "$candidate"
  done | sort -rn -k1,1 -k2,2 | awk '{print $3}'
}