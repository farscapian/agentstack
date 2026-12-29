#!/usr/bin/env bash
# agentstack-aliases.sh -- agentstack CLI implementation library (sourced by agentstack.sh).
#
# Command entry point: agentstack.sh (repo root). install-shell-aliases.sh installs a thin
# agentstack() wrapper only. docs/agentstack.md documents usage.
#
# shellcheck shell=bash

# Retired names -- clear if still loaded in this shell.
unset -f land s2s s2ps s2is push dropit assup assupyall assitup 2>/dev/null

#
# Single source of truth for the human-side git-handoff aliases. Installed into
# the human's shell by install-shell-aliases.sh (which both init_*_session.sh
# call); do not execute directly -- it is meant to be sourced. agentstack.md documents
# usage and points here; edit this file, then re-run install-shell-aliases.sh.
#
# shellcheck shell=bash

# Retired names -- clear if still loaded in this shell.
unset -f land s2s s2ps s2is push 2>/dev/null

# Shared CLI logging (docs/cli.md, conventions.md -- Script output).
_AGENTSTACK_ALIASES_LIB_DIR=$(
  cd "$(dirname "${BASH_SOURCE[0]}")" && pwd
)
# shellcheck source=session-clones.sh
source "${_AGENTSTACK_ALIASES_LIB_DIR}/session-clones.sh"
# AGENT_SESSION_CLONE_PARENT comes from session-clones.sh (agents' worktree roots).
# Override AGENT_SESSION_CLONE_PARENT before sourcing agentstack-aliases to customize discovery.
# Set before sourcing: cli-log.sh fills in its own default prefix when unset.
: "${AGENTSTACK_CLI_LOG_PREFIX:=agentstack}"
# shellcheck source=cli-log.sh
source "${_AGENTSTACK_ALIASES_LIB_DIR}/cli-log.sh"

_AGENTSTACK_REPO_ROOT="$(cd "${_AGENTSTACK_ALIASES_LIB_DIR}/../.." && pwd)"
_AGENTSTACK_HELP_DIR="${_AGENTSTACK_REPO_ROOT}/docs/help"

# Print a help menu from docs/help/ (external .txt files).
_agentstack_cat_help() {
  local file="${_AGENTSTACK_HELP_DIR}/$1"
  if [[ ! -f "$file" ]]; then
    _agentstack_err "agentstack: help file missing: ${file}"
    return 1
  fi
  cat "$file"
  # Ensure help menus end with a newline (prompt-friendly in the terminal).
  if [[ -s "$file" ]] && [[ -n $(tail -c 1 "$file" | tr -d '\n') ]]; then
    printf '\n'
  fi
}

_agentstack_help_requested() {
  case "${1:-}" in
    help|-h|--help) return 0 ;;
    *) return 1 ;;
  esac
}

_agentstack_main_usage() { _agentstack_cat_help agentstack.txt; }
agentstack_help_sync() { _agentstack_cat_help agentstack-sync.txt; }
agentstack_help_sync_all() { _agentstack_cat_help agentstack-sync-all.txt; }
agentstack_help_new() { _agentstack_cat_help agentstack-new.txt; }
agentstack_help_adopt() { _agentstack_cat_help agentstack-adopt.txt; }
agentstack_help_discover() { _agentstack_cat_help agentstack-discover.txt; }
agentstack_help_list() { _agentstack_cat_help agentstack-list.txt; }
agentstack_help_status() { _agentstack_cat_help agentstack-status.txt; }
agentstack_help_info() { _agentstack_cat_help agentstack-info.txt; }
agentstack_help_drop() { _agentstack_cat_help agentstack-drop.txt; }
agentstack_help_up() { _agentstack_cat_help agentstack-up.txt; }
agentstack_help_up_trim() { _agentstack_cat_help agentstack-up-trim.txt; }
agentstack_help_publish() { _agentstack_cat_help agentstack-publish.txt; }

# agentstack help <topic> and agentstack help <parent> <nested> (agentstack.sh entry).
agentstack_help_topic() {
  local topic="${1:-}" nested="${2:-}"
  case "$topic" in
    ""|agentstack|agent|handoff) _agentstack_main_usage ;;
    sync)
      if [[ "$nested" == all ]]; then
        agentstack_help_sync_all
      else
        agentstack_help_sync
      fi
      ;;
    up)
      case "$nested" in
        trim) agentstack_help_up_trim ;;
        *) agentstack_help_up ;;
      esac
      ;;
    publish) agentstack_help_publish ;;
    new) agentstack_help_new ;;
    adopt) agentstack_help_adopt ;;
    discover) agentstack_help_discover ;;
    list) agentstack_help_list ;;
    status) agentstack_help_status ;;
    info) agentstack_help_info ;;
    drop) agentstack_help_drop ;;
    trim) agentstack_help_up_trim ;;
    *)
      _agentstack_err "agentstack: unknown help topic: ${topic} (try: agentstack help)"
      return 1
      ;;
  esac
}

_agentstack_info()   { _as_cli_info "$@"; }
_agentstack_ok()     { _as_cli_ok "$@"; }
_agentstack_warn()   { _as_cli_warn "$@"; }
_agentstack_err()    { _as_cli_err "$@"; }
_agentstack_debug()  { _as_cli_debug "$@"; }
_agentstack_infof()  { _as_cli_infof "$@"; }
_agentstack_okf()    { _as_cli_okf "$@"; }
_agentstack_warnf()  { _as_cli_warnf "$@"; }
_agentstack_errf()   { _as_cli_errf "$@"; }
_agentstack_debugf() { _as_cli_debugf "$@"; }


# True if $1 lies under any AGENT_SESSION_CLONE_PARENT entry (session clones must
# not be used as AGENTSTACK_PROJECT_ROOTS -- canonical repos live elsewhere).
_agentstack_under_session_clone_parent() {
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

# Refuse when pwd is inside an agent session clone. agentstack sync / agentstack up /
# agentstack publish / agentstack adopt land or push work and are human-only, run from the
# canonical local repo (docs/agentstack.md, docs/workflow.md HARD RULES) -- agents
# must never run them, even by accident from their own worktree.
_agentstack_guard_human_only() {
  local label="$1" here
  here=$(git rev-parse --show-toplevel 2>/dev/null) || return 0
  here=$(readlink -f "$here")
  _agentstack_under_session_clone_parent "$here" || return 0
  _agentstack_err "${label}: refuses to run from an agent session clone"
  _agentstack_err "${label}:   pwd: ${here}"
  _agentstack_err "${label}:   this is a human-only command -- run it from the canonical local repo"
  return 1
}

# True if colon-separated $1 is a valid AGENTSTACK_PROJECT_ROOTS value.
_agentstack_project_roots_valid() {
  local roots="$1" r
  [[ -n "$roots" ]] || return 1
  local IFS=:
  for r in $roots; do
    [[ -n "$r" ]] || continue
    _agentstack_under_session_clone_parent "$r" && return 1
  done
  return 0
}

_agentstack_guard_project_roots() {
  local roots="${AGENTSTACK_PROJECT_ROOTS:-}"
  [[ -n "$roots" ]] || return 0
  _agentstack_project_roots_valid "$roots" && return 0
  printf 'agentstack: AGENTSTACK_PROJECT_ROOTS must not point under AGENT_SESSION_CLONE_PARENT (%s)\n' \
    "$roots" >&2
  printf 'agentstack:   export AGENTSTACK_PROJECT_ROOTS to the dir holding canonical checkouts (e.g. ~/Sync/mini_projects)\n' >&2
  printf 'agentstack:   then re-run scripts/install-shell-aliases.sh and source ~/.bashrc\n' >&2
  return 1
}

_agentstack_guard_project_roots || true

# agentstack -- local-sync handoff between agent session worktrees and the canonical repo.
#
# Usage:
#   agentstack sync         # local-sync a session worktree's commits into canonical
#   agentstack sync -f      # handoff only from a session worktree initialized after last agentstack sync
#   agentstack sync all     # align every session worktree behind canonical
#   agentstack_publish      # publish agentstack, then refresh consumer submodules
#
# Timestamp markers (machine-local, under .git/):
#   canonical:  .git/agentstack-ask-last      (unix time; set after each handoff)
#   session:    .git/agentstack-session-init  (unix time; set by init_*_session.sh)

# Locate a canonical repo named "$1" under any of AGENTSTACK_PROJECT_ROOTS
# (colon-separated dirs that hold repo checkouts as <root>/<name>). No location
# is assumed -- if the var is empty, name-based lookup fails (pwd-based agentstack still
# works). install-shell-aliases.sh seeds a default from the install location.
_agentstack_sync_root() {
  local repo_name="$1"
  local roots="${AGENTSTACK_PROJECT_ROOTS:-}"
  local root
  local IFS=:

  [[ -n "$roots" ]] || return 1
  _agentstack_project_roots_valid "$roots" || return 1
  for root in $roots; do
    [[ -n "$root" ]] || continue
    if [[ -d "${root}/${repo_name}/.git" ]]; then
      printf '%s/%s\n' "$root" "$repo_name"
      return 0
    fi
  done

  return 1
}

# Consumer repo name -> session clones (via agent_session_clones_list).
_agentstack_session_clones_for_consumer() {
  local name="$1" canonical origin
  canonical=$(_agentstack_sync_root "$name") || return 0
  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || return 0
  agent_session_clones_list "$origin"
}

# Resolve canonical local repo from a session clone path.
_agentstack_sync_target_from_worktree() {
  local wt="$1" origin roots root candidate got

  if git -C "$wt" remote get-url local-sync &>/dev/null 2>&1; then
    readlink -f "$(git -C "$wt" remote get-url local-sync)"
    return 0
  fi

  # Fallback (no local-sync remote): match this clone's origin URL against the
  # canonical repos under AGENTSTACK_PROJECT_ROOTS -- no path-name assumption.
  origin=$(git -C "$wt" remote get-url origin 2>/dev/null) || return 1
  roots="${AGENTSTACK_PROJECT_ROOTS:-}"
  [[ -n "$roots" ]] || return 1
  local IFS=:
  for root in $roots; do
    [[ -n "$root" ]] || continue
    for candidate in "$root"/*/; do
      [[ -d "${candidate}.git" ]] || continue
      got=$(git -C "$candidate" remote get-url origin 2>/dev/null) || continue
      [[ "$got" == "$origin" ]] && { readlink -f "${candidate%/}"; return 0; }
    done
  done

  return 1
}

# Block while long-running repo tools are active on the canonical local repo.
_agentstack_guard_active_sessions() {
  local sync_target="$1"

  # Consumers opt in via ACTIVE_GUARD_PGREP in the canonical .agentstack.env.
  # Read it with sed rather than sourcing so an unquoted pattern such as
  # consumer_repo (build|flash) does not break the env parse.
  local env_file="${sync_target}/.agentstack.env" pattern
  [[ -f "$env_file" ]] || return 0
  pattern=$(sed -n 's/^[[:space:]]*ACTIVE_GUARD_PGREP=//p' "$env_file" | tail -n 1)
  pattern="${pattern%\"}"; pattern="${pattern#\"}"
  pattern="${pattern%\'}"; pattern="${pattern#\'}"
  [[ -n "$pattern" ]] || return 0
  if pgrep -af "$pattern" >/dev/null 2>&1; then
    echo "agentstack: ${sync_target##*/} is running -- wait for it to finish" >&2
    return 1
  fi

  return 0
}

# Percent-encode a path for Grok session dirs (~/.grok/sessions/<encoded>/).
_agentstack_path_urlencode() {
  python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1" 2>/dev/null
}

# Running Grok session UUIDs bound to this clone (one per line).
_agentstack_grok_running_session_ids_for_clone() {
  local clone="$1" encoded base entry sid
  clone=$(readlink -f "$clone")
  encoded=$(_agentstack_path_urlencode "$clone") || return 1
  [[ -n "$encoded" ]] || return 1
  base="${HOME}/.grok/sessions/${encoded}"
  [[ -d "$base" ]] || return 0
  for entry in "$base"/*; do
    [[ -d "$entry" ]] || continue
    sid=$(basename "$entry")
    [[ "$sid" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]] || continue
    pgrep -f "^grok --resume ${sid}\$" >/dev/null 2>&1 && printf '%s\n' "$sid"
  done
}

# True when a Claude Code process has cwd under the clone.
_agentstack_claude_running_on_clone() {
  local clone="$1" pid cwd
  clone=$(readlink -f "$clone")
  while IFS= read -r pid; do
    [[ -n "$pid" && "$pid" =~ ^[0-9]+$ ]] || continue
    cwd=$(readlink -f "/proc/${pid}/cwd" 2>/dev/null) || continue
    [[ "$cwd" == "$clone" || "$cwd" == "${clone}/"* ]] && return 0
  done < <(pgrep -x claude 2>/dev/null || true)
  return 1
}

# When an agent session is open on clone: print detail and return 0. Else return 1.
_agentstack_clone_active_agent_session_detail() {
  local clone="$1" kind sid
  local -a sids=()
  clone=$(readlink -f "$clone")
  kind=$(_agentstack_session_agent_kind "$clone")

  if [[ "$kind" == grok || "$kind" == "?" ]]; then
    mapfile -t sids < <(_agentstack_grok_running_session_ids_for_clone "$clone")
    if [[ ${#sids[@]} -gt 0 ]]; then
      sid="${sids[0]}"
      printf 'grok session %s is still open -- quit or close that session first\n' "$sid"
      return 0
    fi
  fi

  if [[ "$kind" == claude || "$kind" == "?" ]]; then
    if _agentstack_claude_running_on_clone "$clone"; then
      printf 'claude session is still open on this clone -- quit or close that session first\n'
      return 0
    fi
  fi

  return 1
}

# Unix time when init_*_session.sh last aligned this clone (or git-dir mtime fallback).
_agentstack_session_init_time() {
  local clone="$1" gitdir marker
  gitdir=$(_agent_session_gitdir "$clone")
  marker="${gitdir}/agentstack-session-init"

  if [[ -f "$marker" ]]; then
    tr -d '[:space:]' < "$marker"
    return 0
  fi

  stat -c %Y "$gitdir" 2>/dev/null || echo 0
}

# Parse agentstack / agentstack up args: optional -f/--force, --stashes, --session-clone=<n>,
# --sync, -h/--help. Pwd-oriented (no repo name).
# Sets _AGENTSTACK_PARSE_FORCE (0|1), _AGENTSTACK_PARSE_STASHES (0|1), _AGENTSTACK_PARSE_SYNC (0|1),
# _AGENTSTACK_PARSE_FROM_CLONE (agentstack list index, or empty).
_agentstack_parse_args() {
  _AGENTSTACK_PARSE_FORCE=0
  _AGENTSTACK_PARSE_STASHES=0
  _AGENTSTACK_PARSE_SYNC=0
  _AGENTSTACK_PARSE_FROM_CLONE=""
  _AGENTSTACK_PARSE_HELP=0

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -f|--force)
        _AGENTSTACK_PARSE_FORCE=1
        ;;
      --stashes)
        _AGENTSTACK_PARSE_STASHES=1
        ;;
      --session-clone=*)
        _AGENTSTACK_PARSE_FROM_CLONE="${1#*=}"
        if [[ ! "$_AGENTSTACK_PARSE_FROM_CLONE" =~ ^[1-9][0-9]*$ ]]; then
          _agentstack_err "agentstack sync: --session-clone needs a session number from 'agentstack list' (e.g. --session-clone=1)"
          return 1
        fi
        ;;
      --session-clone)
        _agentstack_err "agentstack sync: --session-clone needs a session number from 'agentstack list' (e.g. --session-clone=1)"
        return 1
        ;;
      --sync)
        _AGENTSTACK_PARSE_SYNC=1
        ;;
      -h|--help|help)
        _AGENTSTACK_PARSE_HELP=1
        return 0
        ;;
      -*)
        echo "agentstack sync: unknown option: $1 (try: agentstack sync help)" >&2
        return 1
        ;;
      *)
        _agentstack_err "agentstack sync: unexpected argument: $1 (pwd-oriented -- cd to the repo first)"
        return 1
        ;;
    esac
    shift
  done

  if [[ -n "$_AGENTSTACK_PARSE_FROM_CLONE" ]] \
      && [[ "$_AGENTSTACK_PARSE_FORCE" == 1 || "$_AGENTSTACK_PARSE_STASHES" == 1 ]]; then
    _agentstack_err "agentstack sync: --session-clone cannot be combined with -f/--force or --stashes"
    return 1
  fi

  return 0
}

# Echo "ahead behind" for clone HEAD vs canonical main (after local-sync fetch).
_agentstack_clone_canonical_ahead_behind() {
  local clone="$1" canonical="$2" behind ahead clone_head can_head

  _agentstack_ensure_local_sync_remote "$clone" "$canonical"
  git -C "$clone" fetch -q local-sync main 2>/dev/null || true
  if read -r behind ahead _ < <(git -C "$clone" rev-list --left-right --count local-sync/main...HEAD 2>/dev/null); then
    printf '%s %s\n' "$ahead" "$behind"
    return 0
  fi
  clone_head=$(git -C "$clone" rev-parse main 2>/dev/null) || { printf '? ?\n'; return 0; }
  can_head=$(git -C "$canonical" rev-parse main 2>/dev/null) || { printf '? ?\n'; return 0; }
  ahead=$(git -C "$canonical" rev-list --count "${can_head}..${clone_head}" 2>/dev/null || printf '?')
  behind=$(git -C "$canonical" rev-list --count "${clone_head}..${can_head}" 2>/dev/null || printf '?')
  printf '%s %s\n' "$ahead" "$behind"
}

# Echo how many commits on canonical main are not in the clone's main.
_agentstack_clone_behind_canonical() {
  local clone="$1" canonical="$2" _ahead behind
  read -r _ahead behind < <(_agentstack_clone_canonical_ahead_behind "$clone" "$canonical")
  printf '%s\n' "$behind"
}

# Echo "ahead behind" commit counts for $1's HEAD vs origin/main (after fetch).
_agentstack_origin_ahead_behind() {
  local repo="$1" behind ahead

  git -C "$repo" fetch -q origin main 2>/dev/null || true
  if read behind ahead _ < <(git -C "$repo" rev-list --left-right --count origin/main...HEAD 2>/dev/null); then
    printf '%s %s\n' "$ahead" "$behind"
    return 0
  fi
  printf '? ?\n'
}

_agentstack_status_notes() {
  local path="$1" pwd_here="$2"
  local -a notes=()

  [[ "$(readlink -f "$path")" == "$pwd_here" ]] && notes+=("pwd")
  read -r _st_ahead _st_behind < <(_agentstack_origin_ahead_behind "$path") || true
  [[ "${_st_ahead:-0}" -gt 0 && "${_st_behind:-0}" -gt 0 ]] && notes+=("diverged")
  (IFS=', '; echo "${notes[*]}")
}

# Uncommitted work in the clone not yet in canonical (- or dirty).
_agentstack_status_wip_column() {
  local clone="$1"
  if _agentstack_clone_has_dirty_worktree "$clone"; then
    printf 'dirty'
  else
    printf '-'
  fi
}

# Column layout: # agent wip [-->] | canonical ahead/behind | origin ahead/behind | path
# --> (after wip): the clone has commits on main for agentstack sync to hand off.
# Group title row shows canonical (SHA) --> origin/main (SHA); ahead columns align
# under those words (gap computed from label widths).
_AGENTSTACK_STATUS_PREFIX_W=27
_AGENTSTACK_STATUS_CAN_AHEAD_W=6
_AGENTSTACK_STATUS_CAN_BEHIND_W=6
_AGENTSTACK_STATUS_ORIG_AHEAD_W=6
_AGENTSTACK_STATUS_ORIG_BEHIND_W=6
_AGENTSTACK_STATUS_COUNT_SEP='------'
_AGENTSTACK_STATUS_ARROW_SEP='   -->   '
_AGENTSTACK_STATUS_CAN_LABEL=''
_AGENTSTACK_STATUS_ORIG_LABEL=''
_AGENTSTACK_STATUS_ORIG_GAP=4
_AGENTSTACK_STATUS_PATH_GAP=2
_AGENTSTACK_STATUS_PATH_MARGIN=2

_agentstack_status_table_layout() {
  local can_head="$1" origin_head="$2"
  local can_len arrow_len orig_len count_block_end path_start
  _AGENTSTACK_STATUS_CAN_LABEL="canonical (${can_head})"
  _AGENTSTACK_STATUS_ORIG_LABEL="origin/main (${origin_head})"
  can_len=${#_AGENTSTACK_STATUS_CAN_LABEL}
  arrow_len=${#_AGENTSTACK_STATUS_ARROW_SEP}
  orig_len=${#_AGENTSTACK_STATUS_ORIG_LABEL}
  _AGENTSTACK_STATUS_ORIG_GAP=$((can_len + arrow_len - _AGENTSTACK_STATUS_CAN_AHEAD_W - 1 - _AGENTSTACK_STATUS_CAN_BEHIND_W))
  if [[ "$_AGENTSTACK_STATUS_ORIG_GAP" -lt 1 ]]; then
    _AGENTSTACK_STATUS_ORIG_GAP=1
  fi
  count_block_end=$((_AGENTSTACK_STATUS_PREFIX_W
    + _AGENTSTACK_STATUS_CAN_AHEAD_W + 1 + _AGENTSTACK_STATUS_CAN_BEHIND_W
    + _AGENTSTACK_STATUS_ORIG_GAP
    + _AGENTSTACK_STATUS_ORIG_AHEAD_W + 1 + _AGENTSTACK_STATUS_ORIG_BEHIND_W))
  path_start=$((_AGENTSTACK_STATUS_PREFIX_W + can_len + arrow_len + orig_len + _AGENTSTACK_STATUS_PATH_MARGIN))
  _AGENTSTACK_STATUS_PATH_GAP=$((path_start - count_block_end))
  if [[ "$_AGENTSTACK_STATUS_PATH_GAP" -lt 2 ]]; then
    _AGENTSTACK_STATUS_PATH_GAP=2
  fi
}

# Left cols (# agent wip sync) then pad to PREFIX_W before count columns.
_agentstack_status_format_left_cols() {
  printf '%-3s %-7s %-7s %-5s' "$1" "$2" "$3" "$4"
  printf '%*s' $((_AGENTSTACK_STATUS_PREFIX_W - 25)) ''
}

_agentstack_status_format_group_title_row() {
  printf '%*s%s%s%s\n' \
    "$_AGENTSTACK_STATUS_PREFIX_W" "" \
    "$_AGENTSTACK_STATUS_CAN_LABEL" "$_AGENTSTACK_STATUS_ARROW_SEP" "$_AGENTSTACK_STATUS_ORIG_LABEL"
}

_agentstack_status_format_count_header() {
  printf '%-*s' "$_AGENTSTACK_STATUS_CAN_AHEAD_W" "$1"
  printf ' '
  printf '%-*s' "$_AGENTSTACK_STATUS_CAN_BEHIND_W" "$2"
  printf '%*s' "$_AGENTSTACK_STATUS_ORIG_GAP" ''
  printf '%-*s' "$_AGENTSTACK_STATUS_ORIG_AHEAD_W" "$3"
  printf ' '
  printf '%-*s' "$_AGENTSTACK_STATUS_ORIG_BEHIND_W" "$4"
}

_agentstack_status_format_count_row() {
  printf '%*s' "$_AGENTSTACK_STATUS_CAN_AHEAD_W" "$1"
  printf ' '
  printf '%*s' "$_AGENTSTACK_STATUS_CAN_BEHIND_W" "$2"
  printf '%*s' "$_AGENTSTACK_STATUS_ORIG_GAP" ''
  printf '%*s' "$_AGENTSTACK_STATUS_ORIG_AHEAD_W" "$3"
  printf ' '
  printf '%*s' "$_AGENTSTACK_STATUS_ORIG_BEHIND_W" "$4"
}

_agentstack_status_format_header_row() {
  _agentstack_status_format_left_cols "$1" "$2" "$3" "$4"
  _agentstack_status_format_count_header "$5" "$6" "$7" "$8"
  printf '%*s%s\n' "$_AGENTSTACK_STATUS_PATH_GAP" '' "$9"
}

_agentstack_status_format_row() {
  _agentstack_status_format_left_cols "$1" "$2" "$3" "$4"
  _agentstack_status_format_count_row "$5" "$6" "$7" "$8"
  printf '%*s%s' "$_AGENTSTACK_STATUS_PATH_GAP" '' "$9"
}

_agentstack_status_format_separator_row() {
  _agentstack_status_format_header_row \
    "---" "-------" "-------" "-----" \
    "$_AGENTSTACK_STATUS_COUNT_SEP" "$_AGENTSTACK_STATUS_COUNT_SEP" \
    "$_AGENTSTACK_STATUS_COUNT_SEP" "$_AGENTSTACK_STATUS_COUNT_SEP" "----"
}

# Tilde-shorten clone paths under $HOME for the status table.
_agentstack_status_display_path() {
  local path="$1"
  path=$(readlink -f "$path")
  if [[ "$path" == "${HOME}/"* ]]; then
    printf '~/%s' "${path#"${HOME}"/}"
  else
    printf '%s' "$path"
  fi
}

# Title (aiTitle) of the newest Claude Code session that edited this clone. Claude
# files sessions under the launch cwd's project dir (canonical, not the clone), but
# each agent session edits its worktree by absolute path, so the worktree path appears
# in exactly that session's transcript. Grep every project's *.jsonl for the clone
# path (it is globally unique) -- location-independent, no cwd/encoding assumptions.
_agentstack_claude_session_title() {
  local clone="$1" newest
  clone=$(readlink -f "$clone")
  newest=$(
    grep -lF "$clone" "$HOME"/.claude/projects/*/*.jsonl 2>/dev/null \
      | while IFS= read -r f; do printf '%s\t%s\n' "$(stat -c %Y "$f" 2>/dev/null || echo 0)" "$f"; done \
      | sort -rn -k1,1 | head -1 | cut -f2-
  )
  [[ -n "$newest" ]] || return 1
  grep '"type":"ai-title"' "$newest" 2>/dev/null | tail -1 \
    | python3 -c 'import sys,json
try: print(json.loads(sys.stdin.read()).get("aiTitle",""))
except Exception: pass' 2>/dev/null
}

# Title (session_summary) of the newest Grok session bound to this clone. Grok
# files sessions under ~/.grok/sessions/<url-encoded-clone-path>/<uuid>/summary.json.
_agentstack_grok_session_title() {
  local clone="$1" encoded base newest entry
  clone=$(readlink -f "$clone")
  encoded=$(_agentstack_path_urlencode "$clone") || return 1
  base="${HOME}/.grok/sessions/${encoded}"
  [[ -d "$base" ]] || return 1
  newest=$(
    for entry in "$base"/*/summary.json; do
      [[ -f "$entry" ]] || continue
      printf '%s\t%s\n' "$(stat -c %Y "$entry" 2>/dev/null || echo 0)" "$entry"
    done | sort -rn -k1,1 | head -1 | cut -f2-
  )
  [[ -n "$newest" ]] || return 1
  python3 -c 'import sys,json
try: print(json.load(open(sys.argv[1])).get("session_summary",""))
except Exception: pass' "$newest" 2>/dev/null
}

# Chronological title history (oldest first) for every Claude session that has
# touched this clone -- one line per session, tab-separated "<when>\t<title>".
# Consecutive duplicate titles are collapsed. Same file-discovery rule as
# _agentstack_claude_session_title, but folds over every matching transcript instead
# of only the newest.
_agentstack_claude_session_title_history() {
  local clone="$1" prev=""
  clone=$(readlink -f "$clone")
  grep -lF "$clone" "$HOME"/.claude/projects/*/*.jsonl 2>/dev/null \
    | while IFS= read -r f; do printf '%s\t%s\n' "$(stat -c %Y "$f" 2>/dev/null || echo 0)" "$f"; done \
    | sort -n -k1,1 \
    | while IFS=$'\t' read -r mtime f; do
        title=$(grep '"type":"ai-title"' "$f" 2>/dev/null | tail -1 \
          | python3 -c 'import sys,json
try: print(json.loads(sys.stdin.read()).get("aiTitle",""))
except Exception: pass' 2>/dev/null)
        [[ -n "$title" && "$title" != "$prev" ]] || continue
        prev="$title"
        when=$(date -d "@${mtime}" '+%Y-%m-%d %H:%M' 2>/dev/null || echo "epoch ${mtime}")
        printf '%s\t%s\n' "$when" "$title"
      done
}

# Chronological title history (oldest first) for every Grok session bound to
# this clone. Same layout/dedup rule as _agentstack_claude_session_title_history.
_agentstack_grok_session_title_history() {
  local clone="$1" encoded base entry prev=""
  clone=$(readlink -f "$clone")
  encoded=$(_agentstack_path_urlencode "$clone") || return 1
  base="${HOME}/.grok/sessions/${encoded}"
  [[ -d "$base" ]] || return 1
  for entry in "$base"/*/summary.json; do
    [[ -f "$entry" ]] || continue
    printf '%s\t%s\n' "$(stat -c %Y "$entry" 2>/dev/null || echo 0)" "$entry"
  done | sort -n -k1,1 \
    | while IFS=$'\t' read -r mtime entry; do
        title=$(python3 -c 'import sys,json
try: print(json.load(open(sys.argv[1])).get("session_summary",""))
except Exception: pass' "$entry" 2>/dev/null)
        [[ -n "$title" && "$title" != "$prev" ]] || continue
        prev="$title"
        when=$(date -d "@${mtime}" '+%Y-%m-%d %H:%M' 2>/dev/null || echo "epoch ${mtime}")
        printf '%s\t%s\n' "$when" "$title"
      done
}

# Title history for a clone (grok/claude), oldest first. Ignores the human
# override (AGENTSTACK_SESSION_TITLE) -- that only pins the single displayed title,
# the history always reflects what the agents actually titled their sessions.
_agentstack_session_title_history() {
  local clone="$1" agent="$2"
  case "$agent" in
    grok)   _agentstack_grok_session_title_history "$clone" ;;
    claude) _agentstack_claude_session_title_history "$clone" ;;
    *) return 1 ;;
  esac
}

# Agent session title for a clone (grok/claude). Echoes empty when unknown.
# A human-set title (agentstack adopt --title, stored as AGENTSTACK_SESSION_TITLE in the clone
# env; legacy ASK_SESSION_TITLE is still read) wins over the agent-derived title.
_agentstack_session_title() {
  local clone="$1" agent="$2" override
  local env_file="${clone}/.agentstack.env"
  if [[ -f "$env_file" ]]; then
    override=$(sed -nE 's/^(AGENTSTACK|ASK)_SESSION_TITLE=//p' "$env_file" 2>/dev/null | tail -1)
    if [[ -n "$override" ]]; then
      printf '%s\n' "$override"
      return 0
    fi
  fi
  case "$agent" in
    grok)   _agentstack_grok_session_title "$clone" ;;
    claude) _agentstack_claude_session_title "$clone" ;;
    *) return 1 ;;
  esac
}

# agentstack status # column: 1* = primary (newest) clone, the rollover target;
# ^ = rolls into #1 on trim/drop.
_agentstack_status_index_display() {
  local i="$1"
  if [[ "$i" -eq 1 ]]; then
    printf '1*'
  else
    printf '^'
  fi
}

_agentstack_status_print_row() {
  local path="$1" pwd_here="$2" canonical="$3" agent="${4:--}" idx="${5:--}"
  local unsynced_ref="${6:-}"
  local ahead behind can_ahead can_behind wip sync_col notes disp_path

  read -r ahead behind < <(_agentstack_origin_ahead_behind "$path")
  read -r can_ahead can_behind < <(_agentstack_clone_canonical_ahead_behind "$path" "$canonical")
  wip=$(_agentstack_status_wip_column "$path")
  sync_col=""
  [[ "$can_ahead" =~ ^[1-9] && "$(git -C "$path" branch --show-current)" == main ]] && sync_col="-->"
  notes=$(_agentstack_status_notes "$path" "$pwd_here")
  disp_path=$(_agentstack_status_display_path "$path")

  _agentstack_status_format_row "$idx" "$agent" "$wip" "$sync_col" "$can_ahead" "$can_behind" \
    "$ahead" "$behind" "$disp_path"
  [[ -n "$notes" ]] && printf '  (%s)' "$notes"
  printf '\n'

  # Record clones with work not yet in canonical (committed ahead of canonical, or
  # dirty) so the caller can warn -- agentstack status never local-syncs on its own.
  if [[ -n "$unsynced_ref" ]]; then
    local -n _unsynced="$unsynced_ref"
    local -a reasons=()
    [[ "$can_ahead" =~ ^[0-9]+$ && "$can_ahead" -gt 0 ]] \
      && reasons+=("${can_ahead} commit(s) ahead of canonical")
    [[ "$wip" == dirty ]] && reasons+=("uncommitted work")
    if [[ ${#reasons[@]} -gt 0 ]]; then
      local joined="${reasons[0]}"
      [[ ${#reasons[@]} -gt 1 ]] && joined="${joined}, ${reasons[1]}"
      _unsynced+=("${disp_path}  (${joined})")
    fi
  fi
}

# agentstack status -- agent session clones vs origin/main and canonical/main.
agentstack_status() {
  local -a _agentstack_argv clones=() unsynced=()
  local sync_target canonical origin repo_name pwd_here origin_head can_head
  local clone i

  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_status
    return 0
  fi

  # agentstack status is read-only -- it never local-syncs. Run 'agentstack sync' yourself when
  # you want to land agent work to canonical.
  _as_cli_parse_global_flags _agentstack_argv "$@" || return 1
  if [[ ${#_agentstack_argv[@]} -gt 0 ]]; then
    _agentstack_err "agentstack status: unexpected argument: ${_agentstack_argv[0]} (pwd-oriented -- cd to the repo first)"
    return 1
  fi

  sync_target=$(_agentstack_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$sync_target")
  repo_name=$(basename "$canonical")
  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _agentstack_err "agentstack status: canonical has no origin remote"
    return 1
  }
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  git -C "$canonical" fetch -q origin main 2>/dev/null || true
  origin_head=$(git -C "$canonical" rev-parse --short origin/main 2>/dev/null || echo '?')
  can_head=$(git -C "$canonical" rev-parse --short main 2>/dev/null || echo '?')

  _agentstack_info "agentstack status: ${repo_name} (agent session clones)"
  _agentstack_info "pwd: ${pwd_here}"
  echo ""
  _agentstack_status_table_layout "$can_head" "$origin_head"
  _agentstack_status_format_group_title_row
  _agentstack_status_format_header_row "#" "agent" "wip" "" "ahead" "behind" "ahead" "behind" "path"
  _agentstack_status_format_separator_row

  mapfile -t clones < <(agent_session_clones_list "$origin")

  if [[ ${#clones[@]} -eq 0 ]]; then
    echo "agent session clones: (none)"
  else
    i=1
    for clone in "${clones[@]}"; do
      _agentstack_status_print_row "$clone" "$pwd_here" "$canonical" \
        "$(_agentstack_session_agent_kind "$clone")" "$(_agentstack_status_index_display "$i")" unsynced
      i=$((i + 1))
    done
  fi

  echo ""
  _agentstack_info "1* = primary (newest) agent clone -- #1, the rollover target"
  _agentstack_info "^ = rolls into #1 on trim/drop (agentstack list shows numeric index for agentstack drop)"
  _agentstack_info "wip = uncommitted work in clone not yet in canonical (dirty or -)"
  _agentstack_info "--> (after wip) = has commits on main, ready for agentstack sync"
  _agentstack_info "1st ahead/behind pair: vs canonical/main @ ${can_head}"
  _agentstack_info "2nd ahead/behind pair: vs origin/main @ ${origin_head}"

  # agentstack status is read-only. Warn (do not act) when clones hold work not yet in
  # canonical -- the canonical 'ahead' column above is the per-clone commit count.
  if [[ ${#unsynced[@]} -gt 0 ]]; then
    echo ""
    _agentstack_warn "agentstack status: ${#unsynced[@]} agent session clone(s) have work not synced to canonical:"
    for clone in "${unsynced[@]}"; do
      _agentstack_warn "agentstack status:   ${clone}"
    done
    _agentstack_warn "agentstack status: run 'agentstack sync' from canonical to land what agents merged into their clone's main"
  fi
  return 0
}

# Human-readable ahead/behind phrase for agentstack info summaries.
_agentstack_info_sync_phrase() {
  local ahead="$1" behind="$2" label="$3"

  if [[ "$ahead" == '?' || "$behind" == '?' ]]; then
    printf 'position vs %s is unknown' "$label"
    return 0
  fi
  if [[ "$ahead" -eq 0 && "$behind" -eq 0 ]]; then
    printf 'aligned with %s' "$label"
  elif [[ "$ahead" -gt 0 && "$behind" -eq 0 ]]; then
    printf '%s commit(s) ahead of %s' "$ahead" "$label"
  elif [[ "$ahead" -eq 0 && "$behind" -gt 0 ]]; then
    printf '%s commit(s) behind %s' "$behind" "$label"
  else
    printf '%s ahead and %s behind %s' "$ahead" "$behind" "$label"
  fi
}

# Paragraph describing commits on the clone not yet in canonical.
_agentstack_info_committed_work_paragraph() {
  local clone="$1" canonical="$2" ahead="$3"
  local -a subjects=()
  local subject_list n

  [[ "$ahead" =~ ^[0-9]+$ && "$ahead" -gt 0 ]] || return 0

  _agentstack_ensure_local_sync_remote "$clone" "$canonical"
  git -C "$clone" fetch -q local-sync main 2>/dev/null || true
  mapfile -t subjects < <(git -C "$clone" log local-sync/main..HEAD --format='%s' 2>/dev/null | head -8)

  if [[ ${#subjects[@]} -eq 0 ]]; then
    printf 'Committed work not yet in canonical: %s commit(s) (details unavailable).' "$ahead"
    return 0
  fi

  subject_list="${subjects[0]}"
  for ((n = 1; n < ${#subjects[@]}; n++)); do
    subject_list+=", ${subjects[n]}"
  done

  if [[ "$ahead" -gt ${#subjects[@]} ]]; then
    printf 'Committed work not yet in canonical (%s commit(s)): %s, and %s more.' \
      "$ahead" "$subject_list" "$((ahead - ${#subjects[@]}))"
  else
    printf 'Committed work not yet in canonical (%s commit(s)): %s.' \
      "$ahead" "$subject_list"
  fi
}

# Paragraph analyzing uncommitted work in the clone worktree.
_agentstack_info_dirty_work_paragraph() {
  local clone="$1"
  local modified=0 staged=0 deleted=0 untracked=0 renamed=0
  local line status path
  local ins=0 del=0 files=0
  local -a untracked_files=()
  local top_summary stash_n active=0

  [[ -n "$(git -C "$clone" status --porcelain 2>/dev/null)" ]] || return 0

  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    status=${line:0:2}
    path=${line:3}
    case "$status" in
      'M '|'MM'|' M'|'AM') modified=$((modified + 1)) ;;
      'A '|'AA') staged=$((staged + 1)) ;;
      'D '|' D'|'AD') deleted=$((deleted + 1)) ;;
      'R '|'RM') renamed=$((renamed + 1)) ;;
      '??') untracked=$((untracked + 1)); untracked_files+=("$path") ;;
      *) modified=$((modified + 1)) ;;
    esac
  done < <(git -C "$clone" status --porcelain 2>/dev/null)

  read -r ins del files < <(
    {
      git -C "$clone" diff --numstat 2>/dev/null
      git -C "$clone" diff --cached --numstat 2>/dev/null
    } | awk '
      NF >= 2 {
        add = ($1 == "-" ? 0 : $1 + 0)
        rem = ($2 == "-" ? 0 : $2 + 0)
        ins += add
        del += rem
        files++
      }
      END { printf "%d %d %d\n", ins + 0, del + 0, files + 0 }
    '
  )

  top_summary=$(
    {
      git -C "$clone" diff --numstat 2>/dev/null
      git -C "$clone" diff --cached --numstat 2>/dev/null
    } | awk '
      NF >= 2 {
        add = ($1 == "-" ? 0 : $1 + 0)
        rem = ($2 == "-" ? 0 : $2 + 0)
        $1 = $2 = ""
        sub(/^[ \t]+/, "")
        file = $0
        total = add + rem
        if (total > 0 && file != "") printf "%d\t%s\n", total, file
      }
    ' | sort -t$'\t' -k1,1nr | head -5 | awk -F'\t' '{
      printf "%s%s (%s lines)", (n++ ? ", " : ""), $2, $1
    }'
  )

  printf 'Uncommitted work in the worktree'
  local -a parts=()
  [[ "$modified" -gt 0 ]] && parts+=("${modified} modified")
  [[ "$staged" -gt 0 ]] && parts+=("${staged} staged new")
  [[ "$deleted" -gt 0 ]] && parts+=("${deleted} deleted")
  [[ "$renamed" -gt 0 ]] && parts+=("${renamed} renamed")
  [[ "$untracked" -gt 0 ]] && parts+=("${untracked} untracked")
  if [[ ${#parts[@]} -gt 0 ]]; then
    local IFS=', '
    printf ' (%s)' "${parts[*]}"
  fi
  printf ': '

  if [[ "$files" -gt 0 ]]; then
    printf 'tracked diff touches %s insertion(s) and %s deletion(s) across %s file(s)' "$ins" "$del" "$files"
    if [[ -n "$top_summary" ]]; then
      printf '. Largest edits: %s' "$top_summary"
      [[ "$files" -gt 5 ]] && printf ', ...'
    fi
    printf '.'
  elif [[ "$untracked" -gt 0 ]]; then
    printf 'no tracked-line diff; new paths only'
    if [[ ${#untracked_files[@]} -gt 0 ]]; then
      printf ' (e.g. %s' "${untracked_files[0]}"
      [[ ${#untracked_files[@]} -gt 1 ]] && printf ', %s' "${untracked_files[1]}"
      [[ ${#untracked_files[@]} -gt 2 ]] && printf ', ...'
      printf ')'
    fi
    printf '.'
  else
    printf 'worktree is dirty but no line-level diff was produced (check submodules or metadata).'
  fi

  stash_n=$(git -C "$clone" stash list 2>/dev/null | wc -l | tr -d ' ')
  if [[ "$stash_n" -gt 0 ]]; then
    printf ' %s stash entr%s also present.' "$stash_n" "$([[ "$stash_n" -eq 1 ]] && echo y || echo ies)"
  fi

  if _agentstack_clone_active_agent_session_detail "$clone" >/dev/null 2>&1; then
    active=1
  fi
  if [[ "$active" -eq 1 ]]; then
    printf ' An agent process appears to be active on this clone.'
  fi
}

# agentstack info -- plain-language summary for one session clone (# from agentstack status).
agentstack_info() {
  local -a _agentstack_argv clones=()
  local index canonical origin repo_name clone agent pwd_here
  local can_ahead can_behind orig_ahead orig_behind head subject head_when
  local init_ts init_when dirty=0 can_phrase orig_phrase p1 p2 work_p2
  local titles title_when title_text title_override

  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_info
    return 0
  fi

  _as_cli_parse_global_flags _agentstack_argv "$@" || return 1
  if [[ ${#_agentstack_argv[@]} -ne 1 ]] || ! [[ "${_agentstack_argv[0]}" =~ ^[0-9]+$ ]]; then
    _agentstack_err "agentstack info: usage: agentstack info <n>  (n from agentstack status)"
    return 1
  fi
  index="${_agentstack_argv[0]}"

  canonical=$(_agentstack_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _agentstack_err "agentstack info: canonical has no origin remote"
    return 1
  }
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  clone=$(_agentstack_session_clone_at_index "$origin" "$index") || {
    mapfile -t clones < <(agent_session_clones_list "$origin")
    _agentstack_err "agentstack info: invalid index: ${index} (${#clones[@]} session clone(s); see: agentstack status)"
    return 1
  }
  clone=$(readlink -f "$clone")
  agent=$(_agentstack_session_agent_kind "$clone")

  git -C "$canonical" fetch -q origin main 2>/dev/null || true
  read -r can_ahead can_behind < <(_agentstack_clone_canonical_ahead_behind "$clone" "$canonical")
  read -r orig_ahead orig_behind < <(_agentstack_origin_ahead_behind "$clone")
  head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')
  subject=$(git -C "$clone" log -1 --format='%s' HEAD 2>/dev/null || echo 'unknown')
  head_when=$(git -C "$clone" log -1 --format='%ar' HEAD 2>/dev/null || echo 'unknown')
  _agentstack_clone_has_dirty_worktree "$clone" && dirty=1

  init_ts=$(_agentstack_session_init_time "$clone")
  if [[ "$init_ts" =~ ^[0-9]+$ && "$init_ts" -gt 0 ]]; then
    init_when=$(date -d "@${init_ts}" '+%Y-%m-%d %H:%M' 2>/dev/null || echo "epoch ${init_ts}")
  else
    init_when="unknown time"
  fi

  can_phrase=$(_agentstack_info_sync_phrase "$can_ahead" "$can_behind" "canonical/main")
  orig_phrase=$(_agentstack_info_sync_phrase "$orig_ahead" "$orig_behind" "origin/main")

  p1="Session #${index} for ${repo_name} is a ${agent} agent clone (initialized ${init_when}). "
  p1+="HEAD ${head} (${subject}, ${head_when}). "
  if [[ "$(readlink -f "$clone")" == "$pwd_here" ]]; then
    p1+="This is your current pwd. "
  fi
  p1+="Sync: ${can_phrase}; ${orig_phrase}."
  if [[ "$dirty" -eq 1 ]]; then
    p1+=" The worktree has uncommitted changes."
  elif [[ "$can_ahead" =~ ^[0-9]+$ && "$can_ahead" -gt 0 ]]; then
    p1+=" The worktree is clean; its commits are on branch $(git -C "$clone" branch --show-current)."
  else
    p1+=" The worktree is clean."
  fi

  work_p2=$(_agentstack_info_committed_work_paragraph "$clone" "$canonical" "$can_ahead")
  if [[ "$dirty" -eq 1 ]]; then
    if [[ -n "$work_p2" ]]; then
      work_p2+=$'\n'
    fi
    work_p2+=$(_agentstack_info_dirty_work_paragraph "$clone")
  fi

  printf '%s\n' "$p1"
  if [[ -n "$work_p2" ]]; then
    printf '\n%s\n' "$work_p2"
  fi

  titles=$(_agentstack_session_title_history "$clone" "$agent" 2>/dev/null || true)
  if [[ -n "$titles" ]]; then
    printf '\nSession titles (oldest first):\n'
    while IFS=$'\t' read -r title_when title_text; do
      [[ -n "$title_text" ]] || continue
      printf '  %s  %s\n' "$title_when" "$title_text"
    done <<< "$titles"
  fi
  title_override=$(sed -nE 's/^(AGENTSTACK|ASK)_SESSION_TITLE=//p' "${clone}/.agentstack.env" 2>/dev/null | tail -1)
  if [[ -n "$title_override" ]]; then
    printf '  (agentstack list shows a pinned title instead: "%s")\n' "$title_override"
  fi
  return 0
}

# grok / claude / ? -- marker file, then clone dir name, then worktree parent.
_agentstack_session_agent_kind() {
  local clone="$1" marker kind base gitdir
  clone=$(readlink -f "$clone")
  gitdir=$(_agent_session_gitdir "$clone")
  marker="${gitdir}/agentstack-session-agent"
  if [[ -f "$marker" ]]; then
    kind=$(tr -d '[:space:]' < "$marker")
    [[ "$kind" == grok || "$kind" == claude ]] && { printf '%s\n' "$kind"; return 0; }
  fi
  base=$(basename "$clone")
  if [[ "$base" == claude-* ]]; then
    printf 'claude\n'
    return 0
  fi
  if [[ "$base" == grok-* ]]; then
    printf 'grok\n'
    return 0
  fi
  kind=$(_agentstack_up_trim_harness "$clone")
  [[ "$kind" == grok || "$kind" == claude ]] && { printf '%s\n' "$kind"; return 0; }
  printf '?'
}

# 1-based index into agent_session_clones_list (agentstack list/status numbering).
_agentstack_session_clone_at_index() {
  local origin="$1" index="$2"
  local -a clones=()

  [[ "$index" =~ ^[0-9]+$ && "$index" -ge 1 ]] || return 1
  mapfile -t clones < <(agent_session_clones_list "$origin")
  [[ "$index" -le "${#clones[@]}" ]] || return 1
  printf '%s\n' "${clones[index - 1]}"
}

# Newest session clone other than $1 (for dirty-work rollover before drop).
_agentstack_drop_rollover_survivor() {
  local target="$1"
  shift
  local c

  target=$(readlink -f "$target")
  for c in "$@"; do
    [[ -n "$c" ]] || continue
    c=$(readlink -f "$c")
    [[ "$c" != "$target" ]] && { printf '%s\n' "$c"; return 0; }
  done
  return 1
}

# agentstack list -- session clones for the canonical repo at pwd.
agentstack_list() {
  local -a _agentstack_argv clones=() tlines=()
  local canonical origin repo_name pwd_here clone
  local i agent head behind notes disp_path idx_disp title k
  local TITLE_W=40

  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_list
    return 0
  fi

  _as_cli_parse_global_flags _agentstack_argv "$@" || return 1
  if [[ ${#_agentstack_argv[@]} -gt 0 ]]; then
    _agentstack_err "agentstack list: unexpected argument: ${_agentstack_argv[0]} (run from canonical pwd)"
    return 1
  fi

  canonical=$(_agentstack_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  if [[ "$pwd_here" != "$canonical" ]]; then
    _agentstack_warn "agentstack list: pwd is not canonical -- listing clones for ${repo_name} anyway"
    _agentstack_warn "agentstack list:   canonical: ${canonical}"
    _agentstack_warn "agentstack list:   pwd:       ${pwd_here}"
  fi

  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _agentstack_err "agentstack list: canonical has no origin remote"
    return 1
  }

  _agentstack_info "agentstack list: ${repo_name}"
  _agentstack_info "canonical: ${canonical}"

  mapfile -t clones < <(agent_session_clones_list "$origin")

  if [[ ${#clones[@]} -eq 0 ]]; then
    echo "session clones: (none)"
    _agentstack_info "parent dirs: ${AGENT_SESSION_CLONE_PARENT}"
    return 0
  fi

  echo ""
  printf "%-3s %-7s %-${TITLE_W}s %-9s %6s  %s\n" "#" "agent" "title" "HEAD" "behind" "path"
  printf "%-3s %-7s %-${TITLE_W}s %-9s %6s  %s\n" "---" "-------" "-----" "---------" "------" "----"

  i=1
  for clone in "${clones[@]}"; do
    agent=$(_agentstack_session_agent_kind "$clone")
    head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')
    behind=$(_agentstack_clone_behind_canonical "$clone" "$canonical")
    notes=""
    if _agentstack_clone_has_dirty_worktree "$clone"; then notes=" dirty"; fi
    if [[ "$clone" == "$pwd_here" ]]; then notes="${notes} pwd"; fi
    disp_path=$(_agentstack_status_display_path "$clone")
    # Numeric index for agentstack drop / agentstack info; mark the primary (newest) clone 1*.
    idx_disp="$i"
    [[ "$i" -eq 1 ]] && idx_disp="1*"

    # Full title word-wrapped to the title column: first segment on the row, the
    # rest on continuation lines indented under the title column (3+1+7+1 = 12).
    title=$(_agentstack_session_title "$clone" "$agent" || true)
    tlines=()
    mapfile -t tlines < <(printf '%s\n' "$title" | fold -s -w "$TITLE_W" | sed 's/[[:space:]]*$//')
    printf "%-3s %-7s %-${TITLE_W}s %-9s %6s  %s%s\n" \
      "$idx_disp" "$agent" "${tlines[0]:-}" "$head" "$behind" "$disp_path" "$notes"
    for ((k = 1; k < ${#tlines[@]}; k++)); do
      printf '%-3s %-7s %s\n' "" "" "${tlines[k]}"
    done
    i=$((i + 1))
  done

  echo ""
  _agentstack_info "1* = primary (newest) clone; index (1,2,3,...) is the agentstack drop / agentstack info arg"
  _agentstack_info "title = latest agent session title (grok summary / claude ai-title); full history: agentstack info <n>"
  _agentstack_info "behind = commits on canonical main not in this clone"
  _agentstack_info "see also: agentstack status (vs origin/main)"
  return 0
}

# agentstack sync all -- align every session clone that is behind canonical.
agentstack_sync_all() {
  local -a _agentstack_argv clones=()
  local canonical origin repo_name pwd_here clone script_dir
  local behind ahead synced=0 skipped=0 failed=0 would_sync=0 dry_run=0
  local head can_head

  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_sync_all
    return 0
  fi

  _as_cli_parse_global_flags _agentstack_argv "$@" || return 1
  while [[ ${#_agentstack_argv[@]} -gt 0 ]]; do
    case "${_agentstack_argv[0]}" in
      --dry-run) dry_run=1; _agentstack_argv=("${_agentstack_argv[@]:1}") ;;
      *)
        _agentstack_err "agentstack sync all: unexpected argument: ${_agentstack_argv[0]}"
        return 1
        ;;
    esac
  done

  canonical=$(_agentstack_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)
  script_dir="${_AGENTSTACK_ALIASES_LIB_DIR}/.."

  if [[ "$pwd_here" != "$canonical" ]]; then
    _agentstack_warn "agentstack sync all: pwd is not canonical -- syncing clones for ${repo_name} anyway"
    _agentstack_warn "agentstack sync all:   canonical: ${canonical}"
    _agentstack_warn "agentstack sync all:   pwd:       ${pwd_here}"
  fi

  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _agentstack_err "agentstack sync all: canonical has no origin remote"
    return 1
  }

  can_head=$(git -C "$canonical" rev-parse --short main 2>/dev/null || echo '?')
  _agentstack_info "agentstack sync all: ${repo_name} @ ${can_head}"
  _agentstack_info "canonical: ${canonical}"
  [[ "$dry_run" == 1 ]] && _agentstack_info "agentstack sync all: dry-run (no changes)"

  while IFS= read -r clone; do
    [[ -n "$clone" ]] || continue
    clones+=("$(readlink -f "$clone")")
  done < <(agent_session_clones_list "$origin")

  if [[ ${#clones[@]} -eq 0 ]]; then
    _agentstack_info "agentstack sync all: no session clones"
    return 0
  fi

  echo ""
  for clone in "${clones[@]}"; do
    behind=$(_agentstack_clone_behind_canonical "$clone" "$canonical")
    ahead=$(_agentstack_clone_ahead_of_canonical "$clone" "$canonical")
    head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')

    if [[ "$behind" == 0 || "$behind" == '?' ]]; then
      if _agentstack_clone_has_dirty_worktree "$clone"; then
        _agentstack_info "agentstack sync all: ${clone}"
        _agentstack_info "agentstack sync all:   HEAD ${head}  0 behind  dirty -- would auto-commit only"
        if [[ "$dry_run" == 0 ]]; then
          "${script_dir}/auto-commit-session-work.sh" "$clone" || true
        fi
      else
        _agentstack_info "agentstack sync all: ${clone}"
        _agentstack_info "agentstack sync all:   HEAD ${head}  already aligned (0 behind)"
      fi
      skipped=$((skipped + 1))
      continue
    fi

    _agentstack_info "agentstack sync all: ${clone}"
    _agentstack_info "agentstack sync all:   HEAD ${head}  ${behind} behind canonical  ${ahead} ahead"
    if [[ "$dry_run" == 1 ]]; then
      _agentstack_info "agentstack sync all:   (dry-run) would fast-forward or rebase onto local-sync/main"
      would_sync=$((would_sync + 1))
      continue
    fi

    if _agentstack_sync_clone_behind_canonical "$clone" "$canonical"; then
      head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')
      _agentstack_ok "agentstack sync all: aligned ${clone} @ ${head}"
      synced=$((synced + 1))
    else
      _agentstack_err "agentstack sync all: failed ${clone} (resolve conflicts or .agentstack-bump, then re-run)"
      failed=$((failed + 1))
    fi
  done

  echo ""
  if [[ "$dry_run" == 1 ]]; then
    _agentstack_info "agentstack sync all: would_sync=${would_sync} skipped=${skipped}"
  else
    _agentstack_info "agentstack sync all: synced=${synced} skipped=${skipped} failed=${failed}"
  fi
  [[ "$failed" -eq 0 ]]
}

# agentstack sync -- local-sync handoff (session clone -> canonical). Former bare `ask`.
agentstack_sync() {
  local -a _agentstack_argv sync_target

  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_sync
    return 0
  fi

  _agentstack_guard_human_only "agentstack sync" || return 1

  _as_cli_parse_global_flags _agentstack_argv "$@" || return 1

  if [[ "${_agentstack_argv[0]:-}" == "all" ]]; then
    if _agentstack_help_requested "${_agentstack_argv[1]:-}"; then
      agentstack_help_sync_all
      return 0
    fi
    agentstack_sync_all "${_agentstack_argv[@]:1}"
    return $?
  fi

  _agentstack_parse_args "${_agentstack_argv[@]}" || return 1
  [[ "$_AGENTSTACK_PARSE_HELP" == 1 ]] && { agentstack_help_sync; return 0; }
  if [[ "$_AGENTSTACK_PARSE_SYNC" == 1 ]]; then
    _agentstack_err "agentstack sync: --sync is only valid on agentstack up (try: agentstack up --sync)"
    return 1
  fi

  sync_target=$(_agentstack_resolve_sync_target "") || return 1
  if [[ -n "$_AGENTSTACK_PARSE_FROM_CLONE" ]]; then
    _agentstack_replace_from_clone "$sync_target" "$_AGENTSTACK_PARSE_FROM_CLONE"
    return $?
  fi
  _agentstack_push "$sync_target" "$_AGENTSTACK_PARSE_FORCE" "$_AGENTSTACK_PARSE_STASHES"
}

_agentstack_print_handoff_report() {
  local sync_target="$1" origin_target="$2" repo_name="$3" selected="${4:-}"
  local pwd_here clone head ahead behind sel
  local -a clones=()

  sync_target=$(readlink -f "$sync_target")
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  echo "agentstack: pwd: ${pwd_here}"
  echo "agentstack: canonical (${repo_name}): ${sync_target}"
  if [[ "$pwd_here" == "$sync_target" ]]; then
    echo "pwd (${pwd_here}) is canonical"
  fi

  while IFS= read -r clone; do
    [[ -n "$clone" ]] || continue
    clones+=("$(readlink -f "$clone")")
  done < <(agent_session_clones_list "$origin_target")

  echo "agentstack: session clones (${#clones[@]}):"
  if [[ "${#clones[@]}" -eq 0 ]]; then
    echo "agentstack:   (none)"
    return 0
  fi

  for clone in "${clones[@]}"; do
    head=$(git -C "$clone" log -1 --oneline 2>/dev/null \
      || echo "(no commits)")
    ahead=$(_agentstack_clone_ahead_of_canonical "$clone" "$sync_target")
    behind=$(_agentstack_clone_behind_canonical "$clone" "$sync_target")
    sel=""
    [[ -n "$selected" && "$clone" == "$(readlink -f "$selected")" ]] \
      && sel="  [selected for handoff]"
    printf 'agentstack:   %s%s\n' "$clone" "$sel"
    printf 'agentstack:     HEAD %s  ahead canonical: %s  behind canonical: %s commit(s)\n' \
      "$head" "$ahead" "$behind"
  done
}


# --- agentstack handoff reconcile + canonical WIP ---

_agentstack_clone_has_dirty_worktree() {
  local clone="$1"
  # Exclude .agentstack.env: agentstack adopt writes worktree-specific config into it,
  # so a fresh worktree is "dirty" by that file alone. It is init-generated, not
  # agent work -- it should not show as wip, block drop, or be auto-committed.
  [[ -n "$(git -C "$clone" status --porcelain 2>/dev/null -- . ':(exclude).agentstack.env')" ]]
}

_agentstack_ensure_local_sync_remote() {
  local clone="$1" canonical="$2"
  if git -C "$clone" remote get-url local-sync >/dev/null 2>&1; then
    git -C "$clone" remote set-url local-sync "$canonical"
  else
    git -C "$clone" remote add local-sync "$canonical"
  fi
}

_agentstack_handoff_reconcile_pop_stash() {
  local clone="$1" stashed="$2"
  [[ "$stashed" == 1 ]] || return 0
  _agentstack_info "agentstack: restoring stashed session-clone work..."
  if ! git -C "$clone" stash pop; then
    _agentstack_warn "agentstack: stash pop left conflicts -- resolve in session clone (git stash list)"
  fi
}

_agentstack_canonical_apply_stash_entry_to_clone() {
  local canonical="$1" clone="$2" stash_ref="${3:-stash@{0}}"
  git -C "$canonical" stash show "$stash_ref" >/dev/null 2>&1 || return 0
  if git -C "$canonical" stash show -p --include-untracked "$stash_ref" 2>/dev/null \
      | git -C "$clone" apply --3way 2>/dev/null; then
    git -C "$canonical" stash drop "$stash_ref" >/dev/null 2>&1
    return 0
  fi
  if git -C "$canonical" stash show -p "$stash_ref" 2>/dev/null \
      | git -C "$clone" apply --3way 2>/dev/null; then
    git -C "$canonical" stash drop "$stash_ref" >/dev/null 2>&1
    return 0
  fi
  return 1
}

# Everything after "stash@{n}: " on a git stash list line.
_agentstack_stash_title_from_list_line() {
  local line="$1"
  if [[ "$line" =~ ^stash@[{][0-9]+[}]:[[:space:]](.*)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
    return 0
  fi
  printf '%s\n' "$line"
}

# Newest stash@{0} is displayed as 1.
_agentstack_stash_display_num_from_ref() {
  local ref="$1"
  if [[ "$ref" =~ ^stash@[{]([0-9]+)[}]$ ]]; then
    printf '%s\n' "$((BASH_REMATCH[1] + 1))"
    return 0
  fi
  return 1
}

# User-facing stash number (1-based) -> stash@{n}.
_agentstack_stash_ref_from_display_num() {
  local num="$1"
  [[ "$num" =~ ^[0-9]+$ ]] || return 1
  [[ "$num" -ge 1 ]] || return 1
  printf 'stash@{%s}\n' "$((num - 1))"
}

_agentstack_stash_display_label() {
  local canonical="$1" ref="$2"
  local num line title
  num=$(_agentstack_stash_display_num_from_ref "$ref") || { printf '%s\n' "$ref"; return 0; }
  line=$(git -C "$canonical" stash list 2>/dev/null | grep -F "${ref}:" | head -1)
  title=$(_agentstack_stash_title_from_list_line "${line:-$ref}")
  printf '%s. %s\n' "$num" "$title"
}

_agentstack_canonical_normalize_stash_ref() {
  local token="$1" ref
  if [[ "$token" =~ ^stash@[{][0-9]+[}]$ ]]; then
    printf '%s\n' "$token"
    return 0
  fi
  if [[ "$token" =~ ^[0-9]+$ ]]; then
    ref=$(_agentstack_stash_ref_from_display_num "$token") || return 1
    printf '%s\n' "$ref"
    return 0
  fi
  return 1
}

_agentstack_clone_agent_kind() {
  _agentstack_session_agent_kind "$1"
}

_agentstack_canonical_stash_agent_compat_ok() {
  local canonical="$1" clone="$2" stash_ref="$3"
  local script="${_AGENTSTACK_ALIASES_LIB_DIR}/../agentstack-stash-compat-check.sh"
  local reason line confirm label
  label=$(_agentstack_stash_display_label "$canonical" "$stash_ref")
  [[ -x "$script" ]] || script="${_AGENTSTACK_ALIASES_LIB_DIR}/../agentstack-stash-compat-check.sh"
  [[ -f "$script" ]] || {
    _agentstack_warn "agentstack: stash compat check script missing -- skipping agent review"
    return 0
  }
  if bash "$script" --clone "$clone" --canonical "$canonical" --stash-ref "$stash_ref"; then
    return 0
  fi
  reason=$(bash "$script" --clone "$clone" --canonical "$canonical" --stash-ref "$stash_ref" 2>&1 || true)
  _agentstack_warn "agentstack: session-clone agent advises NO for ${label}:"
  printf '%s\n' "$reason" | while IFS= read -r line; do _agentstack_warn "agentstack:   ${line}"; done
  read -r -p "agentstack: move ${label} anyway? [y/N] " confirm </dev/tty
  [[ "${confirm,,}" == y || "${confirm,,}" == yes ]]
}

_agentstack_canonical_move_selected_stashes_to_clone() {
  local canonical="$1" clone="$2"
  local selection token ref line moved=0 idx confirm label
  local display_num=1 title
  local -a refs=() indices=()
  if ! git -C "$canonical" stash list 2>/dev/null | grep -q .; then
    return 0
  fi
  _agentstack_info "agentstack: canonical git stashes:"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    title=$(_agentstack_stash_title_from_list_line "$line")
    printf '  %s. %s\n' "$display_num" "$title"
    display_num=$((display_num + 1))
  done < <(git -C "$canonical" stash list 2>/dev/null)
  printf '\n'
  read -r -p "agentstack: stashes to move (comma/space-separated, e.g. 1 3 or all; empty=none): " selection </dev/tty
  selection="${selection//,/ }"
  if [[ -z "${selection// }" ]]; then
    _agentstack_info "agentstack: no stashes selected"
    return 0
  fi
  if [[ "${selection,,}" == "all" ]]; then
    while IFS= read -r line; do
      [[ "$line" =~ ^(stash@[{][0-9]+[}]): ]] || continue
      refs+=("${BASH_REMATCH[1]}")
    done < <(git -C "$canonical" stash list 2>/dev/null)
  else
    for token in $selection; do
      ref=$(_agentstack_canonical_normalize_stash_ref "$token") || {
        _agentstack_err "agentstack: invalid stash number: ${token} (use 1, 2, stash@{0}, or all)"
        return 1
      }
      git -C "$canonical" stash show "$ref" >/dev/null 2>&1 || {
        label=$(_agentstack_stash_display_label "$canonical" "$ref")
        _agentstack_err "agentstack: no such stash: ${label}"
        return 1
      }
      refs+=("$ref")
    done
  fi
  [[ "${#refs[@]}" -eq 0 ]] && { _agentstack_info "agentstack: no stashes selected"; return 0; }
  indices=()
  for ref in "${refs[@]}"; do
    idx="${ref#stash@{}"
    idx="${idx%}}"
    indices+=("$idx")
  done
  while IFS= read -r idx; do
    [[ -n "$idx" ]] || continue
    ref="stash@{${idx}}"
    label=$(_agentstack_stash_display_label "$canonical" "$ref")
    _agentstack_info "agentstack: reviewing canonical stash with session-clone agent: ${label}"
    if ! _agentstack_canonical_stash_agent_compat_ok "$canonical" "$clone" "$ref"; then
      _agentstack_info "agentstack: skipped ${label}"
      continue
    fi
    _agentstack_info "agentstack: moving canonical stash to session clone: ${label}"
    if _agentstack_canonical_apply_stash_entry_to_clone "$canonical" "$clone" "$ref"; then
      moved=$((moved + 1))
    else
      _agentstack_err "agentstack: failed to apply ${label} to session clone"
      return 1
    fi
  done < <(printf '%s\n' "${indices[@]}" | sort -rn | uniq)
  [[ "$moved" -gt 0 ]] && _agentstack_ok "agentstack: moved ${moved} canonical stash(es) to session clone"
  return 0
}

_agentstack_canonical_move_wip_to_clone() {
  local canonical="$1" clone="$2" handle_stashes="${3:-0}"
  local confirm has_dirty=0 has_stash=0
  [[ "$handle_stashes" == 1 ]] || return 0
  _agentstack_clone_has_dirty_worktree "$canonical" && has_dirty=1
  git -C "$canonical" stash list 2>/dev/null | grep -q . && has_stash=1
  [[ "$has_dirty" == 1 || "$has_stash" == 1 ]] || return 0
  if [[ "${AS_CLI_QUIET:-0}" -eq 1 ]]; then
    _agentstack_warn "agentstack: quiet mode -- not moving canonical WIP to session clone"
    return 0
  fi
  if [[ "$has_dirty" == 1 ]]; then
    _agentstack_warn "agentstack: canonical has uncommitted changes"
    confirm=""
    read -r -p "agentstack: stash uncommitted canonical work? [y/N] " confirm </dev/tty \
      || { _agentstack_warn "agentstack: no tty -- leaving uncommitted canonical work in place"; return 0; }
    if [[ "${confirm,,}" != y && "${confirm,,}" != yes ]]; then
      _agentstack_info "agentstack: leaving uncommitted canonical work in place"
      [[ "$has_stash" == 0 ]] && return 0
    else
      _agentstack_info "agentstack: stashing uncommitted canonical work..."
      git -C "$canonical" stash push -u -m "agentstack-move-to-session-clone-$(date +%s)" \
        || { _agentstack_err "agentstack: failed to stash canonical changes"; return 1; }
    fi
  fi
  _agentstack_canonical_move_selected_stashes_to_clone "$canonical" "$clone"
}

_agentstack_clone_ahead_of_canonical() {
  local clone="$1" canonical="$2" ahead _behind
  read -r ahead _behind < <(_agentstack_clone_canonical_ahead_behind "$clone" "$canonical")
  printf '%s\n' "$ahead"
}

# Canonical must not lag origin/main before handoff; prompt to ff-only merge if it does.
_agentstack_canonical_assert_not_behind_origin() {
  local canonical="$1" ahead behind confirm

  git -C "$canonical" fetch -q origin main 2>/dev/null || true
  read -r ahead behind < <(_agentstack_origin_ahead_behind "$canonical")
  if [[ "${behind:-0}" == 0 || "${behind}" == '?' ]]; then
    return 0
  fi

  _agentstack_warn "agentstack: canonical is ${behind} commit(s) behind origin/main"
  _agentstack_warn "agentstack:   canonical must not lag origin/main"
  read -r -p "agentstack: merge origin/main into canonical now (ff-only)? [y/N] " confirm </dev/tty \
    || { _agentstack_err "agentstack: aborted -- no tty; align canonical with origin/main first"; return 1; }
  if [[ "${confirm,,}" != y && "${confirm,,}" != yes ]]; then
    _agentstack_err "agentstack: aborted -- align canonical with origin/main, then re-run agentstack sync"
    return 1
  fi
  git -C "$canonical" merge --ff-only origin/main \
    || { _agentstack_err "agentstack: ff-only merge of origin/main failed -- reconcile canonical manually"; return 1; }
  _agentstack_ok "agentstack: canonical fast-forwarded to origin/main"
  return 0
}

# Auto-commit (if dirty) and reconcile one session clone that is behind canonical.
_agentstack_sync_clone_behind_canonical() {
  local clone="$1" canonical="$2"
  local behind script_dir="${_AGENTSTACK_ALIASES_LIB_DIR}/.."

  behind=$(_agentstack_clone_behind_canonical "$clone" "$canonical")
  [[ "$behind" == 0 || "$behind" == '?' ]] && return 0

  _agentstack_info "agentstack: auto-syncing session clone (${behind} behind canonical): ${clone}"
  if _agentstack_clone_has_dirty_worktree "$clone"; then
    _agentstack_info "agentstack: auto-committing dirty work before sync..."
    "${script_dir}/auto-commit-session-work.sh" "$clone" || true
  fi
  _agentstack_handoff_reconcile_clone "$clone" "$canonical"
}

# Every session clone behind canonical is synced automatically (no prompt).
_agentstack_auto_sync_all_clones_behind_canonical() {
  local canonical="$1" origin="$2"
  local clone failed=0

  while IFS= read -r clone; do
    [[ -n "$clone" ]] || continue
    # An agent rebases its own branch before merging it; leave its worktree alone.
    _agent_session_is_clone_worktree "$clone" && continue
    if ! _agentstack_sync_clone_behind_canonical "$clone" "$canonical"; then
      failed=1
    fi
  done < <(agent_session_clones_list "$origin")

  [[ "$failed" -eq 0 ]]
}

# Pick the session clone farthest ahead of canonical (tie: newest HEAD commit).
_agentstack_pick_handoff_clone() {
  local canonical="$1" origin="$2" repo_name="$3" force="${4:-0}"
  local agentstack_last=0 init_time skipped=0
  local candidate best_dir="" best_ahead=-1 best_time=0 ahead t

  if [[ -f "${canonical}/.git/agentstack-ask-last" ]]; then
    agentstack_last=$(tr -d '[:space:]' < "${canonical}/.git/agentstack-ask-last")
    [[ "$agentstack_last" =~ ^[0-9]+$ ]] || agentstack_last=0
  fi

  while IFS= read -r candidate; do
    [[ -n "$candidate" ]] || continue
    [[ "$(git -C "$candidate" branch --show-current)" == main ]] \
      || _agent_session_shares_canonical "$candidate" || continue

    if [[ "$force" == 1 && "$agentstack_last" -gt 0 ]]; then
      init_time=$(_agentstack_session_init_time "$candidate")
      if [[ "$init_time" -le "$agentstack_last" ]]; then
        skipped=$((skipped + 1))
        continue
      fi
    fi

    ahead=$(_agentstack_clone_ahead_of_canonical "$candidate" "$canonical")
    [[ "$ahead" == '?' ]] && continue
    t=$(git -C "$candidate" log -1 --format=%ct 2>/dev/null) || t=0
    if [[ "$ahead" -gt "$best_ahead" ]] \
        || { [[ "$ahead" -eq "$best_ahead" ]] && [[ "$t" -gt "$best_time" ]]; }; then
      best_ahead=$ahead
      best_time=$t
      best_dir=$candidate
    fi
  done < <(agent_session_clones_list "$origin")

  if [[ -z "$best_dir" ]]; then
    if [[ "$force" == 1 && "$agentstack_last" -gt 0 ]]; then
      echo "agentstack: --force: no session clone initialized after the last agentstack sync for ${repo_name}" >&2
      echo "agentstack:   last agentstack sync: $(date -d "@${agentstack_last}" '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null || date -r "$agentstack_last" '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null || echo "@${agentstack_last}")" >&2
      if [[ "$skipped" -gt 0 ]]; then
        echo "agentstack:   ignored ${skipped} older session clone(s); align a new session (init_*_session.sh) or omit --force" >&2
      fi
    else
      echo "agentstack: no session clone for ${repo_name}" >&2
    fi
    return 1
  fi

  if [[ "$force" == 1 && "$skipped" -gt 0 ]]; then
    echo "agentstack: --force: ignored ${skipped} session clone(s) initialized before last agentstack sync" >&2
  fi

  printf '%s\n' "$best_dir"
  return 0
}

_agentstack_handoff_reconcile_clone() {
  local clone="$1" canonical="$2"
  local ahead behind branch stashed=0
  # Linked git worktrees share canonical's repo/config; a local-sync remote + rebase
  # would pollute shared config and is unnecessary. Skip (not yet supported).
  if _agent_session_shares_canonical "$clone"; then
    _agentstack_warn "agentstack: skipping linked git worktree (handoff not yet supported): ${clone}"
    return 0
  fi
  _agentstack_ensure_local_sync_remote "$clone" "$canonical"
  git -C "$clone" fetch -q local-sync main \
    || { _agentstack_err "agentstack: fetch local-sync/main failed in session clone"; return 1; }
  if _agentstack_clone_has_dirty_worktree "$clone"; then
    _agentstack_info "agentstack: stashing uncommitted session-clone work before reconcile..."
    git -C "$clone" stash push -u -m "agentstack-handoff-reconcile-$(date +%s)" \
      || { _agentstack_err "agentstack: failed to stash uncommitted changes"; return 1; }
    stashed=1
  fi
  if [[ -f "${clone}/.agentstack-bump" ]]; then
    _agentstack_handoff_reconcile_pop_stash "$clone" "$stashed"
    _agentstack_err "agentstack: session clone has pending .agentstack-bump; apply it before agentstack sync"
    return 1
  fi
  ahead=$(_agentstack_clone_ahead_of_canonical "$clone" "$canonical")
  behind=$(_agentstack_clone_behind_canonical "$clone" "$canonical")
  if [[ "$behind" == 0 && "$ahead" == 0 ]]; then
    _agentstack_handoff_reconcile_pop_stash "$clone" "$stashed"
    return 0
  fi
  if [[ "$behind" -gt 0 && "$ahead" == 0 ]]; then
    _agentstack_info "agentstack: session clone behind canonical -- fast-forwarding to local-sync/main"
    git -C "$clone" merge --ff-only local-sync/main \
      || { _agentstack_handoff_reconcile_pop_stash "$clone" "$stashed"; _agentstack_err "agentstack: ff-only merge failed"; return 1; }
    # merge/rebase advances the index but does not recurse into submodules; realign
    # the .agentstack checkout so a bump does not linger as a "modified"
    # (new commits) dirty state that the next sync would auto-commit as a revert.
    git -C "$clone" submodule update --recursive >/dev/null 2>&1 || true
    _agentstack_handoff_reconcile_pop_stash "$clone" "$stashed"
    return 0
  fi
  _agentstack_info "agentstack: session clone diverged from canonical -- rebasing onto local-sync/main (canonical wins)"
  branch=$(git -C "$clone" branch --show-current 2>/dev/null || echo main)
  # A pure reword of an already-synced commit is patch-identical and git rebase
  # drops it silently -- the clone realigns to canonical (canonical's message
  # stays authoritative). A conflict here means the clone rewrote a commit that
  # canonical already has AND changed its content. Canonical is authoritative, so
  # do not force the clone's version onto it: abort (clone left clean, commits
  # intact) and have the agent re-apply only net-new work on top of canonical.
  if ! git -C "$clone" rebase local-sync/main; then
    git -C "$clone" rebase --abort 2>/dev/null || true
    _agentstack_handoff_reconcile_pop_stash "$clone" "$stashed"
    _agentstack_err "agentstack: clone rewrote a commit already in canonical; canonical is authoritative."
    _agentstack_err "agentstack:   rebase aborted -- clone left clean, your commits intact."
    _agentstack_err "agentstack:   Do NOT amend/rewrite an already-synced commit. Re-apply only your"
    _agentstack_err "agentstack:   NET-NEW changes as a fresh commit on top of canonical, then re-run agentstack sync:"
    _agentstack_err "agentstack:     git -C '${clone}' reset --soft local-sync/main && git -C '${clone}' commit"
    _agentstack_err "agentstack:   If the rewrite is intended, make the clone win instead (see agentstack list for <n>):"
    _agentstack_err "agentstack:     agentstack sync --session-clone=<n>"
    return 1
  fi
  git -C "$clone" submodule update --recursive >/dev/null 2>&1 || true
  _agentstack_handoff_reconcile_pop_stash "$clone" "$stashed"
  return 0
}

_agentstack_handoff_preflight() {
  local clone="$1" canonical="$2"
  local behind
  behind=$(_agentstack_clone_behind_canonical "$clone" "$canonical")
  [[ "$behind" == 0 || "$behind" == '?' ]] && return 0
  _agentstack_info "agentstack: selected clone is ${behind} commit(s) behind canonical -- reconciling"
  _agentstack_handoff_reconcile_clone "$clone" "$canonical"
}

# Sync hands off only main. Report session work that is not there yet.
_agentstack_warn_unmerged_branches() {
  local origin="$1" clone branch n
  while IFS= read -r clone; do
    [[ -n "$clone" ]] || continue
    branch=$(git -C "$clone" branch --show-current)
    [[ -n "$branch" && "$branch" != main ]] || continue
    _agent_session_shares_canonical "$clone" && continue
    n=$(git -C "$clone" cherry main HEAD 2>/dev/null | grep -c '^+' || true)
    if [[ "$n" -gt 0 ]]; then
      _agentstack_warn "agentstack: not included: branch ${branch} has ${n} commit(s) its agent has not merged into the clone's main"
      _agentstack_warn "agentstack:   ${clone}"
    elif ! _agent_session_is_clone_worktree "$clone"; then
      _agentstack_warn "agentstack: skipped: clone is on branch ${branch}, not main: ${clone}"
    fi
  done < <(agent_session_clones_list "$origin")
}

# Path of the worktree that has $1's main branch checked out, or empty.
_agentstack_clone_main_worktree() {
  git -C "$1" worktree list --porcelain | awk '
    /^worktree / { path = substr($0, 10) }
    $0 == "branch refs/heads/main" { print path }'
}

# After canonical main was replaced: a clone working on another branch still has the
# old main, and the next branch merge would bring the removed commits back. Move it,
# unless it is checked out somewhere (realigned there) or holds commits of its own.
_agentstack_move_stale_clone_main() {
  local clone="$1" old_main="$2"
  [[ -z "$(_agentstack_clone_main_worktree "$clone")" ]] || return 0
  if git -C "$clone" merge-base --is-ancestor main "$old_main" 2>/dev/null; then
    git -C "$clone" branch -q -f main local-sync/main
  else
    _agentstack_warn "agentstack: main of this clone has commits of its own; not realigned: ${clone}"
    return 1
  fi
}

_agentstack_push() {
  local sync_target="$1"
  local force="${2:-0}" handle_stashes="${3:-0}"
  local origin_target best_dir="" commit repo_name ahead pushed=0

  sync_target=$(readlink -f "$sync_target")
  [[ -d "${sync_target}/.git" ]] || {
    echo "agentstack: not a git repo: $sync_target" >&2
    return 1
  }

  _agentstack_guard_active_sessions "$sync_target" || return 1

  origin_target=$(git -C "$sync_target" remote get-url origin 2>/dev/null) || {
    echo "agentstack: canonical local repo has no origin remote: $sync_target" >&2
    return 1
  }

  repo_name=$(basename "$sync_target")

  _agentstack_canonical_assert_not_behind_origin "$sync_target" || return 1
  _agentstack_auto_sync_all_clones_behind_canonical "$sync_target" "$origin_target" || return 1

  _agentstack_warn_unmerged_branches "$origin_target"
  best_dir=$(_agentstack_pick_handoff_clone "$sync_target" "$origin_target" "$repo_name" "$force") || return 1

  # Linked git worktrees share canonical's repo/config, so the local-sync push
  # handoff (and origin hardening) do not apply and could corrupt canonical. Not yet
  # supported -- guard rather than do something harmful. (Full clones proceed.)
  if _agent_session_shares_canonical "$best_dir"; then
    _agentstack_err "agentstack: selected worktree is a linked git worktree (shares canonical's repo):"
    _agentstack_err "agentstack:   ${best_dir}"
    _agentstack_err "agentstack: 'agentstack sync' handoff for linked worktrees is not yet supported."
    _agentstack_err "agentstack:   commit there, then merge/rebase its branch into canonical main manually."
    return 1
  fi

  _agentstack_canonical_move_wip_to_clone "$sync_target" "$best_dir" "$handle_stashes" || return 1
  _agentstack_handoff_preflight "$best_dir" "$sync_target" || return 1

  ahead=$(_agentstack_clone_ahead_of_canonical "$best_dir" "$sync_target")
  _agentstack_print_handoff_report "$sync_target" "$origin_target" "$repo_name" "$best_dir"

  if [[ "$ahead" == 0 ]]; then
    _agentstack_info "agentstack: nothing to handoff (no session clone ahead of canonical)"
    return 0
  fi

  _agentstack_ensure_local_sync_remote "$best_dir" "$sync_target"

  commit=$(git -C "$best_dir" log -1 --oneline)
  echo "agentstack: ${commit}"
  echo "agentstack: ${best_dir} -> ${sync_target}"
  git -C "$best_dir" push local-sync main \
    || { _agentstack_err "agentstack: push to canonical failed -- canonical unchanged"; return 1; }
  pushed=1

  # The push lands in canonical's checked-out main via receive.denyCurrentBranch=
  # updateInstead, which refreshes the SUPERPROJECT worktree/index but does NOT
  # recurse into submodules. If the handoff advanced the .agentstack pointer,
  # canonical's submodule checkout is left at the old commit -- surfacing as a
  # spurious "modified: .agentstack (new commits)" that reverts the bump.
  # Reconcile submodule worktrees with the freshly updated index. No --init, so
  # only already-checked-out submodules are touched.
  git -C "$sync_target" submodule update --recursive >/dev/null 2>&1 || true

  date +%s > "${sync_target}/.git/agentstack-ask-last"

  # Handoff advances canonical; other session clones may now be behind.
  if [[ "$pushed" == 1 ]]; then
    _agentstack_auto_sync_all_clones_behind_canonical "$sync_target" "$origin_target" || return 1
  fi
}

# Move the other session clones off a canonical history that was just replaced.
# Only each clone's own commits are carried over (rebase --onto): a plain rebase
# would replay the removed commits, and the next agentstack sync would hand them back.
# $3 is the clone that won, $4 the old canonical main, $5 a canonical branch holding it.
_agentstack_realign_clones_after_replace() {
  local canonical="$1" origin="$2" winner="$3" old_main="$4" backup="$5"
  local clone base failed=0

  git -C "$winner" fetch -q local-sync main || true
  _agentstack_move_stale_clone_main "$winner" "$old_main" || failed=1

  while IFS= read -r clone; do
    [[ -n "$clone" && "$clone" != "$winner" ]] || continue
    if _agent_session_shares_canonical "$clone" \
        || [[ -z "$(git -C "$clone" branch --show-current 2>/dev/null)" ]]; then
      _agentstack_warn "agentstack: not realigned (worktree of canonical, or no branch checked out): ${clone}"
      failed=1
      continue
    fi
    _agentstack_ensure_local_sync_remote "$clone" "$canonical"
    if ! git -C "$clone" fetch -q local-sync main "$backup" \
        || ! base=$(git -C "$clone" merge-base HEAD "$old_main"); then
      _agentstack_warn "agentstack: not realigned (cannot compare with the old canonical main): ${clone}"
      failed=1
      continue
    fi
    if git -C "$clone" rebase -q --autostash --onto local-sync/main "$base"; then
      git -C "$clone" submodule update --recursive >/dev/null 2>&1 || true
      _agentstack_info "agentstack: realigned session clone: ${clone}"
      _agentstack_move_stale_clone_main "$clone" "$old_main" || failed=1
    else
      git -C "$clone" rebase --abort 2>/dev/null || true
      _agentstack_warn "agentstack: not realigned (its own commits conflict with the new main): ${clone}"
      _agentstack_warn "agentstack:   resolve: git -C '${clone}' rebase --onto local-sync/main ${base}"
      failed=1
    fi
  done < <(agent_session_clones_list "$origin")

  if [[ "$failed" == 1 ]]; then
    _agentstack_warn "agentstack: fix the clones above before the next agentstack sync, or it may bring removed commits back"
  fi
  return 0
}

# agentstack sync --session-clone=<n>: session clone #n wins over canonical. Unpublished
# canonical commits that the clone lacks are removed from main, after a prompt.
# Commits already on origin/main are never removed.
_agentstack_replace_from_clone() {
  local canonical="$1" index="$2"
  local origin clone old_main new_main removed added backup confirm

  canonical=$(readlink -f "$canonical")
  [[ -d "${canonical}/.git" ]] || { _agentstack_err "agentstack: not a git repo: ${canonical}"; return 1; }
  _agentstack_guard_active_sessions "$canonical" || return 1
  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _agentstack_err "agentstack: canonical local repo has no origin remote: ${canonical}"
    return 1
  }

  # Resolve the number first: anything that moves a clone's main can reorder the list.
  clone=$(_agentstack_session_clone_at_index "$origin" "$index") || {
    _agentstack_err "agentstack: no session clone #${index} (see: agentstack list)"
    return 1
  }
  if _agent_session_shares_canonical "$clone"; then
    _agentstack_err "agentstack: session clone #${index} is a linked worktree of canonical (not supported): ${clone}"
    return 1
  fi
  if [[ -z "$(git -C "$clone" branch --show-current)" ]]; then
    _agentstack_err "agentstack: session clone #${index} has no branch checked out: ${clone}"
    return 1
  fi
  if [[ -f "${clone}/.agentstack-bump" ]]; then
    _agentstack_err "agentstack: session clone has pending .agentstack-bump; apply it before agentstack sync"
    return 1
  fi
  if [[ "$(git -C "$canonical" branch --show-current)" != main ]]; then
    _agentstack_err "agentstack: canonical is not on main: ${canonical}"
    return 1
  fi
  if [[ -n "$(git -C "$canonical" status --porcelain --untracked-files=no --ignore-submodules)" ]]; then
    _agentstack_err "agentstack: canonical has uncommitted changes -- commit or stash them first"
    return 1
  fi

  _agentstack_canonical_assert_not_behind_origin "$canonical" || return 1

  _agentstack_ensure_local_sync_remote "$clone" "$canonical"
  git -C "$clone" fetch -q local-sync main \
    || { _agentstack_err "agentstack: fetch local-sync/main failed in session clone"; return 1; }
  old_main=$(git -C "$clone" rev-parse local-sync/main) || return 1
  new_main=$(git -C "$clone" rev-parse HEAD) || return 1
  if [[ "$old_main" == "$new_main" ]]; then
    _agentstack_info "agentstack: nothing to do -- canonical already matches session clone #${index}"
    return 0
  fi

  # Published history must survive: origin/main has to be contained in the clone.
  local published
  published=$(git -C "$canonical" rev-parse -q --verify origin/main) || {
    _agentstack_err "agentstack: canonical has no origin/main, so published commits cannot be told apart"
    return 1
  }
  if ! git -C "$clone" merge-base --is-ancestor "$published" "$new_main" 2>/dev/null; then
    _agentstack_err "agentstack: session clone #${index} lacks commits already published on origin/main"
    _agentstack_err "agentstack:   published history is never removed -- rebase the clone onto origin/main first"
    return 1
  fi

  removed=$(git -C "$clone" log --oneline "${new_main}..${old_main}") || return 1
  added=$(git -C "$clone" log --oneline "${old_main}..${new_main}") || return 1

  _agentstack_warn "agentstack: session clone #${index} will win over canonical"
  echo "  session clone: ${clone}"
  echo "  canonical:     ${canonical}"
  echo ""
  echo "Commits REMOVED from canonical main:"
  printf '%s\n' "${removed:-(none)}" | sed 's/^/  - /'
  echo ""
  echo "Commits ADDED from the session clone:"
  printf '%s\n' "${added:-(none)}" | sed 's/^/  + /'
  echo ""
  if git -C "$clone" diff --quiet "$old_main" "$new_main"; then
    echo "File contents: identical before and after"
  else
    echo "File changes in canonical:"
    git -C "$clone" --no-pager diff --stat "$old_main" "$new_main"
  fi
  if _agentstack_clone_has_dirty_worktree "$clone"; then
    _agentstack_warn "agentstack: the session clone has uncommitted work, which is NOT included"
  fi
  echo ""

  confirm=""
  read -r -p "agentstack: replace canonical main with session clone #${index}? [y/N] " confirm </dev/tty \
    || { _agentstack_err "agentstack: aborted -- no tty to confirm on"; return 1; }
  if [[ "${confirm,,}" != y && "${confirm,,}" != yes ]]; then
    _agentstack_info "agentstack: aborted -- canonical unchanged"
    return 1
  fi

  backup="agentstack-replaced/$(date +%Y%m%d-%H%M%S)"
  git -C "$canonical" branch "$backup" "$old_main" \
    || { _agentstack_err "agentstack: could not create backup branch ${backup}"; return 1; }

  # The lease rejects the push if canonical main moved while the prompt was open.
  if ! git -C "$clone" push --force-with-lease="main:${old_main}" local-sync "${new_main}:refs/heads/main"; then
    git -C "$canonical" branch -q -D "$backup" || true
    _agentstack_err "agentstack: push to canonical failed -- canonical unchanged"
    return 1
  fi
  git -C "$canonical" submodule update --recursive >/dev/null 2>&1 || true
  date +%s > "${canonical}/.git/agentstack-ask-last"

  _agentstack_ok "agentstack: canonical main is now $(git -C "$canonical" log -1 --oneline main)"
  _agentstack_info "agentstack: old main saved as branch ${backup}; to undo:"
  _agentstack_info "agentstack:   git -C '${canonical}' reset --keep ${backup}"

  _agentstack_realign_clones_after_replace "$canonical" "$origin" "$clone" "$old_main" "$backup"
}

_agentstack_resolve_sync_target() {
  local repo_arg="${1:-}"
  local here sync_target base in_clone

  if [[ -n "$repo_arg" ]]; then
    sync_target=$(_agentstack_sync_root "$repo_arg") || {
      echo "agentstack: no canonical local repo found for: ${repo_arg}" >&2
      echo "agentstack:   set AGENTSTACK_PROJECT_ROOTS to the dir(s) holding your checkouts" >&2
      return 1
    }
  else
    here=$(git rev-parse --show-toplevel 2>/dev/null) || {
      echo "agentstack: not in a git repo (pwd-oriented -- cd to the repo first)" >&2
      return 1
    }
    here=$(readlink -f "$here")

    # Is pwd inside one of the agent session-clone parents?
    in_clone=0
    local IFS=:
    for base in ${AGENT_SESSION_CLONE_PARENT}; do
      [[ -n "$base" ]] || continue
      [[ "$here" == "$base"/* ]] && { in_clone=1; break; }
    done
    if [[ "$in_clone" == 1 ]]; then
      sync_target=$(_agentstack_sync_target_from_worktree "$here") || {
        echo "agentstack: cannot resolve canonical local repo from: $here" >&2
        return 1
      }
    else
      sync_target="$here"
    fi
  fi

  printf '%s\n' "$(readlink -f "$sync_target")"
}

# Refuse to push over a non-SSH origin. HTTPS hangs on an interactive
# username/password prompt (and GitHub no longer accepts a plain password
# there anyway -- only a PAT), which blocks agentstack up / agentstack publish outright and,
# in agentstack publish's per-consumer loop, would stall every consumer behind it.
# SSH is the only remote scheme agentstack ever pushes over.
_agentstack_require_ssh_remote() {
  local repo="$1" url
  url=$(git -C "$repo" remote get-url origin 2>/dev/null) || return 0
  case "$url" in
    git@*|ssh://*) return 0 ;;
  esac
  _agentstack_err "origin is not an SSH remote (${url}) -- agentstack only pushes over SSH"
  _agentstack_err "fix: git -C ${repo} remote set-url origin git@<host>:<owner>/<repo>.git"
  return 1
}

agentstack_up()
{
  local -a _agentstack_argv
  _as_cli_parse_global_flags _agentstack_argv "$@" || return 1
  set -- "${_agentstack_argv[@]}"
  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_up
    return 0
  fi
  if [[ "${1:-}" == "trim" ]]; then
    shift
    agentstack_up_trim "$@"
    return $?
  fi

  _agentstack_guard_human_only "agentstack up" || return 1

  _agentstack_parse_args "$@" || return 1

  if [[ "$_AGENTSTACK_PARSE_HELP" == 1 ]]; then
    agentstack_help_up
    return 0
  fi

  if [[ "$_AGENTSTACK_PARSE_SYNC" != 1 ]] && [[ "$_AGENTSTACK_PARSE_FORCE" == 1 || "$_AGENTSTACK_PARSE_STASHES" == 1 || -n "$_AGENTSTACK_PARSE_FROM_CLONE" ]]; then
    _agentstack_err "agentstack up: -f/--force, --stashes, and --session-clone configure the agentstack sync handoff and require --sync (try: agentstack up --sync -f)"
    return 1
  fi

  local sync_target
  sync_target=$(_agentstack_resolve_sync_target "") || return 1

  if [[ -n "$_AGENTSTACK_PARSE_FROM_CLONE" ]]; then
    _agentstack_replace_from_clone "$sync_target" "$_AGENTSTACK_PARSE_FROM_CLONE" || return 1
  elif [[ "$_AGENTSTACK_PARSE_SYNC" == 1 ]]; then
    _agentstack_push "$sync_target" "$_AGENTSTACK_PARSE_FORCE" "$_AGENTSTACK_PARSE_STASHES" || return 1
  fi

  _agentstack_require_ssh_remote "$sync_target" || return 1

  _agentstack_info "agentstack up: ${sync_target} -> origin main"
  git -C "$sync_target" push origin main
}

# agentstack drop (upstream) -- copy generic work from a consumer clone into agentstack.
_agentstack_drop_upstream() {
  local src="$1" dest="${2:-}" here base in_clone=0 as_origin abs_src rel
  local best="" best_t=0 cand t target session_guid desc ledger

  here=$(git rev-parse --show-toplevel 2>/dev/null) || {
    _agentstack_err "agentstack drop: not in a git repo"
    return 1
  }
  here=$(readlink -f "$here")

  local IFS=:
  for base in ${AGENT_SESSION_CLONE_PARENT}; do
    [[ -n "$base" ]] || continue
    [[ "$here" == "$base"/* ]] && { in_clone=1; break; }
  done
  unset IFS
  if [[ "$in_clone" != 1 ]]; then
    _agentstack_err "agentstack drop: upstream drop runs only from a consumer session clone"
    return 1
  fi

  as_origin=$(git -C "${here}/.agentstack" remote get-url origin 2>/dev/null) || {
    _agentstack_err "agentstack drop: no .agentstack submodule here -- not a consumer clone"
    return 1
  }

  abs_src=$(readlink -f "$src" 2>/dev/null) || { _agentstack_err "agentstack drop: not found: $src"; return 1; }
  [[ -e "$abs_src" ]] || { _agentstack_err "agentstack drop: not found: $src"; return 1; }
  case "$abs_src" in
    "$here"/*) rel="${abs_src#"${here}/"}" ;;
    *) _agentstack_err "agentstack drop: <src> must be inside this clone: $abs_src"; return 1 ;;
  esac
  [[ -n "$dest" ]] || dest="$rel"

  while IFS= read -r cand; do
    [[ -n "$cand" ]] || continue
    [[ "$cand" == "$here" ]] && continue
    _agent_session_is_shared_clone "$cand" && continue
    t=$(git -C "$cand" log -1 --format=%ct 2>/dev/null) || continue
    if [[ "$t" -gt "$best_t" ]]; then
      best_t=$t
      best="$cand"
    fi
  done < <(agent_session_clones_list "$as_origin")

  if [[ -z "$best" ]]; then
    _agentstack_err "agentstack drop: no agentstack session clone found (origin: $as_origin)"
    _agentstack_err "agentstack drop:   create one ('agentstack new <branch>' in the agentstack repo) and retry"
    return 1
  fi

  target="${best}/${dest}"
  mkdir -p "$(dirname "$target")"
  cp -r "$abs_src" "$target"

  session_guid=$(basename "$here")
  desc="$(basename "$src")"
  ledger="${here}/.agentstack-dropits"

  if [[ -f "$target" ]]; then
    if ! grep -q '^Dropit-Id:' "$target" 2>/dev/null; then
      { printf 'Dropit-Id: %s\n\n' "$session_guid"; cat "$target"; } > "${target}.dropit-tmp"
      mv "${target}.dropit-tmp" "$target"
    fi
  else
    _agentstack_warn "agentstack drop: multi-file drop; ensure each file carries Dropit-Id: ${session_guid}"
  fi

  if [[ -f "$ledger" ]] && grep -qF "$session_guid" "$ledger" 2>/dev/null; then
    _agentstack_warn "agentstack drop: ledger already lists ${session_guid} in ${ledger}"
  else
    printf '%s  %s\n' "$session_guid" "$desc" >> "$ledger"
    _agentstack_info "agentstack drop: recorded ${session_guid} in ${ledger} (commit this file in the consumer)"
  fi

  _agentstack_info "agentstack drop: ${rel}  ->  ${best}/${dest}"
  _agentstack_info "agentstack drop: review + commit in the agentstack clone, then agentstack sync."
  return 0
}

# A shared clone holds the branches of every session, so it can only go when no
# worktree uses it and every branch has landed.
_agentstack_drop_check_shared_clone() {
  local clone="$1" canonical="$2" ref sha others
  others=$(git -C "$clone" worktree list --porcelain | grep '^worktree ' | tail -n +2)
  if [[ -n "$others" ]]; then
    _agentstack_err "agentstack drop: the shared clone is still used by these worktrees; remove them first:"
    while IFS= read -r ref; do _agentstack_err "agentstack drop:   ${ref#worktree }"; done <<< "$others"
    return 1
  fi
  while read -r sha ref; do
    git -C "$canonical" merge-base --is-ancestor "$sha" main 2>/dev/null && continue
    _agentstack_err "agentstack drop: the shared clone has a branch not yet in canonical: ${ref}"
    return 1
  done < <(git -C "$clone" for-each-ref --format='%(objectname) %(refname:short)' refs/heads)
  return 0
}

# Session clones for origin $1 without the shared clone, which bulk removal
# (drop, trim) must never touch.
_agentstack_removable_clones_list() {
  local clone
  while IFS= read -r clone; do
    [[ -n "$clone" ]] || continue
    _agent_session_is_shared_clone "$clone" || printf '%s\n' "$clone"
  done < <(agent_session_clones_list "$1")
}

# Archive and remove one session clone; roll dirty work into survivor when set.
_agentstack_drop_session_clone() {
  local clone="$1" survivor="$2" canonical="$3"
  local archive_dir detail

  clone=$(readlink -f "$clone")
  [[ -n "$survivor" ]] && survivor=$(readlink -f "$survivor")

  if ! _agent_session_clone_is_valid "$clone" "$(git -C "$canonical" remote get-url origin 2>/dev/null)"; then
    _agentstack_err "agentstack drop: not a session clone (nested .agentstack submodule?)"
    _agentstack_err "agentstack drop:   ${clone}"
    _agentstack_err "agentstack drop: session clones have a .git directory; see: agentstack list"
    return 1
  fi

  if _agent_session_is_shared_clone "$clone"; then
    _agentstack_drop_check_shared_clone "$clone" "$canonical" || return 1
  fi

  if detail=$(_agentstack_clone_active_agent_session_detail "$clone"); then
    _agentstack_err "agentstack drop: cannot remove clone with an active agent session"
    while IFS= read -r line; do
      [[ -n "$line" ]] && _agentstack_err "agentstack drop:   ${line}"
    done <<<"$detail"
    _agentstack_err "agentstack drop:   ${clone}"
    return 1
  fi

  if _agentstack_up_trim_clone_unlanded "$clone" "$canonical"; then
    _agentstack_err "agentstack drop: clone has commits not yet in canonical -- run 'agentstack sync' (or cherry-pick) first"
    _agentstack_err "agentstack drop:   ${clone}"
    return 1
  fi

  if _agentstack_up_trim_clone_dirty "$clone"; then
    if [[ -z "$survivor" ]]; then
      _agentstack_err "agentstack drop: only session clone and dirty -- commit or clear work first"
      _agentstack_err "agentstack drop:   ${clone}"
      return 1
    fi
    _agentstack_info "agentstack drop: consolidating dirty work -> ${survivor}"
    read -r _f _c < <(_agentstack_up_trim_rollover "$clone" "$survivor")
  fi

  archive_dir=$(_agentstack_up_trim_resolve_archive_dir "$canonical" "")
  _agentstack_up_trim_archive_clone "$clone" "$archive_dir" 0 \
    || { _agentstack_err "agentstack drop: archive failed -- clone left in place"; return 1; }
  return 0
}

# agentstack drop (no args) -- archive every session clone except #1 (collapse into one).
_agentstack_drop_all() {
  local force="${1:-0}"
  local canonical origin repo_name pwd_here survivor
  local -a clones=()
  local clone agent head idx line

  canonical=$(_agentstack_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  if [[ "$pwd_here" != "$canonical" ]]; then
    _agentstack_warn "agentstack drop: pwd is not canonical -- dropping clones for ${repo_name} anyway"
    _agentstack_warn "agentstack drop:   canonical: ${canonical}"
    _agentstack_warn "agentstack drop:   pwd:       ${pwd_here}"
  fi

  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _agentstack_err "agentstack drop: canonical has no origin remote"
    return 1
  }

  mapfile -t clones < <(_agentstack_removable_clones_list "$origin")
  if [[ ${#clones[@]} -eq 0 ]]; then
    _agentstack_info "agentstack drop: no session clones for ${repo_name}"
    return 0
  fi
  if [[ ${#clones[@]} -eq 1 ]]; then
    _agentstack_info "agentstack drop: one session clone already (#1) -- nothing to drop"
    return 0
  fi

  survivor=$(readlink -f "${clones[0]}")
  agent=$(_agentstack_session_agent_kind "$survivor")
  head=$(git -C "$survivor" rev-parse --short HEAD 2>/dev/null || echo '?')
  _agentstack_info "agentstack drop: keeping #1 ${agent} @ ${head}"
  _agentstack_info "agentstack drop:   ${survivor}"
  _agentstack_info "agentstack drop: removing ${#clones[@]} other session clone(s)"

  read -r -p "agentstack drop: remove $(( ${#clones[@]} - 1 )) session clone(s), keep #1? [y/N] " line
  [[ "$line" == [yY] || "$line" == [yY][eE][sS] ]] || {
    _agentstack_info "agentstack drop: aborted"
    return 1
  }

  for ((idx=${#clones[@]}-1; idx>=1; idx--)); do
    clone=$(readlink -f "${clones[idx]}")
    agent=$(_agentstack_session_agent_kind "$clone")
    head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')
    _agentstack_info "agentstack drop: #$((idx + 1)) ${agent} @ ${head}"
    _agentstack_info "agentstack drop:   ${clone}"
    if [[ "$force" -ne 1 && "$clone" == "$pwd_here" ]]; then
      _agentstack_warn "agentstack drop: skipping your current pwd clone (use --force to include it)"
      continue
    fi
    _agentstack_drop_session_clone "$clone" "$survivor" "$canonical" || return 1
    _agentstack_ok "agentstack drop: removed #$((idx + 1)) (${agent})"
  done

  _agentstack_ok "agentstack drop: collapsed to one session clone (#1)"
  return 0
}

# agentstack drop -- archive session clone(s), or copy generic work upstream (consumer pwd).
agentstack_drop() {
  local -a _agentstack_argv clones=() rest=()
  local index canonical origin repo_name pwd_here clone survivor
  local agent head force=0 arg

  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_drop
    return 0
  fi

  _as_cli_parse_global_flags _agentstack_argv "$@" || return 1

  # Pull --force/-f out (applies to index drops: override the #1 / pwd guard).
  for arg in "${_agentstack_argv[@]}"; do
    case "$arg" in
      --force|-f) force=1 ;;
      *) rest+=("$arg") ;;
    esac
  done
  _agentstack_argv=("${rest[@]}")

  if [[ ${#_agentstack_argv[@]} -eq 0 ]]; then
    _agentstack_drop_all "$force"
    return $?
  fi
  if [[ ${#_agentstack_argv[@]} -le 2 && ! "${_agentstack_argv[0]}" =~ ^[0-9]+$ ]]; then
    _agentstack_drop_upstream "${_agentstack_argv[@]}"
    return $?
  fi
  if [[ ${#_agentstack_argv[@]} -ne 1 ]]; then
    _agentstack_err "agentstack drop: usage: agentstack drop | agentstack drop <n> | agentstack drop <src> [<dest>]"
    return 1
  fi
  index="${_agentstack_argv[0]}"
  if ! [[ "$index" =~ ^[0-9]+$ ]]; then
    _agentstack_err "agentstack drop: invalid index: ${index} (see: agentstack list)"
    return 1
  fi

  canonical=$(_agentstack_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  if [[ "$pwd_here" != "$canonical" ]]; then
    _agentstack_warn "agentstack drop: pwd is not canonical -- dropping clone for ${repo_name} anyway"
    _agentstack_warn "agentstack drop:   canonical: ${canonical}"
    _agentstack_warn "agentstack drop:   pwd:       ${pwd_here}"
  fi

  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _agentstack_err "agentstack drop: canonical has no origin remote"
    return 1
  }

  clone=$(_agentstack_session_clone_at_index "$origin" "$index") || {
    mapfile -t clones < <(agent_session_clones_list "$origin")
    _agentstack_err "agentstack drop: invalid index: ${index} (${#clones[@]} session clone(s); see: agentstack list)"
    return 1
  }
  clone=$(readlink -f "$clone")

  mapfile -t clones < <(_agentstack_removable_clones_list "$origin")
  agent=$(_agentstack_session_agent_kind "$clone")
  head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')

  _agentstack_info "agentstack drop: #${index} ${agent} @ ${head}"
  _agentstack_info "agentstack drop:   ${clone}"

  # Guard: refuse to remove the primary (#1, the 1* active rollover target) or the
  # pwd clone without --force -- the active agent session is almost always one of
  # these, and cwd-based session detection can miss a session run from canonical.
  local is_primary=0 is_pwd=0 what=""
  [[ "$index" -eq 1 ]] && is_primary=1
  [[ "$clone" == "$pwd_here" ]] && is_pwd=1
  if [[ "$force" -ne 1 && ( "$is_primary" -eq 1 || "$is_pwd" -eq 1 ) ]]; then
    [[ "$is_primary" -eq 1 ]] && what="the primary (#1, active) session clone"
    [[ "$is_pwd" -eq 1 ]] && what="${what:+${what} / }your current pwd clone"
    _agentstack_err "agentstack drop: refusing to remove ${what} without --force"
    _agentstack_err "agentstack drop:   ${clone}"
    _agentstack_err "agentstack drop: if you are sure, rerun: agentstack drop ${index} --force"
    return 1
  fi

  # Hard interactive gate: dropping the LAST agent session for the repo always
  # requires an explicit y, even with --force (no clones would remain otherwise).
  if [[ ${#clones[@]} -le 1 ]]; then
    local confirm=""
    if { exec 3</dev/tty; } 2>/dev/null; then
      read -r -p "agentstack drop: this is the LAST agent session for ${repo_name}. Drop it? [y/N] " confirm <&3
      exec 3<&-
    fi
    [[ "$confirm" == [yY] || "$confirm" == [yY][eE][sS] ]] || {
      _agentstack_info "agentstack drop: aborted -- last agent session kept"
      return 1
    }
  fi

  survivor=$(_agentstack_drop_rollover_survivor "$clone" "${clones[@]}") || survivor=""
  _agentstack_drop_session_clone "$clone" "$survivor" "$canonical" || return 1
  _agentstack_ok "agentstack drop: removed #${index} (${agent})"
  return 0
}

# Append a newline to $1 when its last byte is not one (safe to call on missing/empty).
_agentstack_ensure_trailing_newline() {
  local file="$1"
  [[ -s "$file" ]] || return 0
  [[ -n $(tail -c 1 "$file" | tr -d '\n') ]] && printf '\n' >> "$file"
  return 0
}

# Write gitignored .agentstack.env into a session worktree so init_* can align it.
_agentstack_adopt_write_env() {
  local canonical="$1" clone_path="$2" origin="$3" title="${4:-}"
  local env_file="${clone_path}/.agentstack.env" project_name

  project_name="$(basename "$canonical")"
  if [[ -f "${canonical}/.agentstack.env" ]]; then
    cp "${canonical}/.agentstack.env" "$env_file"
    # A copied env without a trailing newline would fuse with the first appended
    # line (e.g. ORIGIN_URL=...gitAGENT_SESSION_CLONE_PARENT=...). Normalize first.
    _agentstack_ensure_trailing_newline "$env_file"
    # Ensure CANONICAL_LOCAL_REPO points at the real canonical checkout.
    if grep -q '^CANONICAL_LOCAL_REPO=' "$env_file" 2>/dev/null; then
      sed -i "s|^CANONICAL_LOCAL_REPO=.*|CANONICAL_LOCAL_REPO=${canonical}|" "$env_file"
    else
      printf 'CANONICAL_LOCAL_REPO=%s\n' "$canonical" >> "$env_file"
    fi
  else
    cat > "$env_file" <<EOF
PROJECT_NAME=${project_name}
DISPLAY_NAME=${project_name}
CANONICAL_LOCAL_REPO=${canonical}
ORIGIN_URL=${origin}
EOF
  fi
  local parents
  parents=$(_agent_session_clone_parents_default)
  if grep -q '^AGENT_SESSION_CLONE_PARENT=' "$env_file" 2>/dev/null; then
    sed -i "s|^AGENT_SESSION_CLONE_PARENT=.*|AGENT_SESSION_CLONE_PARENT=${parents}|" "$env_file"
  else
    printf 'AGENT_SESSION_CLONE_PARENT=%s\n' "${parents}" >> "$env_file"
  fi
  # Optional human-set session title (agentstack adopt --title). Preferred over the
  # agent-derived title in agentstack list. Rewrite via grep+append so an arbitrary
  # title (slashes, '>', etc.) never reaches sed as a replacement string.
  if [[ -n "$title" ]]; then
    if grep -qE '^(AGENTSTACK|ASK)_SESSION_TITLE=' "$env_file" 2>/dev/null; then
      grep -vE '^(AGENTSTACK|ASK)_SESSION_TITLE=' "$env_file" > "${env_file}.tmp" \
        && mv "${env_file}.tmp" "$env_file"
    fi
    printf 'AGENTSTACK_SESSION_TITLE=%s\n' "$title" >> "$env_file"
  fi
}

# agentstack adopt [--grok|--claude] [--title T] [PATH] -- make an agent-created worktree
# agentstack-aware: write its .agentstack.env (derived from canonical) and align it via
# init_*_session.sh. For worktrees the agents created under their own ~/.grok/worktrees /
# ~/.claude/worktrees; 'agentstack new' sessions need no adopt. Idempotent. PATH defaults to pwd.
agentstack_adopt() {
  local agent="" canonical canonical_arg="" origin canonical_origin script_dir worktree gitdir
  local title="" path_arg=""
  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_adopt
    return 0
  fi
  _agentstack_guard_human_only "agentstack adopt" || return 1
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --grok) agent=grok; shift ;;
      --claude) agent=claude; shift ;;
      --canonical) shift
        [[ $# -gt 0 ]] || { _agentstack_err "agentstack adopt: --canonical requires a path"; return 1; }
        canonical_arg="$1"; shift ;;
      --canonical=*) canonical_arg="${1#--canonical=}"; shift ;;
      --title) shift
        [[ $# -gt 0 ]] || { _agentstack_err "agentstack adopt: --title requires a value"; return 1; }
        title="$1"; shift ;;
      --title=*) title="${1#--title=}"; shift ;;
      -*) _agentstack_err "agentstack adopt: unknown option: $1"; return 1 ;;
      *)
        [[ -z "$path_arg" ]] || { _agentstack_err "agentstack adopt: unexpected extra argument: $1"; return 1; }
        path_arg="$1"; shift ;;
    esac
  done
  path_arg="${path_arg:-.}"
  [[ -d "$path_arg" ]] || { _agentstack_err "agentstack adopt: path not found: ${path_arg}"; return 1; }
  worktree=$(git -C "$path_arg" rev-parse --show-toplevel 2>/dev/null) || {
    _agentstack_err "agentstack adopt: not a git repo: ${path_arg} (point at an agent-created worktree)"
    return 1
  }
  worktree=$(readlink -f "$worktree")
  origin=$(git -C "$worktree" remote get-url origin 2>/dev/null) || {
    _agentstack_err "agentstack adopt: worktree has no origin remote"; return 1
  }
  if [[ -n "$canonical_arg" ]]; then
    # Caller (e.g. agentstack discover) already knows the canonical repo -- use it
    # directly instead of re-resolving by origin URL, which can fail or match the
    # wrong checkout when several share an origin.
    canonical=$(git -C "$canonical_arg" rev-parse --show-toplevel 2>/dev/null) || {
      _agentstack_err "agentstack adopt: --canonical is not a git repo: ${canonical_arg}"; return 1
    }
    canonical=$(readlink -f "$canonical")
    canonical_origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
      _agentstack_err "agentstack adopt: --canonical repo has no origin remote: ${canonical}"; return 1
    }
    # Guard against adopting a worktree into an unrelated canonical repo.
    if [[ "$canonical_origin" != "$origin" ]]; then
      # A worktree made with 'git clone <canonical-local-path>' has its origin set
      # to that local path, not the shared origin URL -- so it fails this guard and
      # would also be invisible to agentstack's origin-URL discovery. When the worktree
      # origin resolves to the canonical repo itself, normalize it to the canonical
      # origin URL so all downstream matching works, instead of erroring out.
      local origin_resolved=""
      [[ -e "$origin" ]] && origin_resolved=$(readlink -f "$origin" 2>/dev/null || echo "$origin")
      if [[ -n "$origin_resolved" && "$origin_resolved" == "$canonical" ]]; then
        git -C "$worktree" remote set-url origin "$canonical_origin"
        origin="$canonical_origin"
        _agentstack_info "agentstack adopt: normalized worktree origin to ${canonical_origin}"
      else
        _agentstack_err "agentstack adopt: worktree origin does not match --canonical origin:"
        _agentstack_err "agentstack adopt:   worktree:  ${origin}"
        _agentstack_err "agentstack adopt:   canonical: ${canonical_origin} (${canonical})"
        return 1
      fi
    fi
  else
    canonical=$(_agentstack_sync_target_from_worktree "$worktree") || {
      _agentstack_err "agentstack adopt: cannot resolve the canonical local repo for origin ${origin}"
      _agentstack_err "agentstack adopt:   set AGENTSTACK_PROJECT_ROOTS to the dir(s) holding your canonical checkouts"
      _agentstack_err "agentstack adopt:   or pass --canonical <path> explicitly"
      return 1
    }
    canonical=$(readlink -f "$canonical")
  fi
  [[ "$worktree" != "$canonical" ]] || {
    _agentstack_err "agentstack adopt: that path is the canonical repo, not a session worktree"; return 1
  }
  # Agent kind: explicit flag wins; otherwise infer from the worktree path/marker.
  if [[ -z "$agent" ]]; then
    agent=$(_agentstack_session_agent_kind "$worktree")
    case "$agent" in
      grok|claude) _agentstack_info "agentstack adopt: inferred agent: ${agent}" ;;
      *) _agentstack_err "agentstack adopt: cannot infer agent for ${worktree} (pass --grok or --claude)"; return 1 ;;
    esac
  fi
  _agentstack_adopt_write_env "$canonical" "$worktree" "$origin" "$title"
  script_dir="${_AGENTSTACK_ALIASES_LIB_DIR}/.."
  "${script_dir}/init_agent_session.sh" "--${agent}" "$worktree" || return 1
  _agentstack_ok "agentstack adopt: ${agent} worktree ready: ${worktree}"
  if _agent_session_shares_canonical "$worktree"; then
    _agentstack_warn "agentstack adopt: this is a linked git worktree (shares canonical's repo);"
    _agentstack_warn "agentstack adopt:   'agentstack sync' handoff for linked worktrees is not yet supported --"
    _agentstack_warn "agentstack adopt:   land its branch into canonical main manually for now."
  else
    _agentstack_info "agentstack adopt: land its commits into canonical with 'agentstack sync' (run from canonical)"
  fi
}

# Print the shared clone's path for canonical $1, creating it if needed. All messages
# go to stderr. It is built in a temp dir and renamed into place, so another session
# never sees a half-made clone.
_agentstack_shared_clone_ensure() {
  local canonical="$1" origin="$2" dest tmp owner
  dest="${AGENTSTACK_SHARED_CLONES_DIR}/$(basename "$canonical")"

  if [[ ! -e "$dest" ]]; then
    mkdir -p "$AGENTSTACK_SHARED_CLONES_DIR"
    tmp=$(mktemp -d "${HOME}/.agentstack/new-clone.XXXXXX") || return 1
    _agentstack_info "agentstack new: cloning ${canonical} -> ${dest}" >&2
    if ! git clone --quiet --origin local-sync --branch main "$canonical" "${tmp}/clone" >&2 \
        || ! git -C "${tmp}/clone" remote add origin "$origin" \
        || ! git -C "${tmp}/clone" remote set-url --push origin DISABLED; then
      rm -rf "$tmp"
      _agentstack_err "agentstack new: could not clone ${canonical} (does it have a main branch?)"
      return 1
    fi
    # Claude Code's own worktree feature creates worktrees inside the repo.
    printf '/.claude/worktrees/\n' >> "${tmp}/clone/.git/info/exclude"
    # A concurrent 'agentstack new' may have won the race; its clone is checked below.
    mv -T "${tmp}/clone" "$dest" 2>/dev/null || true
    rm -rf "$tmp"
  fi

  owner=$(git -C "$dest" remote get-url local-sync 2>/dev/null) || owner=""
  if [[ ! -d "${dest}/.git" || -z "$owner" || "$(readlink -f "$owner")" != "$canonical" ]]; then
    _agentstack_err "agentstack new: ${dest} exists but is not a clone of ${canonical}"
    _agentstack_err "agentstack new:   it belongs to: ${owner:-(unknown)}"
    return 1
  fi
  printf '%s\n' "$dest"
}

# agentstack new [BRANCH] [--grok|--claude] [--title T] -- create the shared clone of
# the canonical repo at pwd (once), and with BRANCH a session worktree on that branch.
agentstack_new() {
  local -a _agentstack_argv
  local agent="" title="" branch="" canonical origin shared worktree

  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_new
    return 0
  fi
  _agentstack_guard_human_only "agentstack new" || return 1
  _as_cli_parse_global_flags _agentstack_argv "$@" || return 1
  set -- "${_agentstack_argv[@]}"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --grok|--claude) agent="${1#--}" ;;
      --title)
        [[ $# -gt 1 ]] || { _agentstack_err "agentstack new: --title requires a value"; return 1; }
        title="$2"; shift ;;
      --title=*) title="${1#--title=}" ;;
      -*) _agentstack_err "agentstack new: unknown option: $1"; return 1 ;;
      *)
        [[ -z "$branch" ]] || { _agentstack_err "agentstack new: unexpected extra argument: $1"; return 1; }
        branch="$1" ;;
    esac
    shift
  done
  if [[ -z "$branch" && -n "${agent}${title}" ]]; then
    _agentstack_err "agentstack new: --grok, --claude and --title need a BRANCH"
    return 1
  fi
  if [[ -n "$branch" ]]; then
    if [[ "$branch" == main ]] || ! git check-ref-format --branch "$branch" >/dev/null 2>&1; then
      _agentstack_err "agentstack new: not a usable branch name: ${branch}"
      return 1
    fi
    [[ -n "$agent" ]] || { _agentstack_err "agentstack new: pass --grok or --claude"; return 1; }
  fi

  canonical=$(_agentstack_resolve_sync_target "") || return 1
  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _agentstack_err "agentstack new: canonical has no origin remote: ${canonical}"
    return 1
  }
  shared=$(_agentstack_shared_clone_ensure "$canonical" "$origin") || return 1
  _agentstack_ok "agentstack new: shared clone: ${shared}"
  if [[ -z "$branch" ]]; then
    _agentstack_info "agentstack new: start a session on its own branch with: agentstack new <branch> --claude|--grok"
    return 0
  fi

  if git -C "$shared" show-ref --verify --quiet "refs/heads/${branch}"; then
    _agentstack_err "agentstack new: branch already exists in the shared clone: ${branch}"
    _agentstack_err "agentstack new:   its worktree, if any, is shown by: git -C '${shared}' worktree list"
    return 1
  fi
  worktree="${AGENTSTACK_SESSION_WORKTREES_DIR}/$(basename "$canonical")/${branch}"
  git -C "$shared" fetch -q local-sync main \
    || { _agentstack_err "agentstack new: cannot fetch canonical main"; return 1; }
  git -C "$shared" worktree add --quiet --no-track -b "$branch" "$worktree" local-sync/main \
    || { _agentstack_err "agentstack new: could not create worktree: ${worktree}"; return 1; }

  _agentstack_adopt_write_env "$canonical" "$worktree" "$origin" "$title"
  if ! "${_AGENTSTACK_ALIASES_LIB_DIR}/../init_agent_session.sh" "--${agent}" "$worktree"; then
    # Nothing has been worked on yet, so undo; the same name can then be retried.
    git -C "$shared" worktree remove --force "$worktree" && git -C "$shared" branch -q -D "$branch"
    _agentstack_err "agentstack new: session align failed; removed ${worktree}"
    return 1
  fi
  _agentstack_ok "agentstack new: ${agent} session ready on branch ${branch}: ${worktree}"
  _agentstack_info "agentstack new: the agent merges finished work into the clone's main; then run 'agentstack sync' from canonical"
}

# agentstack discover [--adopt] -- from canonical pwd, list agent worktrees for this repo
# (by origin URL) and whether each is adopted (has .agentstack.env). With
# --adopt, adopt any that are not yet agentstack-aware.
agentstack_discover() {
  local -a _agentstack_argv clones=()
  local do_adopt=0 arg canonical origin repo_name clone n_unadopted=0

  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_discover
    return 0
  fi
  _as_cli_parse_global_flags _agentstack_argv "$@" || return 1
  for arg in "${_agentstack_argv[@]}"; do
    case "$arg" in
      --adopt) do_adopt=1 ;;
      *) _agentstack_err "agentstack discover: unexpected argument: ${arg}"; return 1 ;;
    esac
  done

  canonical=$(_agentstack_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _agentstack_err "agentstack discover: canonical has no origin remote"; return 1
  }

  _agentstack_info "agentstack discover: ${repo_name} -- agent worktrees under: ${AGENT_SESSION_CLONE_PARENT}"
  mapfile -t clones < <(agent_session_clones_list "$origin")
  if [[ ${#clones[@]} -eq 0 ]]; then
    _agentstack_info "agentstack discover: none found (start one with: agentstack new <branch>)"
    return 0
  fi
  for clone in "${clones[@]}"; do
    if _agent_session_is_shared_clone "$clone"; then
      _agentstack_info "agentstack discover:   [shared]    ${clone}"
    elif [[ -f "${clone}/.agentstack.env" ]]; then
      _agentstack_info "agentstack discover:   [adopted]   ${clone}"
    else
      n_unadopted=$((n_unadopted + 1))
      _agentstack_warn "agentstack discover:   [unadopted] ${clone}"
      if [[ "$do_adopt" == 1 ]]; then
        # Pass the canonical this discover already resolved, so adoption never
        # re-resolves by origin URL (which could fail or match the wrong checkout).
        agentstack_adopt --canonical "$canonical" "$clone" \
          || _agentstack_err "agentstack discover:   adopt failed for ${clone}"
      fi
    fi
  done
  if [[ "$n_unadopted" -gt 0 && "$do_adopt" != 1 ]]; then
    _agentstack_info "agentstack discover: adopt with 'agentstack adopt <path>' (or rerun: agentstack discover --adopt)"
  fi
  return 0
}

# agentstack up trim -- consolidate and prune stale agent session clones for a consumer.
# See docs/agentstack.md and workflow.md.

_agentstack_up_trim_load_env() {
  local canonical="$1" env_file="${canonical}/.agentstack.env"
  PROJECT_NAME="$(basename "$canonical")"
  # Reset before sourcing so one consumer's value does not leak into the next (--all).
  AGENTSTACK_CLONE_ARCHIVE_DIR=""
  [[ -f "$env_file" ]] || return 0
  # Skip ACTIVE_GUARD_PGREP: an unquoted pattern such as consumer_repo (build|flash)
  # is a syntax error that drops every later line. _agentstack_guard_active_sessions
  # reads it with sed instead.
  # shellcheck source=/dev/null
  source <(grep -v '^[[:space:]]*ACTIVE_GUARD_PGREP=' "$env_file")
  agent_session_clone_parents_normalize
  return 0
}

# Returns: 0 ok to trim; 2 skip (consumer CLI / long-running tool active -- a
# benign skip, NOT a failure); 1 real error (env load failed).
_agentstack_up_trim_guard() {
  local canonical="$1" name="$2"
  _agentstack_up_trim_load_env "$canonical" || return 1
  if ! _agentstack_guard_active_sessions "$canonical"; then
    echo "agentstack up trim: ${name} CLI active (ACTIVE_GUARD_PGREP) -- skipping" >&2
    return 2
  fi
}

_agentstack_up_trim_clone_mtime() {
  stat -c %Y "$(_agent_session_gitdir "$1")" 2>/dev/null || stat -c %Y "$1" 2>/dev/null || echo 0
}

_agentstack_up_trim_clone_dirty() {
  [[ -n "$(git -C "$1" status --porcelain 2>/dev/null)" ]]
}

# True when the clone has commits not yet handed off to canonical (these would be
# lost if the clone were removed). "Landed" means the clone HEAD is an ancestor of
# canonical's main (i.e. reached canonical via agentstack sync / local-sync). Pushing
# canonical to origin is a separate human step and does NOT gate drop/trim --
# work already in canonical is durable even before git push.
_agentstack_up_trim_clone_unlanded() {
  local clone="$1" canonical="$2" head
  head=$(git -C "$clone" rev-parse HEAD 2>/dev/null) || return 1
  ! git -C "$canonical" merge-base --is-ancestor "$head" main 2>/dev/null || return 1
  # The clone's main may have been rebased onto canonical after the branch was merged,
  # leaving older copies of landed commits on the branch: compare by content too.
  _agent_session_is_clone_worktree "$clone" || return 0
  git -C "$clone" fetch -q local-sync main || return 0
  _agentstack_branch_has_unlanded "$clone" HEAD
}

# True unless every commit of $2 is in local-sync/main, as itself or as an identical
# patch. Merge commits have no patch to compare, so they count as unlanded.
_agentstack_branch_has_unlanded() {
  local out merges
  git -C "$1" merge-base --is-ancestor "$2" local-sync/main && return 1
  merges=$(git -C "$1" rev-list --merges "local-sync/main..$2") || return 0
  [[ -z "$merges" ]] || return 0
  out=$(git -C "$1" cherry local-sync/main "$2") || return 0
  [[ "$out" == *"+ "* ]]
}

_agentstack_up_trim_harness() {
  local clone="$1" parents base
  parents="${AGENT_SESSION_CLONE_PARENT}"
  clone=$(readlink -f "$clone")
  local IFS=:
  for base in $parents; do
    [[ -n "$base" ]] || continue
    if [[ "$clone" == "$base"/* ]]; then
      case "$base" in
        */.claude/worktrees) printf 'claude'; return 0 ;;
        */.grok/worktrees) printf 'grok'; return 0 ;;
        *claude*) printf 'claude'; return 0 ;;
        *grok*) printf 'grok'; return 0 ;;
      esac
    fi
  done
  printf 'agent'
}

_agentstack_up_trim_resolve_archive_dir() {
  local canonical="$1" override="$2" name
  _agentstack_up_trim_load_env "$canonical"
  name="${PROJECT_NAME:-$(basename "$canonical")}"
  if [[ -n "$override" ]]; then
    printf '%s\n' "$override"
    return 0
  fi
  if [[ -n "${AGENTSTACK_CLONE_ARCHIVE_DIR:-}" ]]; then
    printf '%s\n' "${AGENTSTACK_CLONE_ARCHIVE_DIR}"
    return 0
  fi
  printf '%s\n' "${HOME}/.agentstack/archives/${name}/agent_clones"
}

_agentstack_up_trim_rollover() {
  local old="$1" target="$2"
  local stash_sha patch relpath files=0 conflicts=0 tracked untracked

  stash_sha=$(git -C "$old" stash create --include-untracked 2>/dev/null) || stash_sha=""
  if [[ -n "$stash_sha" ]]; then
    mapfile -t tracked < <(git -C "$old" diff --name-only HEAD 2>/dev/null)
    mapfile -t untracked < <(git -C "$old" ls-files --others --exclude-standard 2>/dev/null)
    files=$((${#tracked[@]} + ${#untracked[@]}))
    if ! git -C "$target" stash apply "$stash_sha" 2>/dev/null; then
      conflicts=1
    fi
    if [[ -n "$(git -C "$target" diff --name-only --diff-filter=U 2>/dev/null)" ]]; then
      conflicts=1
    fi
    if [[ -n "$(find "$target" -name '*.rej' -print -quit 2>/dev/null)" ]]; then
      conflicts=1
    fi
    printf '%s %s\n' "$files" "$conflicts"
    return 0
  fi

  patch=$(mktemp "${TMPDIR:-/tmp}/agentstack-up-trim-patch.XXXXXX")
  git -C "$old" diff HEAD > "$patch"
  if [[ -s "$patch" ]]; then
    if git -C "$target" apply --3way "$patch" 2>/dev/null; then
      files=$(grep -c '^diff --git' "$patch" 2>/dev/null || echo 0)
    else
      git -C "$target" apply --reject "$patch" 2>/dev/null || true
      conflicts=1
    fi
  fi
  rm -f "$patch"

  while IFS= read -r relpath; do
    [[ -n "$relpath" ]] || continue
    mkdir -p "$(dirname "${target}/${relpath}")"
    if [[ -e "${target}/${relpath}" ]]; then
      conflicts=1
    else
      cp -n "$old/$relpath" "${target}/${relpath}" 2>/dev/null \
        || { cp "$old/$relpath" "${target}/${relpath}"; conflicts=1; }
      files=$((files + 1))
    fi
  done < <(git -C "$old" ls-files --others --exclude-standard 2>/dev/null)

  printf '%s %s\n' "$files" "$conflicts"
}

# Kept set = --keep-latest N clones by mtime, plus pwd session clone when invoked from one.
# Rollover target = newest-by-mtime clone in the kept set.
_agentstack_up_trim_build_kept_set() {
  local keep_latest="$1" invoked_from="$2"
  shift 2
  local -a all_clones_list=("$@")
  local -a kept=() sorted=()
  local clone mtime best_mtime=0 rollover_target="" t

  mapfile -t sorted < <(
    for clone in "${all_clones_list[@]}"; do
      printf '%s %s\n' "$(_agentstack_up_trim_clone_mtime "$clone")" "$clone"
    done | sort -rn -k1,1 | awk '{print $2}'
  )

  t=0
  for clone in "${sorted[@]}"; do
    [[ "$t" -ge "$keep_latest" ]] && break
    _agentstack_up_trim_kept_contains "$clone" "${kept[@]}" || kept+=("$clone")
    t=$((t + 1))
  done

  if [[ -n "$invoked_from" ]] \
     && ! _agentstack_up_trim_kept_contains "$invoked_from" "${kept[@]}"; then
    kept+=("$invoked_from")
  fi

  for clone in "${kept[@]}"; do
    mtime=$(_agentstack_up_trim_clone_mtime "$clone")
    if [[ "$mtime" -ge "$best_mtime" ]]; then
      best_mtime=$mtime
      rollover_target="$clone"
    fi
  done

  printf '%s\n' "$rollover_target"
  for clone in "${kept[@]}"; do
    printf '%s\n' "$clone"
  done
}

# Unregister and delete an archived session worktree, and its branch once landed.
_agentstack_remove_clone_worktree() {
  local worktree="$1" root branch
  root=$(_agent_session_repo_root "$worktree") || return 1
  branch=$(git -C "$worktree" branch --show-current)
  git -C "$root" worktree remove --force "$worktree" || return 1
  [[ -n "$branch" && "$branch" != main ]] || return 0
  git -C "$root" fetch -q local-sync main || true
  if ! _agentstack_branch_has_unlanded "$root" "$branch"; then
    git -C "$root" branch -q -D "$branch"
  else
    _agentstack_warn "agentstack: kept branch ${branch} in ${root} (not in canonical)"
  fi
}

_agentstack_up_trim_archive_clone() {
  local clone="$1" archive_dir="$2" dry_run="$3"
  local parent base harness shortsha datestamp dest tarball detail

  clone=$(readlink -f "$clone")
  parent=$(dirname "$clone")
  base=$(basename "$clone")
  [[ -d "${clone}/.git" ]] || _agent_session_is_clone_worktree "$clone" || {
    echo "agentstack up trim:   ERROR ${clone} is not a session clone or a worktree of one -- refusing" >&2
    return 1
  }

  if detail=$(_agentstack_clone_active_agent_session_detail "$clone"); then
    echo "agentstack up trim:   ERROR active agent session on ${clone}" >&2
    while IFS= read -r line; do
      [[ -n "$line" ]] && echo "agentstack up trim:     ${line}" >&2
    done <<<"$detail"
    return 1
  fi

  harness=$(_agentstack_up_trim_harness "$clone")
  shortsha=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo unknown)
  datestamp=$(date +%Y%m%d)
  dest="${archive_dir}/${harness}-${base}-${shortsha}-${datestamp}.tar.gz"

  if [[ "$dry_run" == 1 ]]; then
    echo "agentstack up trim:   [dry-run] prune ${clone} -> ${dest}"
    echo "agentstack up trim:   [dry-run] rm -rf ${clone}"
    return 0
  fi

  mkdir -p "$archive_dir"
  tarball="$dest"
  if ! tar czf "$tarball" -C "$parent" "$base"; then
    echo "agentstack up trim:   ERROR archiving ${clone}" >&2
    return 1
  fi
  if ! tar tzf "$tarball" >/dev/null 2>&1; then
    echo "agentstack up trim:   ERROR verifying ${tarball} -- source left in place" >&2
    rm -f "$tarball"
    return 1
  fi
  # HARD RULE (docs/workflow.md): session clones may only be removed after verified archive.
  [[ -f "$tarball" ]] || {
    echo "agentstack up trim:   ERROR missing archive ${tarball} -- refusing rm" >&2
    return 1
  }
  if _agent_session_is_clone_worktree "$clone"; then
    _agentstack_remove_clone_worktree "$clone" || return 1
  else
    rm -rf "$clone"
  fi
  echo "agentstack up trim:   pruned ${clone} -> ${tarball}"
  return 0
}

_agentstack_up_trim_resolve_invoked_from() {
  local canonical="$1" here in_clone=0 base
  here=$(git rev-parse --show-toplevel 2>/dev/null) || return 0
  here=$(readlink -f "$here")
  local IFS=:
  for base in ${AGENT_SESSION_CLONE_PARENT}; do
    [[ -n "$base" ]] || continue
    [[ "$here" == "$base"/* ]] && { in_clone=1; break; }
  done
  unset IFS
  [[ "$in_clone" == 1 ]] || return 0
  if [[ "$(_agentstack_sync_target_from_worktree "$here" 2>/dev/null || true)" == "$(readlink -f "$canonical")" ]]; then
    printf '%s\n' "$here"
  fi
}

_agentstack_up_trim_kept_contains() {
  local needle="$1" k
  shift
  for k in "$@"; do
    [[ "$k" == "$needle" ]] && return 0
  done
  return 1
}

_agentstack_up_trim_one() {
  local name="$1" dry_run="$2" yes="$3" no_rollover="$4" keep_latest="$5" archive_override="$6"
  local canonical archive_dir invoked_from rollover_target detail
  local -a all_clones_list=() kept=() to_archive=() kept_lines=()
  local clone mtime dirty unlanded archived=0 rolled=0 kept_unlanded=0 kept_dirty=0
  local kept_current=0 files conflicts subjects line reason pwd_here head markers
  local tarball_dest harness shortsha datestamp base

  canonical=$(_agentstack_sync_root "$name") || {
    echo "agentstack up trim: no canonical local repo for: ${name}" >&2
    return 1
  }
  canonical=$(readlink -f "$canonical")

  _agentstack_up_trim_guard "$canonical" "$name" || return $?

  archive_dir=$(_agentstack_up_trim_resolve_archive_dir "$canonical" "$archive_override")
  invoked_from=$(_agentstack_up_trim_resolve_invoked_from "$canonical" || true)

  while IFS= read -r clone; do
    [[ -n "$clone" ]] || continue
    _agent_session_is_shared_clone "$clone" && continue
    all_clones_list+=("$(readlink -f "$clone")")
  done < <(_agentstack_session_clones_for_consumer "$name")

  if [[ "${#all_clones_list[@]}" -eq 0 ]]; then
    echo "agentstack up trim: ${name} -- no session clones found"
    return 0
  fi

  mapfile -t kept_lines < <(_agentstack_up_trim_build_kept_set "$keep_latest" "$invoked_from" \
    "${all_clones_list[@]}")
  rollover_target="${kept_lines[0]:-}"
  kept=()
  if [[ ${#kept_lines[@]} -gt 1 ]]; then
    kept=("${kept_lines[@]:1}")
  fi

  to_archive=()
  for clone in "${all_clones_list[@]}"; do
    _agentstack_up_trim_kept_contains "$clone" "${kept[@]}" && continue
    to_archive+=("$clone")
  done
  mapfile -t to_archive < <(
    for clone in "${to_archive[@]}"; do
      printf '%s %s\n' "$(_agentstack_up_trim_clone_mtime "$clone")" "$clone"
    done | sort -n -k1,1 | awk '{print $2}'
  )

  git -C "$canonical" fetch -q origin 2>/dev/null || true

  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)
  echo "agentstack up trim: pwd: ${pwd_here}"
  echo "agentstack up trim: canonical (${name}): ${canonical}"
  if [[ "$pwd_here" == "$canonical" ]]; then
    echo "agentstack up trim: pwd is canonical (expected)"
  elif [[ -n "$invoked_from" ]]; then
    echo "agentstack up trim: pwd session clone: ${invoked_from}"
  fi
  echo "agentstack up trim: rollover target: newest mtime in kept set"
  echo "agentstack up trim: session clones (${#all_clones_list[@]}):"
  for clone in "${all_clones_list[@]}"; do
    head=$(git -C "$clone" log -1 --oneline 2>/dev/null || echo "(no commits)")
    markers=""
    _agentstack_up_trim_clone_dirty "$clone" && markers="${markers} dirty"
    _agentstack_up_trim_clone_unlanded "$clone" "$canonical" && markers="${markers} unlanded"
    printf 'agentstack up trim:   %s\n' "$clone"
    printf 'agentstack up trim:     HEAD %s  behind canonical: %s commit(s)%s\n' \
      "$head" "$(_agentstack_clone_behind_canonical "$clone" "$canonical")" "$markers"
  done
  echo "agentstack up trim: plan (keep-latest=${keep_latest}):"
  for clone in "${all_clones_list[@]}"; do
    if _agentstack_up_trim_clone_unlanded "$clone" "$canonical"; then
      printf 'agentstack up trim:   keep (unlanded): %s\n' "$clone"
      continue
    fi
    if _agentstack_up_trim_kept_contains "$clone" "${kept[@]}"; then
      reason="keep-latest (mtime)"
      [[ "$clone" == "$rollover_target" ]] && reason="rollover target (newest mtime)"
      [[ -n "$invoked_from" && "$clone" == "$invoked_from" ]] && reason="current (pwd)"
      printf 'agentstack up trim:   keep (%s): %s\n' "$reason" "$clone"
      continue
    fi
    if detail=$(_agentstack_clone_active_agent_session_detail "$clone"); then
      printf 'agentstack up trim:   keep (active agent session): %s\n' "$clone"
      while IFS= read -r line; do
        [[ -n "$line" ]] && printf 'agentstack up trim:     %s\n' "$line"
      done <<<"$detail"
      continue
    fi
    harness=$(_agentstack_up_trim_harness "$clone")
    shortsha=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo unknown)
    datestamp=$(date +%Y%m%d)
    base=$(basename "$clone")
    tarball_dest="${archive_dir}/${harness}-${base}-${shortsha}-${datestamp}.tar.gz"
    if [[ "$dry_run" == 1 ]]; then
      printf 'agentstack up trim:   prune (dry-run): %s -> %s\n' "$clone" "$tarball_dest"
    else
      printf 'agentstack up trim:   prune: %s -> %s\n' "$clone" "$tarball_dest"
    fi
  done
  printf 'agentstack up trim:   rollover target: %s\n' "$rollover_target"

  if [[ "$dry_run" == 1 ]]; then
    echo "agentstack up trim: dry-run -- not consolidated or pruned (re-run without --dry-run to confirm)"
  elif [[ "$yes" != 1 ]]; then
    read -r -p "agentstack up trim: consolidate and prune ${#to_archive[@]} session clone(s) for ${name}? [y/N] " line
    [[ "$line" == [yY] || "$line" == [yY][eE][sS] ]] || {
      echo "agentstack up trim: aborted (not consolidated or pruned)"
      return 1
    }
  fi

  for clone in "${to_archive[@]}"; do
    dirty=0
    unlanded=0
    _agentstack_up_trim_clone_dirty "$clone" && dirty=1
    _agentstack_up_trim_clone_unlanded "$clone" "$canonical" && unlanded=1

    if [[ "$unlanded" == 1 ]]; then
      subjects=$(git -C "$clone" log --oneline origin/main..HEAD 2>/dev/null | head -5)
      echo "agentstack up trim:   kept (unlanded): ${clone}"
      [[ -n "$subjects" ]] && echo "agentstack up trim:     ${subjects}"
      kept_unlanded=$((kept_unlanded + 1))
      continue
    fi

    if detail=$(_agentstack_clone_active_agent_session_detail "$clone"); then
      echo "agentstack up trim:   kept (active agent session): ${clone}"
      while IFS= read -r line; do
        [[ -n "$line" ]] && echo "agentstack up trim:     ${line}"
      done <<<"$detail"
      continue
    fi

    if [[ "$dirty" == 1 ]]; then
      if [[ "$no_rollover" == 1 ]]; then
        echo "agentstack up trim:   kept (dirty, --no-rollover): ${clone}"
        kept_dirty=$((kept_dirty + 1))
        continue
      fi
      if [[ "$dry_run" == 1 ]]; then
        echo "agentstack up trim:   [dry-run] would roll over dirty: ${clone} -> ${rollover_target}"
      else
        read -r files conflicts < <(_agentstack_up_trim_rollover "$clone" "$rollover_target")
        if [[ "$conflicts" == 1 ]]; then
          echo "agentstack up trim:   rolled over: ${clone} (${files} file(s); conflicts left for agent)"
        else
          echo "agentstack up trim:   rolled over: ${clone} (${files} file(s))"
        fi
        rolled=$((rolled + 1))
      fi
    fi

    if _agentstack_up_trim_archive_clone "$clone" "$archive_dir" "$dry_run"; then
      archived=$((archived + 1))
    else
      return 1
    fi
  done

  if [[ -n "$invoked_from" ]] && _agentstack_up_trim_kept_contains "$invoked_from" "${kept[@]}"; then
    kept_current=1
  fi

  if [[ "$dry_run" == 1 ]]; then
    echo "agentstack up trim: ${name} -- dry-run: ${archived} would archive, ${rolled} would roll over -> $(basename "${rollover_target:-none}"), ${kept_unlanded} kept (unlanded), ${kept_dirty} kept (dirty), ${kept_current} kept (current)"
  else
    echo "agentstack up trim: ${name} -- ${archived} archived, ${rolled} rolled over -> $(basename "${rollover_target:-none}"), ${kept_unlanded} kept (unlanded), ${kept_dirty} kept (dirty), ${kept_current} kept (current)"
    echo "agentstack up trim: done -- archives in ${archive_dir}"
  fi
  return 0
}

# True when pwd is a checkout of agentstack itself (canonical, session clone, or a
# consumer's .agentstack submodule) rather than a consumer repo.
_agentstack_pwd_is_template() {
  local here
  here=$(git rev-parse --show-toplevel 2>/dev/null) || return 1
  [[ -f "${here}/scripts/lib/agentstack-aliases.sh" ]]
}

agentstack_up_trim() {
  local repo="" all=0 dry_run=0 yes=0 no_rollover=0 keep_latest=1 archive_dir=""
  local name host failed=0 ok=0

  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_up_trim
    return 0
  fi

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --all) all=1 ;;
      --dry-run) dry_run=1 ;;
      --yes) yes=1 ;;
      --no-rollover) no_rollover=1 ;;
      --keep-latest)
        shift
        keep_latest="${1:-}"
        [[ "$keep_latest" =~ ^[0-9]+$ ]] || {
          echo "agentstack up trim: --keep-latest requires a number" >&2
          return 1
        }
        ;;
      --archive-dir)
        shift
        archive_dir="${1:-}"
        [[ -n "$archive_dir" ]] || {
          echo "agentstack up trim: --archive-dir requires a path" >&2
          return 1
        }
        ;;
      -*)
        echo "agentstack up trim: unknown option: $1 (try: agentstack up trim help)" >&2
        return 1
        ;;
      *)
        if [[ -n "$repo" ]]; then
          echo "agentstack up trim: unexpected argument: $1" >&2
          return 1
        fi
        repo="$1"
        ;;
    esac
    shift
  done

  # HARD RULE: agentstack itself never reads a consumer's .agentstack.env. Trim
  # needs it (guard, archive dir), so consumers are trimmed from their own repo.
  if _agentstack_pwd_is_template \
      && [[ "$all" == 1 || ( -n "$repo" && "$repo" != agentstack ) ]]; then
    _agentstack_err "agentstack up trim: refusing to trim consumers from the agentstack repo (would read their .agentstack.env)"
    _agentstack_err "agentstack up trim:   cd to the consumer repo and run: agentstack up trim"
    return 1
  fi

  if [[ "$all" == 1 ]]; then
    local rc skipped=0
    while IFS= read -r host; do
      [[ -n "$host" ]] || continue
      name=$(basename "$host")
      _agentstack_up_trim_one "$name" "$dry_run" "$yes" "$no_rollover" "$keep_latest" "$archive_dir"
      rc=$?
      if [[ "$rc" -eq 0 ]]; then
        ok=$((ok + 1))
      elif [[ "$rc" -eq 2 ]]; then
        skipped=$((skipped + 1))
      else
        failed=$((failed + 1))
      fi
    done < <(_agentstack_publish_consumer_roots | sort -u)
    echo "agentstack up trim: done -- ${ok} ok, ${skipped} skipped (active), ${failed} failed"
    [[ "$failed" -eq 0 ]]
    return $?
  fi

  if [[ -z "$repo" ]]; then
    repo=$(_agentstack_resolve_sync_target "" 2>/dev/null | xargs basename 2>/dev/null) || {
      echo "agentstack up trim: not in a git repo (try: agentstack up trim <name>)" >&2
      return 1
    }
  fi

  _agentstack_up_trim_one "$repo" "$dry_run" "$yes" "$no_rollover" "$keep_latest" "$archive_dir"
}

# Run only from agentstack canonical local repo; agentstack up template, refresh consumers.
# Must never read a consumer's .agentstack.env (so it does not trim consumer clones).
_agentstack_publish_assert_here() {
  local here sync_root

  _agentstack_guard_human_only "agentstack publish" || return 1

  here=$(git rev-parse --show-toplevel 2>/dev/null) || {
    echo "agentstack publish: not in a git repo" >&2
    return 1
  }
  here=$(readlink -f "$here")

  sync_root=$(_agentstack_sync_root agentstack) || {
    echo "agentstack publish: agentstack canonical local repo not found" >&2
    return 1
  }

  if [[ "$here" != "$sync_root" ]]; then
    echo "agentstack publish: run only from agentstack canonical local repo: ${sync_root}" >&2
    return 1
  fi
}

_agentstack_publish_consumer_roots() {
  local roots="${AGENTSTACK_PROJECT_ROOTS:-}"
  local search_root candidate gitmodules
  local IFS=:

  [[ -n "$roots" ]] || return 0
  for search_root in $roots; do
    [[ -n "$search_root" ]] || continue
    [[ -d "$search_root" ]] || continue
    for candidate in "$search_root"/*/; do
      candidate=$(readlink -f "${candidate%/}")
      [[ -d "${candidate}/.git" ]] || continue
      [[ "$(basename "$candidate")" == "agentstack" ]] && continue
      gitmodules="${candidate}/.gitmodules"
      [[ -f "$gitmodules" ]] || continue
      if grep -q 'farscapian/agentstack' "$gitmodules" 2>/dev/null; then
        printf '%s\n' "$candidate"
      fi
    done
  done
}

# Echo busy session clones for a consumer, one per line: "<clone><TAB><reason>".
# Busy = uncommitted changes, or commits ahead of local-sync/main (agent work in
# flight). agentstack_publish defers a consumer's auto-bump while any of its clones is
# busy, so committing + pushing the bump cannot diverge the clone (its next agentstack sync
# would otherwise be a non-fast-forward and clobber the agent mid-work).

# Echo in-flight session clones for a consumer, one per line: "<clone><TAB><reason>".
# In-flight = uncommitted changes, or commits ahead of local-sync/main. An
# in-flight clone would turn into a non-fast-forward on its next agentstack sync if canonical
# advanced, so agentstack_publish does not auto-commit a consumer's bump while any of its
# clones is in-flight -- it drops a watch file instead (see _agentstack_publish_flag_clone).
_agentstack_publish_busy_sessions() {
  local name="$1" clone status_out ahead reason

  while IFS= read -r clone; do
    [[ -n "$clone" ]] || continue

    status_out=$(git -C "$clone" status --porcelain 2>/dev/null)

    ahead=0
    if git -C "$clone" remote get-url local-sync >/dev/null 2>&1; then
      git -C "$clone" fetch -q local-sync main 2>/dev/null
      ahead=$(git -C "$clone" rev-list --count local-sync/main..HEAD 2>/dev/null || echo 0)
    fi

    reason=""
    [[ -n "$status_out" ]] && reason="uncommitted changes"
    if [[ "$ahead" -gt 0 ]]; then
      [[ -n "$reason" ]] && reason="${reason}, "
      reason="${reason}${ahead} commit(s) ahead of canonical"
    fi

    [[ -n "$reason" ]] && printf '%s\t%s\n' "$clone" "$reason"
  done < <(_agentstack_session_clones_for_consumer "$name")

  # This function communicates via stdout only; under `set -e`, a plain
  # `busy=$(_agentstack_publish_busy_sessions ...)` assignment (unlike `local x=$(...)`,
  # which bash masks) propagates a nonzero exit here straight into the caller
  # killing the whole agentstack.sh process. The last loop iteration's `[[ ... ]] &&`
  # exits 1 whenever that clone isn't busy, so make success explicit.
  return 0
}

# Drop a gitignored watch file in a session clone telling its agent to pull the
# pending .agentstack bump into the clone before its next commit. The file
# lives at the clone root and is excluded via .git/info/exclude, so it never
# shows in git status, is never committed, and survives reset --hard + clean -fd.
_agentstack_publish_flag_clone() {
  local clone="$1" sha="$2"
  local exclude flag="${clone}/.agentstack-bump"

  exclude=$(git -C "$clone" rev-parse --path-format=absolute --git-path info/exclude) || return 1
  mkdir -p "$(dirname "$exclude")"
  grep -qxF '/.agentstack-bump' "$exclude" 2>/dev/null \
    || printf '/.agentstack-bump\n' >> "$exclude"

  cat > "$flag" <<EOF
agentstack bump pending -> ${sha}

Do NOT just bump the pointer. Read the producer commits you are adopting and
reconcile this consumer's own copy (wrappers, hooks, docs, config) with them,
then commit and remove this file. Full procedure:
  docs/workflow.md -> "The .agentstack-bump watch file"

Quick start:
  git submodule update --init --recursive --remote .agentstack
  git add .agentstack && rm .agentstack-bump

Written by agentstack publish at $(date -Is).
EOF
}

agentstack_publish()
{
  if _agentstack_help_requested "${1:-}"; then
    agentstack_help_publish
    return 0
  fi

  if [[ -n "${1:-}" ]]; then
    _agentstack_err "agentstack publish takes no arguments (try: agentstack publish help)"
    return 1
  fi

  _agentstack_publish_assert_here || return 1

  # Adopt any agent-created worktrees for this repo first, so their work is
  # agentstack-aware and picked up by the agentstack up handoff below. Best-effort: a discovery
  # hiccup must not block publishing.
  _agentstack_info "publish: adopting any unadopted agent worktrees (agentstack discover --adopt)"
  agentstack_discover --adopt \
    || _agentstack_warn "publish: agentstack discover --adopt reported an error; continuing"

  agentstack_up --sync || return 1

  # Authoritative bump target = agentstack canonical HEAD (just pushed by
  # agentstack up). The in-flight branch must advertise this, not the consumer's stale
  # (and possibly dirty) submodule working-tree HEAD.
  local as_sha
  as_sha=$(git rev-parse --short HEAD) || return 1

  local host name busy iclone ireason sub_sha clone n_flag old_sha new_sha
  local bumped=0 flagged=0 current=0 failed=0 needs_agent=0
  while IFS= read -r host; do
    [[ -n "$host" ]] || continue
    name=$(basename "$host")
    _agentstack_info "${name}"

    busy=$(_agentstack_publish_busy_sessions "$name")
    if [[ -n "$busy" ]]; then
      sub_sha="$as_sha"
      n_flag=0
      while IFS= read -r clone; do
        [[ -n "$clone" ]] || continue
        # No agent works in the shared clone, so nobody would ever clear the flag.
        _agent_session_is_shared_clone "$clone" && continue
        _agentstack_publish_flag_clone "$clone" "$sub_sha"
        n_flag=$((n_flag + 1))
      done < <(_agentstack_session_clones_for_consumer "$name")
      _agentstack_info "  in-flight session(s); flagged ${n_flag} clone(s) for bump -> ${sub_sha}"
      _agentstack_info "  (rides along on the next agent commit/sync)"
      while IFS=$'\t' read -r iclone ireason; do
        [[ -n "$iclone" ]] && _agentstack_info "    in-flight: ${iclone} (${ireason})"
      done <<< "$busy"
      flagged=$((flagged + 1))
    else
      old_sha=$(git -C "${host}/.agentstack" rev-parse HEAD 2>/dev/null)
      _agentstack_info "  submodule update --remote .agentstack"
      if ! git -C "$host" submodule update --init --recursive --remote .agentstack; then
        _agentstack_err "  submodule update failed"
        failed=$((failed + 1))
      elif [[ -z "$(git -C "$host" status --porcelain -- .agentstack 2>/dev/null)" ]]; then
        _agentstack_ok "  already current"
        current=$((current + 1))
      else
        new_sha=$(git -C "${host}/.agentstack" rev-parse HEAD 2>/dev/null)

        # Action-aware (see workflow.md): a blind pointer bump must NOT skip the
        # CONSUMER-ACTION clauses in the delta. If any producer commit in old..new
        # carries one, do NOT auto-commit -- restore the submodule to its committed
        # SHA and defer to an agent session, which reads the delta and reconciles.
        # Only an action-free delta is safe to auto-commit here.
        if git -C "${host}/.agentstack" log --format='%B' "${old_sha}..${new_sha}" 2>/dev/null \
             | grep -q '^[[:space:]]*CONSUMER-ACTION:'; then
          git -C "$host" submodule update --init --recursive .agentstack >/dev/null 2>&1
          _agentstack_warn "  delta ${old_sha:0:7}..${new_sha:0:7} carries CONSUMER-ACTION(s); NOT auto-bumped"
          _agentstack_warn "  start an agent session so it reads the delta and reconciles"
          needs_agent=$((needs_agent + 1))
        else
          sub_sha=$(git -C "${host}/.agentstack" rev-parse --short HEAD 2>/dev/null)
          _agentstack_info "  committing bump to ${sub_sha} (action-free delta)"
          if ! git -C "$host" commit -m "Bump .agentstack to ${sub_sha}" -- .agentstack; then
            _agentstack_err "  commit of bump failed"
            failed=$((failed + 1))
          elif ! _agentstack_require_ssh_remote "$host"; then
            failed=$((failed + 1))
          elif ! git -C "$host" push origin main; then
            _agentstack_warn "  committed bump but origin push failed"
            failed=$((failed + 1))
          else
            _agentstack_ok "  bumped -> ${sub_sha} and pushed"
            bumped=$((bumped + 1))
          fi
        fi
      fi
    fi
  done < <(_agentstack_publish_consumer_roots | sort -u)

  local summary="done -- ${bumped} bumped, ${current} already current, ${flagged} flagged (in-flight), ${needs_agent} need agent (actions), ${failed} failed"
  if [[ "$failed" -eq 0 ]]; then
    _agentstack_ok "publish: ${summary}"
  else
    _agentstack_warn "publish: ${summary}"
  fi
  [[ "$failed" -eq 0 ]]
}
