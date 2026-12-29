#!/usr/bin/env bash
# ask-aliases.sh -- ask CLI implementation library (sourced by scripts/ask.sh).
#
# Command entry point: scripts/ask.sh. install-shell-aliases.sh installs a thin
# ask() wrapper only. docs/ask.md documents usage.
#
# shellcheck shell=bash

# Retired names -- clear if still loaded in this shell.
unset -f land s2s s2ps s2is push dropit assup assupyall assitup 2>/dev/null

#
# Single source of truth for the human-side git-handoff aliases. Installed into
# the human's shell by install-shell-aliases.sh (which both init_*_session.sh
# call); do not execute directly -- it is meant to be sourced. ask.md documents
# usage and points here; edit this file, then re-run install-shell-aliases.sh.
#
# shellcheck shell=bash

# Retired names -- clear if still loaded in this shell.
unset -f land s2s s2ps s2is push 2>/dev/null

# Shared CLI logging (docs/cli.md, conventions.md -- Script output).
_ASK_ALIASES_LIB_DIR=$(
  cd "$(dirname "${BASH_SOURCE[0]}")" && pwd
)
# shellcheck source=session-clones.sh
source "${_ASK_ALIASES_LIB_DIR}/session-clones.sh"
# AGENT_SESSION_CLONE_PARENT comes from session-clones.sh (agents' worktree roots).
# Override AGENT_SESSION_CLONE_PARENT before sourcing ask-aliases to customize discovery.
# shellcheck source=cli-log.sh
source "${_ASK_ALIASES_LIB_DIR}/cli-log.sh"
: "${AGENTSTACK_CLI_LOG_PREFIX:=ask}"
: "${AGENTSTACK_CLI_LOG_DIR:=${HOME}/.docs/logs}"

_ASK_REPO_ROOT="$(cd "${_ASK_ALIASES_LIB_DIR}/../.." && pwd)"
_ASK_HELP_DIR="${_ASK_REPO_ROOT}/docs/help"

# Print a help menu from docs/help/ (iotstack-style external .txt files).
_ask_cat_help() {
  local file="${_ASK_HELP_DIR}/$1"
  if [[ ! -f "$file" ]]; then
    _ask_err "ask: help file missing: ${file}"
    return 1
  fi
  cat "$file"
  # Ensure help menus end with a newline (prompt-friendly in the terminal).
  if [[ -s "$file" ]] && [[ -n $(tail -c 1 "$file" | tr -d '\n') ]]; then
    printf '\n'
  fi
}

_ask_help_requested() {
  case "${1:-}" in
    help|-h|--help) return 0 ;;
    *) return 1 ;;
  esac
}

_ask_main_usage() { _ask_cat_help ask.txt; }
ask_help_sync() { _ask_cat_help ask-sync.txt; }
ask_help_sync_all() { _ask_cat_help ask-sync-all.txt; }
ask_help_adopt() { _ask_cat_help ask-adopt.txt; }
ask_help_discover() { _ask_cat_help ask-discover.txt; }
ask_help_list() { _ask_cat_help ask-list.txt; }
ask_help_status() { _ask_cat_help ask-status.txt; }
ask_help_info() { _ask_cat_help ask-info.txt; }
ask_help_drop() { _ask_cat_help ask-drop.txt; }
ask_help_up() { _ask_cat_help ask-up.txt; }
ask_help_up_trim() { _ask_cat_help ask-up-trim.txt; }
ask_help_publish() { _ask_cat_help ask-publish.txt; }

# ask help <topic> and ask help <parent> <nested> (ask.sh entry).
ask_help_topic() {
  local topic="${1:-}" nested="${2:-}"
  case "$topic" in
    ""|ask|handoff) _ask_main_usage ;;
    sync)
      if [[ "$nested" == all ]]; then
        ask_help_sync_all
      else
        ask_help_sync
      fi
      ;;
    up)
      case "$nested" in
        trim) ask_help_up_trim ;;
        *) ask_help_up ;;
      esac
      ;;
    publish) ask_help_publish ;;
    adopt) ask_help_adopt ;;
    discover) ask_help_discover ;;
    list) ask_help_list ;;
    status) ask_help_status ;;
    info) ask_help_info ;;
    drop) ask_help_drop ;;
    trim) ask_help_up_trim ;;
    *)
      _ask_err "ask: unknown help topic: ${topic}"
      return 1
      ;;
  esac
}

_ask_info()   { _as_cli_info "$@"; }
_ask_ok()     { _as_cli_ok "$@"; }
_ask_warn()   { _as_cli_warn "$@"; }
_ask_err()    { _as_cli_err "$@"; }
_ask_debug()  { _as_cli_debug "$@"; }
_ask_infof()  { _as_cli_infof "$@"; }
_ask_okf()    { _as_cli_okf "$@"; }
_ask_warnf()  { _as_cli_warnf "$@"; }
_ask_errf()   { _as_cli_errf "$@"; }
_ask_debugf() { _as_cli_debugf "$@"; }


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

# Refuse when pwd is inside an agent session clone. ask sync / ask up /
# ask publish / ask adopt land or push work and are human-only, run from the
# canonical local repo (docs/ask.md, docs/workflow.md HARD RULES) -- agents
# must never run them, even by accident from their own worktree.
_ask_guard_human_only() {
  local label="$1" here
  here=$(git rev-parse --show-toplevel 2>/dev/null) || return 0
  here=$(readlink -f "$here")
  _agentstack_under_session_clone_parent "$here" || return 0
  _ask_err "${label}: refuses to run from an agent session clone"
  _ask_err "${label}:   pwd: ${here}"
  _ask_err "${label}:   this is a human-only command -- run it from the canonical local repo"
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
  printf 'ask: AGENTSTACK_PROJECT_ROOTS must not point under AGENT_SESSION_CLONE_PARENT (%s)\n' \
    "$roots" >&2
  printf 'ask:   export AGENTSTACK_PROJECT_ROOTS to the dir holding canonical checkouts (e.g. ~/Sync/mini_projects)\n' >&2
  printf 'ask:   then re-run scripts/install-shell-aliases.sh and source ~/.bashrc\n' >&2
  return 1
}

_agentstack_guard_project_roots || true

# ask -- local-sync handoff between agent session worktrees and the canonical repo.
#
# Usage:
#   ask sync         # local-sync a session worktree's commits into canonical
#   ask sync -f      # handoff only from a session worktree initialized after last ask
#   ask sync all     # align every session worktree behind canonical
#   ask_publish      # publish agentstack, then refresh consumer submodules
#
# Timestamp markers (machine-local, under .git/):
#   canonical:  .git/agentstack-ask-last      (unix time; set after each handoff)
#   session:    .git/agentstack-session-init  (unix time; set by init_*_session.sh)

# Locate a canonical repo named "$1" under any of AGENTSTACK_PROJECT_ROOTS
# (colon-separated dirs that hold repo checkouts as <root>/<name>). No location
# is assumed -- if the var is empty, name-based lookup fails (pwd-based ask still
# works). install-shell-aliases.sh seeds a default from the install location.
_ask_sync_root() {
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
_ask_session_clones_for_consumer() {
  local name="$1" canonical origin
  canonical=$(_ask_sync_root "$name") || return 0
  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || return 0
  agent_session_clones_list "$origin"
}

# Resolve canonical local repo from a session clone path.
_ask_sync_target_from_worktree() {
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
_ask_guard_active_sessions() {
  local sync_target="$1"

  # Match on the repo directory name (basename of the resolved canonical path),
  # so the guard is independent of where the human keeps their checkouts.
  case "${sync_target##*/}" in
    iotstack)
      if pgrep -af '(/iotstack\.sh|/iotstack) ' >/dev/null 2>&1; then
        echo "ask: iotstack is running -- wait for it to finish" >&2
        return 1
      fi
      ;;
    printstack)
      if pgrep -af '(printstack\.sh|/printstack) ' >/dev/null 2>&1; then
        echo "ask: printstack is running -- wait for it to finish" >&2
        return 1
      fi
      ;;
    wrtstack)
      if pgrep -af 'wrtstack (build|flash)' >/dev/null 2>&1; then
        echo "ask: wrtstack is running -- wait for it to finish" >&2
        return 1
      fi
      ;;
  esac

  return 0
}

# Percent-encode a path for Grok session dirs (~/.grok/sessions/<encoded>/).
_ask_path_urlencode() {
  python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1" 2>/dev/null
}

# Running Grok session UUIDs bound to this clone (one per line).
_ask_grok_running_session_ids_for_clone() {
  local clone="$1" encoded base entry sid
  clone=$(readlink -f "$clone")
  encoded=$(_ask_path_urlencode "$clone") || return 1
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
_ask_claude_running_on_clone() {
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
_ask_clone_active_agent_session_detail() {
  local clone="$1" kind sid
  local -a sids=()
  clone=$(readlink -f "$clone")
  kind=$(_ask_session_agent_kind "$clone")

  if [[ "$kind" == grok || "$kind" == "?" ]]; then
    mapfile -t sids < <(_ask_grok_running_session_ids_for_clone "$clone")
    if [[ ${#sids[@]} -gt 0 ]]; then
      sid="${sids[0]}"
      printf 'grok session %s is still open -- quit or close that session first\n' "$sid"
      return 0
    fi
  fi

  if [[ "$kind" == claude || "$kind" == "?" ]]; then
    if _ask_claude_running_on_clone "$clone"; then
      printf 'claude session is still open on this clone -- quit or close that session first\n'
      return 0
    fi
  fi

  return 1
}

# Unix time when init_*_session.sh last aligned this clone (or git-dir mtime fallback).
_ask_session_init_time() {
  local clone="$1" gitdir marker
  gitdir=$(_agent_session_gitdir "$clone")
  marker="${gitdir}/agentstack-session-init"

  if [[ -f "$marker" ]]; then
    tr -d '[:space:]' < "$marker"
    return 0
  fi

  stat -c %Y "$gitdir" 2>/dev/null || echo 0
}

# Parse ask / ask up args: optional -f/--force, --stashes, --from-session-clone=<n>,
# --sync, -h/--help. Pwd-oriented (no repo name).
# Sets _ASK_PARSE_FORCE (0|1), _ASK_PARSE_STASHES (0|1), _ASK_PARSE_SYNC (0|1),
# _ASK_PARSE_FROM_CLONE (ask list index, or empty).
_ask_parse_args() {
  _ASK_PARSE_FORCE=0
  _ASK_PARSE_STASHES=0
  _ASK_PARSE_SYNC=0
  _ASK_PARSE_FROM_CLONE=""
  _ASK_PARSE_HELP=0

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -f|--force)
        _ASK_PARSE_FORCE=1
        ;;
      --stashes)
        _ASK_PARSE_STASHES=1
        ;;
      --from-session-clone=*)
        _ASK_PARSE_FROM_CLONE="${1#*=}"
        if [[ ! "$_ASK_PARSE_FROM_CLONE" =~ ^[1-9][0-9]*$ ]]; then
          _ask_err "ask sync: --from-session-clone needs a session number from 'ask list' (e.g. --from-session-clone=1)"
          return 1
        fi
        ;;
      --from-session-clone)
        _ask_err "ask sync: --from-session-clone needs a session number from 'ask list' (e.g. --from-session-clone=1)"
        return 1
        ;;
      --sync)
        _ASK_PARSE_SYNC=1
        ;;
      -h|--help|help)
        _ASK_PARSE_HELP=1
        return 0
        ;;
      -*)
        echo "ask sync: unknown option: $1 (try: ask sync help)" >&2
        return 1
        ;;
      *)
        _ask_err "ask sync: unexpected argument: $1 (pwd-oriented -- cd to the repo first)"
        return 1
        ;;
    esac
    shift
  done

  if [[ -n "$_ASK_PARSE_FROM_CLONE" ]] \
      && [[ "$_ASK_PARSE_FORCE" == 1 || "$_ASK_PARSE_STASHES" == 1 ]]; then
    _ask_err "ask sync: --from-session-clone cannot be combined with -f/--force or --stashes"
    return 1
  fi

  return 0
}

# Echo "ahead behind" for clone HEAD vs canonical main (after local-sync fetch).
_ask_clone_canonical_ahead_behind() {
  local clone="$1" canonical="$2" behind ahead clone_head can_head

  _ask_ensure_local_sync_remote "$clone" "$canonical"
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
_ask_clone_behind_canonical() {
  local clone="$1" canonical="$2" _ahead behind
  read -r _ahead behind < <(_ask_clone_canonical_ahead_behind "$clone" "$canonical")
  printf '%s\n' "$behind"
}

# Echo "ahead behind" commit counts for $1's HEAD vs origin/main (after fetch).
_ask_origin_ahead_behind() {
  local repo="$1" behind ahead

  git -C "$repo" fetch -q origin main 2>/dev/null || true
  if read behind ahead _ < <(git -C "$repo" rev-list --left-right --count origin/main...HEAD 2>/dev/null); then
    printf '%s %s\n' "$ahead" "$behind"
    return 0
  fi
  printf '? ?\n'
}

_ask_status_notes() {
  local path="$1" pwd_here="$2"
  local -a notes=()

  [[ "$(readlink -f "$path")" == "$pwd_here" ]] && notes+=("pwd")
  read -r _st_ahead _st_behind < <(_ask_origin_ahead_behind "$path") || true
  [[ "${_st_ahead:-0}" -gt 0 && "${_st_behind:-0}" -gt 0 ]] && notes+=("diverged")
  (IFS=', '; echo "${notes[*]}")
}

# Uncommitted work in the clone not yet in canonical (- or dirty).
_ask_status_wip_column() {
  local clone="$1"
  if _ask_clone_has_dirty_worktree "$clone"; then
    printf 'dirty'
  else
    printf '-'
  fi
}

# Column layout: # agent wip [-->] | canonical ahead/behind | origin ahead/behind | path
# --> (after wip): session #1 local-syncs to canonical (data only on row 1).
# Group title row shows canonical (SHA) --> origin/main (SHA); ahead columns align
# under those words (gap computed from label widths).
_ASK_STATUS_PREFIX_W=27
_ASK_STATUS_CAN_AHEAD_W=6
_ASK_STATUS_CAN_BEHIND_W=6
_ASK_STATUS_ORIG_AHEAD_W=6
_ASK_STATUS_ORIG_BEHIND_W=6
_ASK_STATUS_COUNT_SEP='------'
_ASK_STATUS_ARROW_SEP='   -->   '
_ASK_STATUS_CAN_LABEL=''
_ASK_STATUS_ORIG_LABEL=''
_ASK_STATUS_ORIG_GAP=4
_ASK_STATUS_PATH_GAP=2
_ASK_STATUS_PATH_MARGIN=2

_ask_status_table_layout() {
  local can_head="$1" origin_head="$2"
  local can_len arrow_len orig_len count_block_end path_start
  _ASK_STATUS_CAN_LABEL="canonical (${can_head})"
  _ASK_STATUS_ORIG_LABEL="origin/main (${origin_head})"
  can_len=${#_ASK_STATUS_CAN_LABEL}
  arrow_len=${#_ASK_STATUS_ARROW_SEP}
  orig_len=${#_ASK_STATUS_ORIG_LABEL}
  _ASK_STATUS_ORIG_GAP=$((can_len + arrow_len - _ASK_STATUS_CAN_AHEAD_W - 1 - _ASK_STATUS_CAN_BEHIND_W))
  if [[ "$_ASK_STATUS_ORIG_GAP" -lt 1 ]]; then
    _ASK_STATUS_ORIG_GAP=1
  fi
  count_block_end=$((_ASK_STATUS_PREFIX_W
    + _ASK_STATUS_CAN_AHEAD_W + 1 + _ASK_STATUS_CAN_BEHIND_W
    + _ASK_STATUS_ORIG_GAP
    + _ASK_STATUS_ORIG_AHEAD_W + 1 + _ASK_STATUS_ORIG_BEHIND_W))
  path_start=$((_ASK_STATUS_PREFIX_W + can_len + arrow_len + orig_len + _ASK_STATUS_PATH_MARGIN))
  _ASK_STATUS_PATH_GAP=$((path_start - count_block_end))
  if [[ "$_ASK_STATUS_PATH_GAP" -lt 2 ]]; then
    _ASK_STATUS_PATH_GAP=2
  fi
}

# Left cols (# agent wip sync) then pad to PREFIX_W before count columns.
_ask_status_format_left_cols() {
  printf '%-3s %-7s %-7s %-5s' "$1" "$2" "$3" "$4"
  printf '%*s' $((_ASK_STATUS_PREFIX_W - 25)) ''
}

_ask_status_format_group_title_row() {
  printf '%*s%s%s%s\n' \
    "$_ASK_STATUS_PREFIX_W" "" \
    "$_ASK_STATUS_CAN_LABEL" "$_ASK_STATUS_ARROW_SEP" "$_ASK_STATUS_ORIG_LABEL"
}

_ask_status_format_count_header() {
  printf '%-*s' "$_ASK_STATUS_CAN_AHEAD_W" "$1"
  printf ' '
  printf '%-*s' "$_ASK_STATUS_CAN_BEHIND_W" "$2"
  printf '%*s' "$_ASK_STATUS_ORIG_GAP" ''
  printf '%-*s' "$_ASK_STATUS_ORIG_AHEAD_W" "$3"
  printf ' '
  printf '%-*s' "$_ASK_STATUS_ORIG_BEHIND_W" "$4"
}

_ask_status_format_count_row() {
  printf '%*s' "$_ASK_STATUS_CAN_AHEAD_W" "$1"
  printf ' '
  printf '%*s' "$_ASK_STATUS_CAN_BEHIND_W" "$2"
  printf '%*s' "$_ASK_STATUS_ORIG_GAP" ''
  printf '%*s' "$_ASK_STATUS_ORIG_AHEAD_W" "$3"
  printf ' '
  printf '%*s' "$_ASK_STATUS_ORIG_BEHIND_W" "$4"
}

_ask_status_format_header_row() {
  _ask_status_format_left_cols "$1" "$2" "$3" "$4"
  _ask_status_format_count_header "$5" "$6" "$7" "$8"
  printf '%*s%s\n' "$_ASK_STATUS_PATH_GAP" '' "$9"
}

_ask_status_format_row() {
  _ask_status_format_left_cols "$1" "$2" "$3" "$4"
  _ask_status_format_count_row "$5" "$6" "$7" "$8"
  printf '%*s%s' "$_ASK_STATUS_PATH_GAP" '' "$9"
}

_ask_status_format_separator_row() {
  _ask_status_format_header_row \
    "---" "-------" "-------" "-----" \
    "$_ASK_STATUS_COUNT_SEP" "$_ASK_STATUS_COUNT_SEP" \
    "$_ASK_STATUS_COUNT_SEP" "$_ASK_STATUS_COUNT_SEP" "----"
}

# Tilde-shorten clone paths under $HOME for the status table.
_ask_status_display_path() {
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
_ask_claude_session_title() {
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
_ask_grok_session_title() {
  local clone="$1" encoded base newest entry
  clone=$(readlink -f "$clone")
  encoded=$(_ask_path_urlencode "$clone") || return 1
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
# _ask_claude_session_title, but folds over every matching transcript instead
# of only the newest.
_ask_claude_session_title_history() {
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
# this clone. Same layout/dedup rule as _ask_claude_session_title_history.
_ask_grok_session_title_history() {
  local clone="$1" encoded base entry prev=""
  clone=$(readlink -f "$clone")
  encoded=$(_ask_path_urlencode "$clone") || return 1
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
# override (ASK_SESSION_TITLE) -- that only pins the single displayed title,
# the history always reflects what the agents actually titled their sessions.
_ask_session_title_history() {
  local clone="$1" agent="$2"
  case "$agent" in
    grok)   _ask_grok_session_title_history "$clone" ;;
    claude) _ask_claude_session_title_history "$clone" ;;
    *) return 1 ;;
  esac
}

# Agent session title for a clone (grok/claude). Echoes empty when unknown.
# A human-set title (ask adopt --title, stored as ASK_SESSION_TITLE in the clone
# env) wins over the agent-derived title.
_ask_session_title() {
  local clone="$1" agent="$2" override
  local env_file="${clone}/.agentstack.env"
  if [[ -f "$env_file" ]]; then
    override=$(sed -n 's/^ASK_SESSION_TITLE=//p' "$env_file" 2>/dev/null | tail -1)
    if [[ -n "$override" ]]; then
      printf '%s\n' "$override"
      return 0
    fi
  fi
  case "$agent" in
    grok)   _ask_grok_session_title "$clone" ;;
    claude) _ask_claude_session_title "$clone" ;;
    *) return 1 ;;
  esac
}

# ask status # column: 1* = primary (newest) clone, the rollover target;
# ^ = rolls into #1 on trim/drop.
_ask_status_index_display() {
  local i="$1"
  if [[ "$i" -eq 1 ]]; then
    printf '1*'
  else
    printf '^'
  fi
}

_ask_status_print_row() {
  local path="$1" pwd_here="$2" canonical="$3" agent="${4:--}" idx="${5:--}"
  local unsynced_ref="${6:-}"
  local ahead behind can_ahead can_behind wip sync_col notes disp_path

  read -r ahead behind < <(_ask_origin_ahead_behind "$path")
  read -r can_ahead can_behind < <(_ask_clone_canonical_ahead_behind "$path" "$canonical")
  wip=$(_ask_status_wip_column "$path")
  sync_col=""
  # idx is the display string from _ask_status_index_display: "1*" = primary (#1).
  [[ "$idx" == "1*" ]] && sync_col="-->"
  notes=$(_ask_status_notes "$path" "$pwd_here")
  disp_path=$(_ask_status_display_path "$path")

  _ask_status_format_row "$idx" "$agent" "$wip" "$sync_col" "$can_ahead" "$can_behind" \
    "$ahead" "$behind" "$disp_path"
  [[ -n "$notes" ]] && printf '  (%s)' "$notes"
  printf '\n'

  # Record clones with work not yet in canonical (committed ahead of canonical, or
  # dirty) so the caller can warn -- ask status never local-syncs on its own.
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

# ask status -- agent session clones vs origin/main and canonical/main.
ask_status() {
  local -a _ask_argv clones=() unsynced=()
  local sync_target canonical origin repo_name pwd_here origin_head can_head
  local clone i

  if _ask_help_requested "${1:-}"; then
    ask_help_status
    return 0
  fi

  # ask status is read-only -- it never local-syncs. Run 'ask sync' yourself when
  # you want to land agent work to canonical.
  _as_cli_parse_global_flags _ask_argv "$@" || return 1
  if [[ ${#_ask_argv[@]} -gt 0 ]]; then
    _ask_err "ask status: unexpected argument: ${_ask_argv[0]} (pwd-oriented -- cd to the repo first)"
    return 1
  fi

  sync_target=$(_ask_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$sync_target")
  repo_name=$(basename "$canonical")
  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _ask_err "ask status: canonical has no origin remote"
    return 1
  }
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  git -C "$canonical" fetch -q origin main 2>/dev/null || true
  origin_head=$(git -C "$canonical" rev-parse --short origin/main 2>/dev/null || echo '?')
  can_head=$(git -C "$canonical" rev-parse --short main 2>/dev/null || echo '?')

  _ask_info "ask status: ${repo_name} (agent session clones)"
  _ask_info "pwd: ${pwd_here}"
  echo ""
  _ask_status_table_layout "$can_head" "$origin_head"
  _ask_status_format_group_title_row
  _ask_status_format_header_row "#" "agent" "wip" "" "ahead" "behind" "ahead" "behind" "path"
  _ask_status_format_separator_row

  mapfile -t clones < <(agent_session_clones_list "$origin")

  if [[ ${#clones[@]} -eq 0 ]]; then
    echo "agent session clones: (none)"
  else
    i=1
    for clone in "${clones[@]}"; do
      _ask_status_print_row "$clone" "$pwd_here" "$canonical" \
        "$(_ask_session_agent_kind "$clone")" "$(_ask_status_index_display "$i")" unsynced
      i=$((i + 1))
    done
  fi

  echo ""
  _ask_info "1* = primary (newest) agent clone -- #1, the rollover target"
  _ask_info "^ = rolls into #1 on trim/drop (ask list shows numeric index for ask drop)"
  _ask_info "wip = uncommitted work in clone not yet in canonical (dirty or -)"
  _ask_info "--> (after wip) = session #1 local-syncs to canonical (ask sync handoff)"
  _ask_info "1st ahead/behind pair: vs canonical/main @ ${can_head}"
  _ask_info "2nd ahead/behind pair: vs origin/main @ ${origin_head}"

  # ask status is read-only. Warn (do not act) when clones hold work not yet in
  # canonical -- the canonical 'ahead' column above is the per-clone commit count.
  if [[ ${#unsynced[@]} -gt 0 ]]; then
    echo ""
    _ask_warn "ask status: ${#unsynced[@]} agent session clone(s) have work not synced to canonical:"
    for clone in "${unsynced[@]}"; do
      _ask_warn "ask status:   ${clone}"
    done
    _ask_warn "ask status: run 'ask sync' from a clone to land its work to canonical"
  fi
  return 0
}

# Human-readable ahead/behind phrase for ask info summaries.
_ask_info_sync_phrase() {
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
_ask_info_committed_work_paragraph() {
  local clone="$1" canonical="$2" ahead="$3"
  local -a subjects=()
  local subject_list n

  [[ "$ahead" =~ ^[0-9]+$ && "$ahead" -gt 0 ]] || return 0

  _ask_ensure_local_sync_remote "$clone" "$canonical"
  git -C "$clone" fetch -q local-sync main 2>/dev/null || true
  mapfile -t subjects < <(git -C "$clone" log local-sync/main..HEAD --format='%s' 2>/dev/null | head -8)

  if [[ ${#subjects[@]} -eq 0 ]]; then
    printf 'Committed work not yet in canonical: %s commit(s) on main (details unavailable).' "$ahead"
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
_ask_info_dirty_work_paragraph() {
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

  if _ask_clone_active_agent_session_detail "$clone" >/dev/null 2>&1; then
    active=1
  fi
  if [[ "$active" -eq 1 ]]; then
    printf ' An agent process appears to be active on this clone.'
  fi
}

# ask info -- plain-language summary for one session clone (# from ask status).
ask_info() {
  local -a _ask_argv clones=()
  local index canonical origin repo_name clone agent pwd_here
  local can_ahead can_behind orig_ahead orig_behind head subject head_when
  local init_ts init_when dirty=0 can_phrase orig_phrase p1 p2 work_p2
  local titles title_when title_text title_override

  if _ask_help_requested "${1:-}"; then
    ask_help_info
    return 0
  fi

  _as_cli_parse_global_flags _ask_argv "$@" || return 1
  if [[ ${#_ask_argv[@]} -ne 1 ]] || ! [[ "${_ask_argv[0]}" =~ ^[0-9]+$ ]]; then
    _ask_err "ask info: usage: ask info <n>  (n from ask status)"
    return 1
  fi
  index="${_ask_argv[0]}"

  canonical=$(_ask_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _ask_err "ask info: canonical has no origin remote"
    return 1
  }
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  clone=$(_ask_session_clone_at_index "$origin" "$index") || {
    mapfile -t clones < <(agent_session_clones_list "$origin")
    _ask_err "ask info: invalid index: ${index} (${#clones[@]} session clone(s); see: ask status)"
    return 1
  }
  clone=$(readlink -f "$clone")
  agent=$(_ask_session_agent_kind "$clone")

  git -C "$canonical" fetch -q origin main 2>/dev/null || true
  read -r can_ahead can_behind < <(_ask_clone_canonical_ahead_behind "$clone" "$canonical")
  read -r orig_ahead orig_behind < <(_ask_origin_ahead_behind "$clone")
  head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')
  subject=$(git -C "$clone" log -1 --format='%s' HEAD 2>/dev/null || echo 'unknown')
  head_when=$(git -C "$clone" log -1 --format='%ar' HEAD 2>/dev/null || echo 'unknown')
  _ask_clone_has_dirty_worktree "$clone" && dirty=1

  init_ts=$(_ask_session_init_time "$clone")
  if [[ "$init_ts" =~ ^[0-9]+$ && "$init_ts" -gt 0 ]]; then
    init_when=$(date -d "@${init_ts}" '+%Y-%m-%d %H:%M' 2>/dev/null || echo "epoch ${init_ts}")
  else
    init_when="unknown time"
  fi

  can_phrase=$(_ask_info_sync_phrase "$can_ahead" "$can_behind" "canonical/main")
  orig_phrase=$(_ask_info_sync_phrase "$orig_ahead" "$orig_behind" "origin/main")

  p1="Session #${index} for ${repo_name} is a ${agent} agent clone (initialized ${init_when}). "
  p1+="HEAD ${head} (${subject}, ${head_when}). "
  if [[ "$(readlink -f "$clone")" == "$pwd_here" ]]; then
    p1+="This is your current pwd. "
  fi
  p1+="Sync: ${can_phrase}; ${orig_phrase}."
  if [[ "$dirty" -eq 1 ]]; then
    p1+=" The worktree has uncommitted changes."
  elif [[ "$can_ahead" =~ ^[0-9]+$ && "$can_ahead" -gt 0 ]]; then
    p1+=" The worktree is clean; handoff-ready commits are on main."
  else
    p1+=" The worktree is clean."
  fi

  work_p2=$(_ask_info_committed_work_paragraph "$clone" "$canonical" "$can_ahead")
  if [[ "$dirty" -eq 1 ]]; then
    if [[ -n "$work_p2" ]]; then
      work_p2+=$'\n'
    fi
    work_p2+=$(_ask_info_dirty_work_paragraph "$clone")
  fi

  printf '%s\n' "$p1"
  if [[ -n "$work_p2" ]]; then
    printf '\n%s\n' "$work_p2"
  fi

  titles=$(_ask_session_title_history "$clone" "$agent" 2>/dev/null || true)
  if [[ -n "$titles" ]]; then
    printf '\nSession titles (oldest first):\n'
    while IFS=$'\t' read -r title_when title_text; do
      [[ -n "$title_text" ]] || continue
      printf '  %s  %s\n' "$title_when" "$title_text"
    done <<< "$titles"
  fi
  title_override=$(sed -n 's/^ASK_SESSION_TITLE=//p' "${clone}/.agentstack.env" 2>/dev/null | tail -1)
  if [[ -n "$title_override" ]]; then
    printf '  (ask list shows a pinned title instead: "%s")\n' "$title_override"
  fi
  return 0
}

# grok / claude / ? -- marker file, then clone dir name, then worktree parent.
_ask_session_agent_kind() {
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
  kind=$(_ask_up_trim_harness "$clone")
  [[ "$kind" == grok || "$kind" == claude ]] && { printf '%s\n' "$kind"; return 0; }
  printf '?'
}

# 1-based index into agent_session_clones_list (ask list/status numbering).
_ask_session_clone_at_index() {
  local origin="$1" index="$2"
  local -a clones=()

  [[ "$index" =~ ^[0-9]+$ && "$index" -ge 1 ]] || return 1
  mapfile -t clones < <(agent_session_clones_list "$origin")
  [[ "$index" -le "${#clones[@]}" ]] || return 1
  printf '%s\n' "${clones[index - 1]}"
}

# Newest session clone other than $1 (for dirty-work rollover before drop).
_ask_drop_rollover_survivor() {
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

# ask list -- session clones for the canonical repo at pwd.
ask_list() {
  local -a _ask_argv clones=() tlines=()
  local canonical origin repo_name pwd_here clone
  local i agent head behind notes disp_path idx_disp title k
  local TITLE_W=40

  if _ask_help_requested "${1:-}"; then
    ask_help_list
    return 0
  fi

  _as_cli_parse_global_flags _ask_argv "$@" || return 1
  if [[ ${#_ask_argv[@]} -gt 0 ]]; then
    _ask_err "ask list: unexpected argument: ${_ask_argv[0]} (run from canonical pwd)"
    return 1
  fi

  canonical=$(_ask_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  if [[ "$pwd_here" != "$canonical" ]]; then
    _ask_warn "ask list: pwd is not canonical -- listing clones for ${repo_name} anyway"
    _ask_warn "ask list:   canonical: ${canonical}"
    _ask_warn "ask list:   pwd:       ${pwd_here}"
  fi

  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _ask_err "ask list: canonical has no origin remote"
    return 1
  }

  _ask_info "ask list: ${repo_name}"
  _ask_info "canonical: ${canonical}"

  mapfile -t clones < <(agent_session_clones_list "$origin")

  if [[ ${#clones[@]} -eq 0 ]]; then
    echo "session clones: (none)"
    _ask_info "parent dirs: ${AGENT_SESSION_CLONE_PARENT}"
    return 0
  fi

  echo ""
  printf "%-3s %-7s %-${TITLE_W}s %-9s %6s  %s\n" "#" "agent" "title" "HEAD" "behind" "path"
  printf "%-3s %-7s %-${TITLE_W}s %-9s %6s  %s\n" "---" "-------" "-----" "---------" "------" "----"

  i=1
  for clone in "${clones[@]}"; do
    agent=$(_ask_session_agent_kind "$clone")
    head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')
    behind=$(_ask_clone_behind_canonical "$clone" "$canonical")
    notes=""
    if _ask_clone_has_dirty_worktree "$clone"; then notes=" dirty"; fi
    if [[ "$clone" == "$pwd_here" ]]; then notes="${notes} pwd"; fi
    disp_path=$(_ask_status_display_path "$clone")
    # Numeric index for ask drop / ask info; mark the primary (newest) clone 1*.
    idx_disp="$i"
    [[ "$i" -eq 1 ]] && idx_disp="1*"

    # Full title word-wrapped to the title column: first segment on the row, the
    # rest on continuation lines indented under the title column (3+1+7+1 = 12).
    title=$(_ask_session_title "$clone" "$agent" || true)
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
  _ask_info "1* = primary (newest) clone; index (1,2,3,...) is the ask drop / ask info arg"
  _ask_info "title = latest agent session title (grok summary / claude ai-title); full history: ask info <n>"
  _ask_info "behind = commits on canonical main not in this clone"
  _ask_info "see also: ask status (vs origin/main)"
  return 0
}

# ask sync all -- align every session clone that is behind canonical.
ask_sync_all() {
  local -a _ask_argv clones=()
  local canonical origin repo_name pwd_here clone script_dir
  local behind ahead synced=0 skipped=0 failed=0 would_sync=0 dry_run=0
  local head can_head

  if _ask_help_requested "${1:-}"; then
    ask_help_sync_all
    return 0
  fi

  _as_cli_parse_global_flags _ask_argv "$@" || return 1
  while [[ ${#_ask_argv[@]} -gt 0 ]]; do
    case "${_ask_argv[0]}" in
      --dry-run) dry_run=1; _ask_argv=("${_ask_argv[@]:1}") ;;
      *)
        _ask_err "ask sync all: unexpected argument: ${_ask_argv[0]}"
        return 1
        ;;
    esac
  done

  canonical=$(_ask_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)
  script_dir="${_ASK_ALIASES_LIB_DIR}/.."

  if [[ "$pwd_here" != "$canonical" ]]; then
    _ask_warn "ask sync all: pwd is not canonical -- syncing clones for ${repo_name} anyway"
    _ask_warn "ask sync all:   canonical: ${canonical}"
    _ask_warn "ask sync all:   pwd:       ${pwd_here}"
  fi

  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _ask_err "ask sync all: canonical has no origin remote"
    return 1
  }

  can_head=$(git -C "$canonical" rev-parse --short main 2>/dev/null || echo '?')
  _ask_info "ask sync all: ${repo_name} @ ${can_head}"
  _ask_info "canonical: ${canonical}"
  [[ "$dry_run" == 1 ]] && _ask_info "ask sync all: dry-run (no changes)"

  while IFS= read -r clone; do
    [[ -n "$clone" ]] || continue
    clones+=("$(readlink -f "$clone")")
  done < <(agent_session_clones_list "$origin")

  if [[ ${#clones[@]} -eq 0 ]]; then
    _ask_info "ask sync all: no session clones"
    return 0
  fi

  echo ""
  for clone in "${clones[@]}"; do
    behind=$(_ask_clone_behind_canonical "$clone" "$canonical")
    ahead=$(_ask_clone_ahead_of_canonical "$clone" "$canonical")
    head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')

    if [[ "$behind" == 0 || "$behind" == '?' ]]; then
      if _ask_clone_has_dirty_worktree "$clone"; then
        _ask_info "ask sync all: ${clone}"
        _ask_info "ask sync all:   HEAD ${head}  0 behind  dirty -- would auto-commit only"
        if [[ "$dry_run" == 0 ]]; then
          "${script_dir}/auto-commit-session-work.sh" "$clone" || true
        fi
      else
        _ask_info "ask sync all: ${clone}"
        _ask_info "ask sync all:   HEAD ${head}  already aligned (0 behind)"
      fi
      skipped=$((skipped + 1))
      continue
    fi

    _ask_info "ask sync all: ${clone}"
    _ask_info "ask sync all:   HEAD ${head}  ${behind} behind canonical  ${ahead} ahead"
    if [[ "$dry_run" == 1 ]]; then
      _ask_info "ask sync all:   (dry-run) would fast-forward or rebase onto local-sync/main"
      would_sync=$((would_sync + 1))
      continue
    fi

    if _ask_sync_clone_behind_canonical "$clone" "$canonical"; then
      head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')
      _ask_ok "ask sync all: aligned ${clone} @ ${head}"
      synced=$((synced + 1))
    else
      _ask_err "ask sync all: failed ${clone} (resolve conflicts or .agentstack-bump, then re-run)"
      failed=$((failed + 1))
    fi
  done

  echo ""
  if [[ "$dry_run" == 1 ]]; then
    _ask_info "ask sync all: would_sync=${would_sync} skipped=${skipped}"
  else
    _ask_info "ask sync all: synced=${synced} skipped=${skipped} failed=${failed}"
  fi
  [[ "$failed" -eq 0 ]]
}

# ask sync -- local-sync handoff (session clone -> canonical). Former bare `ask`.
ask_sync() {
  local -a _ask_argv sync_target

  if _ask_help_requested "${1:-}"; then
    ask_help_sync
    return 0
  fi

  _ask_guard_human_only "ask sync" || return 1

  _as_cli_parse_global_flags _ask_argv "$@" || return 1

  if [[ "${_ask_argv[0]:-}" == "all" ]]; then
    if _ask_help_requested "${_ask_argv[1]:-}"; then
      ask_help_sync_all
      return 0
    fi
    ask_sync_all "${_ask_argv[@]:1}"
    return $?
  fi

  _ask_parse_args "${_ask_argv[@]}" || return 1
  [[ "$_ASK_PARSE_HELP" == 1 ]] && { ask_help_sync; return 0; }
  if [[ "$_ASK_PARSE_SYNC" == 1 ]]; then
    _ask_err "ask sync: --sync is only valid on ask up (try: ask up --sync)"
    return 1
  fi

  sync_target=$(_ask_resolve_sync_target "") || return 1
  if [[ -n "$_ASK_PARSE_FROM_CLONE" ]]; then
    _ask_replace_from_clone "$sync_target" "$_ASK_PARSE_FROM_CLONE"
    return $?
  fi
  _ask_push "$sync_target" "$_ASK_PARSE_FORCE" "$_ASK_PARSE_STASHES"
}

_ask_print_handoff_report() {
  local sync_target="$1" origin_target="$2" repo_name="$3" selected="${4:-}"
  local pwd_here clone head ahead behind sel
  local -a clones=()

  sync_target=$(readlink -f "$sync_target")
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  echo "ask: pwd: ${pwd_here}"
  echo "ask: canonical (${repo_name}): ${sync_target}"
  if [[ "$pwd_here" == "$sync_target" ]]; then
    echo "pwd (${pwd_here}) is canonical"
  fi

  while IFS= read -r clone; do
    [[ -n "$clone" ]] || continue
    clones+=("$(readlink -f "$clone")")
  done < <(agent_session_clones_list "$origin_target")

  echo "ask: session clones (${#clones[@]}):"
  if [[ "${#clones[@]}" -eq 0 ]]; then
    echo "ask:   (none)"
    return 0
  fi

  for clone in "${clones[@]}"; do
    head=$(git -C "$clone" log -1 --oneline main 2>/dev/null \
      || git -C "$clone" log -1 --oneline 2>/dev/null \
      || echo "(no commits)")
    ahead=$(_ask_clone_ahead_of_canonical "$clone" "$sync_target")
    behind=$(_ask_clone_behind_canonical "$clone" "$sync_target")
    sel=""
    [[ -n "$selected" && "$clone" == "$(readlink -f "$selected")" ]] \
      && sel="  [selected for handoff]"
    printf 'ask:   %s%s\n' "$clone" "$sel"
    printf 'ask:     HEAD %s  ahead canonical: %s  behind canonical: %s commit(s)\n' \
      "$head" "$ahead" "$behind"
  done
}


# --- ask handoff reconcile + canonical WIP ---

_ask_clone_has_dirty_worktree() {
  local clone="$1"
  # Exclude .agentstack.env: ask adopt writes worktree-specific config into it,
  # so a fresh worktree is "dirty" by that file alone. It is init-generated, not
  # agent work -- it should not show as wip, block drop, or be auto-committed.
  [[ -n "$(git -C "$clone" status --porcelain 2>/dev/null -- . ':(exclude).agentstack.env')" ]]
}

_ask_ensure_local_sync_remote() {
  local clone="$1" canonical="$2"
  if git -C "$clone" remote get-url local-sync >/dev/null 2>&1; then
    git -C "$clone" remote set-url local-sync "$canonical"
  else
    git -C "$clone" remote add local-sync "$canonical"
  fi
}

_ask_handoff_reconcile_pop_stash() {
  local clone="$1" stashed="$2"
  [[ "$stashed" == 1 ]] || return 0
  _ask_info "ask: restoring stashed session-clone work..."
  if ! git -C "$clone" stash pop; then
    _ask_warn "ask: stash pop left conflicts -- resolve in session clone (git stash list)"
  fi
}

_ask_canonical_apply_stash_entry_to_clone() {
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
_ask_stash_title_from_list_line() {
  local line="$1"
  if [[ "$line" =~ ^stash@[{][0-9]+[}]:[[:space:]](.*)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
    return 0
  fi
  printf '%s\n' "$line"
}

# Newest stash@{0} is displayed as 1.
_ask_stash_display_num_from_ref() {
  local ref="$1"
  if [[ "$ref" =~ ^stash@[{]([0-9]+)[}]$ ]]; then
    printf '%s\n' "$((BASH_REMATCH[1] + 1))"
    return 0
  fi
  return 1
}

# User-facing stash number (1-based) -> stash@{n}.
_ask_stash_ref_from_display_num() {
  local num="$1"
  [[ "$num" =~ ^[0-9]+$ ]] || return 1
  [[ "$num" -ge 1 ]] || return 1
  printf 'stash@{%s}\n' "$((num - 1))"
}

_ask_stash_display_label() {
  local canonical="$1" ref="$2"
  local num line title
  num=$(_ask_stash_display_num_from_ref "$ref") || { printf '%s\n' "$ref"; return 0; }
  line=$(git -C "$canonical" stash list 2>/dev/null | grep -F "${ref}:" | head -1)
  title=$(_ask_stash_title_from_list_line "${line:-$ref}")
  printf '%s. %s\n' "$num" "$title"
}

_ask_canonical_normalize_stash_ref() {
  local token="$1" ref
  if [[ "$token" =~ ^stash@[{][0-9]+[}]$ ]]; then
    printf '%s\n' "$token"
    return 0
  fi
  if [[ "$token" =~ ^[0-9]+$ ]]; then
    ref=$(_ask_stash_ref_from_display_num "$token") || return 1
    printf '%s\n' "$ref"
    return 0
  fi
  return 1
}

_ask_clone_agent_kind() {
  _ask_session_agent_kind "$1"
}

_ask_canonical_stash_agent_compat_ok() {
  local canonical="$1" clone="$2" stash_ref="$3"
  local script="${_ASK_ALIASES_LIB_DIR}/../ask-stash-compat-check.sh"
  local reason line confirm label
  label=$(_ask_stash_display_label "$canonical" "$stash_ref")
  [[ -x "$script" ]] || script="${_ASK_ALIASES_LIB_DIR}/../ask-stash-compat-check.sh"
  [[ -f "$script" ]] || {
    _ask_warn "ask: stash compat check script missing -- skipping agent review"
    return 0
  }
  if bash "$script" --clone "$clone" --canonical "$canonical" --stash-ref "$stash_ref"; then
    return 0
  fi
  reason=$(bash "$script" --clone "$clone" --canonical "$canonical" --stash-ref "$stash_ref" 2>&1 || true)
  _ask_warn "ask: session-clone agent advises NO for ${label}:"
  printf '%s\n' "$reason" | while IFS= read -r line; do _ask_warn "ask:   ${line}"; done
  read -r -p "ask: move ${label} anyway? [y/N] " confirm </dev/tty
  [[ "${confirm,,}" == y || "${confirm,,}" == yes ]]
}

_ask_canonical_move_selected_stashes_to_clone() {
  local canonical="$1" clone="$2"
  local selection token ref line moved=0 idx confirm label
  local display_num=1 title
  local -a refs=() indices=()
  if ! git -C "$canonical" stash list 2>/dev/null | grep -q .; then
    return 0
  fi
  _ask_info "ask: canonical git stashes:"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    title=$(_ask_stash_title_from_list_line "$line")
    printf '  %s. %s\n' "$display_num" "$title"
    display_num=$((display_num + 1))
  done < <(git -C "$canonical" stash list 2>/dev/null)
  printf '\n'
  read -r -p "ask: stashes to move (comma/space-separated, e.g. 1 3 or all; empty=none): " selection </dev/tty
  selection="${selection//,/ }"
  if [[ -z "${selection// }" ]]; then
    _ask_info "ask: no stashes selected"
    return 0
  fi
  if [[ "${selection,,}" == "all" ]]; then
    while IFS= read -r line; do
      [[ "$line" =~ ^(stash@[{][0-9]+[}]): ]] || continue
      refs+=("${BASH_REMATCH[1]}")
    done < <(git -C "$canonical" stash list 2>/dev/null)
  else
    for token in $selection; do
      ref=$(_ask_canonical_normalize_stash_ref "$token") || {
        _ask_err "ask: invalid stash number: ${token} (use 1, 2, stash@{0}, or all)"
        return 1
      }
      git -C "$canonical" stash show "$ref" >/dev/null 2>&1 || {
        label=$(_ask_stash_display_label "$canonical" "$ref")
        _ask_err "ask: no such stash: ${label}"
        return 1
      }
      refs+=("$ref")
    done
  fi
  [[ "${#refs[@]}" -eq 0 ]] && { _ask_info "ask: no stashes selected"; return 0; }
  indices=()
  for ref in "${refs[@]}"; do
    idx="${ref#stash@{}"
    idx="${idx%}}"
    indices+=("$idx")
  done
  while IFS= read -r idx; do
    [[ -n "$idx" ]] || continue
    ref="stash@{${idx}}"
    label=$(_ask_stash_display_label "$canonical" "$ref")
    _ask_info "ask: reviewing canonical stash with session-clone agent: ${label}"
    if ! _ask_canonical_stash_agent_compat_ok "$canonical" "$clone" "$ref"; then
      _ask_info "ask: skipped ${label}"
      continue
    fi
    _ask_info "ask: moving canonical stash to session clone: ${label}"
    if _ask_canonical_apply_stash_entry_to_clone "$canonical" "$clone" "$ref"; then
      moved=$((moved + 1))
    else
      _ask_err "ask: failed to apply ${label} to session clone"
      return 1
    fi
  done < <(printf '%s\n' "${indices[@]}" | sort -rn | uniq)
  [[ "$moved" -gt 0 ]] && _ask_ok "ask: moved ${moved} canonical stash(es) to session clone"
  return 0
}

_ask_canonical_move_wip_to_clone() {
  local canonical="$1" clone="$2" handle_stashes="${3:-0}"
  local confirm has_dirty=0 has_stash=0
  [[ "$handle_stashes" == 1 ]] || return 0
  _ask_clone_has_dirty_worktree "$canonical" && has_dirty=1
  git -C "$canonical" stash list 2>/dev/null | grep -q . && has_stash=1
  [[ "$has_dirty" == 1 || "$has_stash" == 1 ]] || return 0
  if [[ "${AS_CLI_QUIET:-0}" -eq 1 ]]; then
    _ask_warn "ask: quiet mode -- not moving canonical WIP to session clone"
    return 0
  fi
  if [[ "$has_dirty" == 1 ]]; then
    _ask_warn "ask: canonical has uncommitted changes"
    confirm=""
    read -r -p "ask: stash uncommitted canonical work? [y/N] " confirm </dev/tty \
      || { _ask_warn "ask: no tty -- leaving uncommitted canonical work in place"; return 0; }
    if [[ "${confirm,,}" != y && "${confirm,,}" != yes ]]; then
      _ask_info "ask: leaving uncommitted canonical work in place"
      [[ "$has_stash" == 0 ]] && return 0
    else
      _ask_info "ask: stashing uncommitted canonical work..."
      git -C "$canonical" stash push -u -m "ask-move-to-session-clone-$(date +%s)" \
        || { _ask_err "ask: failed to stash canonical changes"; return 1; }
    fi
  fi
  _ask_canonical_move_selected_stashes_to_clone "$canonical" "$clone"
}

_ask_clone_ahead_of_canonical() {
  local clone="$1" canonical="$2" ahead _behind
  read -r ahead _behind < <(_ask_clone_canonical_ahead_behind "$clone" "$canonical")
  printf '%s\n' "$ahead"
}

# Canonical must not lag origin/main before handoff; prompt to ff-only merge if it does.
_ask_canonical_assert_not_behind_origin() {
  local canonical="$1" ahead behind confirm

  git -C "$canonical" fetch -q origin main 2>/dev/null || true
  read -r ahead behind < <(_ask_origin_ahead_behind "$canonical")
  if [[ "${behind:-0}" == 0 || "${behind}" == '?' ]]; then
    return 0
  fi

  _ask_warn "ask: canonical is ${behind} commit(s) behind origin/main"
  _ask_warn "ask:   canonical must not lag origin/main"
  read -r -p "ask: merge origin/main into canonical now (ff-only)? [y/N] " confirm </dev/tty \
    || { _ask_err "ask: aborted -- no tty; align canonical with origin/main first"; return 1; }
  if [[ "${confirm,,}" != y && "${confirm,,}" != yes ]]; then
    _ask_err "ask: aborted -- align canonical with origin/main, then re-run ask"
    return 1
  fi
  git -C "$canonical" merge --ff-only origin/main \
    || { _ask_err "ask: ff-only merge of origin/main failed -- reconcile canonical manually"; return 1; }
  _ask_ok "ask: canonical fast-forwarded to origin/main"
  return 0
}

# Auto-commit (if dirty) and reconcile one session clone that is behind canonical.
_ask_sync_clone_behind_canonical() {
  local clone="$1" canonical="$2"
  local behind script_dir="${_ASK_ALIASES_LIB_DIR}/.."

  behind=$(_ask_clone_behind_canonical "$clone" "$canonical")
  [[ "$behind" == 0 || "$behind" == '?' ]] && return 0

  _ask_info "ask: auto-syncing session clone (${behind} behind canonical): ${clone}"
  if _ask_clone_has_dirty_worktree "$clone"; then
    _ask_info "ask: auto-committing dirty work before sync..."
    "${script_dir}/auto-commit-session-work.sh" "$clone" || true
  fi
  _ask_handoff_reconcile_clone "$clone" "$canonical"
}

# Every session clone behind canonical is synced automatically (no prompt).
_ask_auto_sync_all_clones_behind_canonical() {
  local canonical="$1" origin="$2"
  local clone failed=0

  while IFS= read -r clone; do
    [[ -n "$clone" ]] || continue
    if ! _ask_sync_clone_behind_canonical "$clone" "$canonical"; then
      failed=1
    fi
  done < <(agent_session_clones_list "$origin")

  [[ "$failed" -eq 0 ]]
}

# Pick the session clone farthest ahead of canonical (tie: newest commit on main).
_ask_pick_handoff_clone() {
  local canonical="$1" origin="$2" repo_name="$3" force="${4:-0}"
  local ask_last=0 init_time skipped=0
  local candidate best_dir="" best_ahead=-1 best_time=0 ahead t

  if [[ -f "${canonical}/.git/agentstack-ask-last" ]]; then
    ask_last=$(tr -d '[:space:]' < "${canonical}/.git/agentstack-ask-last")
    [[ "$ask_last" =~ ^[0-9]+$ ]] || ask_last=0
  fi

  while IFS= read -r candidate; do
    [[ -n "$candidate" ]] || continue

    if [[ "$force" == 1 && "$ask_last" -gt 0 ]]; then
      init_time=$(_ask_session_init_time "$candidate")
      if [[ "$init_time" -le "$ask_last" ]]; then
        skipped=$((skipped + 1))
        continue
      fi
    fi

    ahead=$(_ask_clone_ahead_of_canonical "$candidate" "$canonical")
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
    if [[ "$force" == 1 && "$ask_last" -gt 0 ]]; then
      echo "ask: --force: no session clone initialized after the last ask for ${repo_name}" >&2
      echo "ask:   last ask: $(date -d "@${ask_last}" '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null || date -r "$ask_last" '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null || echo "@${ask_last}")" >&2
      if [[ "$skipped" -gt 0 ]]; then
        echo "ask:   ignored ${skipped} older session clone(s); align a new session (init_*_session.sh) or omit --force" >&2
      fi
    else
      echo "ask: no session clone for ${repo_name}" >&2
    fi
    return 1
  fi

  if [[ "$force" == 1 && "$skipped" -gt 0 ]]; then
    echo "ask: --force: ignored ${skipped} session clone(s) initialized before last ask" >&2
  fi

  printf '%s\n' "$best_dir"
  return 0
}

_ask_handoff_reconcile_clone() {
  local clone="$1" canonical="$2"
  local ahead behind branch stashed=0
  # Linked git worktrees share canonical's repo/config; a local-sync remote + rebase
  # would pollute shared config and is unnecessary. Skip (not yet supported).
  if _agent_session_is_linked_worktree "$clone"; then
    _ask_warn "ask: skipping linked git worktree (handoff not yet supported): ${clone}"
    return 0
  fi
  _ask_ensure_local_sync_remote "$clone" "$canonical"
  git -C "$clone" fetch -q local-sync main \
    || { _ask_err "ask: fetch local-sync/main failed in session clone"; return 1; }
  if _ask_clone_has_dirty_worktree "$clone"; then
    _ask_info "ask: stashing uncommitted session-clone work before reconcile..."
    git -C "$clone" stash push -u -m "ask-handoff-reconcile-$(date +%s)" \
      || { _ask_err "ask: failed to stash uncommitted changes"; return 1; }
    stashed=1
  fi
  if [[ -f "${clone}/.agentstack-bump" ]]; then
    _ask_handoff_reconcile_pop_stash "$clone" "$stashed"
    _ask_err "ask: session clone has pending .agentstack-bump; apply it before ask"
    return 1
  fi
  ahead=$(_ask_clone_ahead_of_canonical "$clone" "$canonical")
  behind=$(_ask_clone_behind_canonical "$clone" "$canonical")
  if [[ "$behind" == 0 && "$ahead" == 0 ]]; then
    _ask_handoff_reconcile_pop_stash "$clone" "$stashed"
    return 0
  fi
  if [[ "$behind" -gt 0 && "$ahead" == 0 ]]; then
    _ask_info "ask: session clone behind canonical -- fast-forwarding to local-sync/main"
    git -C "$clone" merge --ff-only local-sync/main \
      || { _ask_handoff_reconcile_pop_stash "$clone" "$stashed"; _ask_err "ask: ff-only merge failed"; return 1; }
    # merge/rebase advances the index but does not recurse into submodules; realign
    # the .agentstack checkout so a bump does not linger as a "modified"
    # (new commits) dirty state that the next sync would auto-commit as a revert.
    git -C "$clone" submodule update --recursive >/dev/null 2>&1 || true
    _ask_handoff_reconcile_pop_stash "$clone" "$stashed"
    return 0
  fi
  _ask_info "ask: session clone diverged from canonical -- rebasing onto local-sync/main (canonical wins)"
  branch=$(git -C "$clone" branch --show-current 2>/dev/null || echo main)
  # A pure reword of an already-synced commit is patch-identical and git rebase
  # drops it silently -- the clone realigns to canonical (canonical's message
  # stays authoritative). A conflict here means the clone rewrote a commit that
  # canonical already has AND changed its content. Canonical is authoritative, so
  # do not force the clone's version onto it: abort (clone left clean, commits
  # intact) and have the agent re-apply only net-new work on top of canonical.
  if ! git -C "$clone" rebase local-sync/main; then
    git -C "$clone" rebase --abort 2>/dev/null || true
    _ask_handoff_reconcile_pop_stash "$clone" "$stashed"
    _ask_err "ask: clone rewrote a commit already in canonical; canonical is authoritative."
    _ask_err "ask:   rebase aborted -- clone left clean, your commits intact."
    _ask_err "ask:   Do NOT amend/rewrite an already-synced commit. Re-apply only your"
    _ask_err "ask:   NET-NEW changes as a fresh commit on top of canonical, then re-run ask:"
    _ask_err "ask:     git -C '${clone}' reset --soft local-sync/main && git -C '${clone}' commit"
    _ask_err "ask:   If the rewrite is intended, make the clone win instead (see ask list for <n>):"
    _ask_err "ask:     ask sync --from-session-clone=<n>"
    return 1
  fi
  git -C "$clone" submodule update --recursive >/dev/null 2>&1 || true
  _ask_handoff_reconcile_pop_stash "$clone" "$stashed"
  return 0
}

_ask_handoff_preflight() {
  local clone="$1" canonical="$2"
  local behind
  behind=$(_ask_clone_behind_canonical "$clone" "$canonical")
  [[ "$behind" == 0 || "$behind" == '?' ]] && return 0
  _ask_info "ask: selected clone is ${behind} commit(s) behind canonical -- reconciling"
  _ask_handoff_reconcile_clone "$clone" "$canonical"
}

_ask_push() {
  local sync_target="$1"
  local force="${2:-0}" handle_stashes="${3:-0}"
  local origin_target best_dir="" commit repo_name ahead pushed=0

  sync_target=$(readlink -f "$sync_target")
  [[ -d "${sync_target}/.git" ]] || {
    echo "ask: not a git repo: $sync_target" >&2
    return 1
  }

  _ask_guard_active_sessions "$sync_target" || return 1

  origin_target=$(git -C "$sync_target" remote get-url origin 2>/dev/null) || {
    echo "ask: canonical local repo has no origin remote: $sync_target" >&2
    return 1
  }

  repo_name=$(basename "$sync_target")

  _ask_canonical_assert_not_behind_origin "$sync_target" || return 1
  _ask_auto_sync_all_clones_behind_canonical "$sync_target" "$origin_target" || return 1

  best_dir=$(_ask_pick_handoff_clone "$sync_target" "$origin_target" "$repo_name" "$force") || return 1

  # Linked git worktrees share canonical's repo/config, so the local-sync push
  # handoff (and origin hardening) do not apply and could corrupt canonical. Not yet
  # supported -- guard rather than do something harmful. (Full clones proceed.)
  if _agent_session_is_linked_worktree "$best_dir"; then
    _ask_err "ask: selected worktree is a linked git worktree (shares canonical's repo):"
    _ask_err "ask:   ${best_dir}"
    _ask_err "ask: 'ask sync' handoff for linked worktrees is not yet supported."
    _ask_err "ask:   commit there, then merge/rebase its branch into canonical main manually."
    return 1
  fi

  _ask_canonical_move_wip_to_clone "$sync_target" "$best_dir" "$handle_stashes" || return 1
  _ask_handoff_preflight "$best_dir" "$sync_target" || return 1

  ahead=$(_ask_clone_ahead_of_canonical "$best_dir" "$sync_target")
  _ask_print_handoff_report "$sync_target" "$origin_target" "$repo_name" "$best_dir"

  if [[ "$ahead" == 0 ]]; then
    _ask_info "ask: nothing to handoff (no session clone ahead of canonical)"
    return 0
  fi

  if git -C "$best_dir" remote get-url local-sync >/dev/null 2>&1; then
    git -C "$best_dir" remote set-url local-sync "$sync_target"
  else
    git -C "$best_dir" remote add local-sync "$sync_target"
  fi

  commit=$(git -C "$best_dir" log -1 --oneline)
  echo "ask: ${commit}"
  echo "ask: ${best_dir} -> ${sync_target}"
  git -C "$best_dir" push local-sync main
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
    _ask_auto_sync_all_clones_behind_canonical "$sync_target" "$origin_target" || return 1
  fi
}

# Move the other session clones off a canonical history that was just replaced.
# Only each clone's own commits are carried over (rebase --onto): a plain rebase
# would replay the removed commits, and the next ask sync would hand them back.
# $3 is the clone that won, $4 the old canonical main, $5 a canonical branch holding it.
_ask_realign_clones_after_replace() {
  local canonical="$1" origin="$2" winner="$3" old_main="$4" backup="$5"
  local clone base failed=0

  while IFS= read -r clone; do
    [[ -n "$clone" && "$clone" != "$winner" ]] || continue
    if _agent_session_is_linked_worktree "$clone" \
        || [[ "$(git -C "$clone" branch --show-current 2>/dev/null)" != main ]]; then
      _ask_warn "ask: not realigned (linked worktree, or not on main): ${clone}"
      failed=1
      continue
    fi
    _ask_ensure_local_sync_remote "$clone" "$canonical"
    if ! git -C "$clone" fetch -q local-sync main "$backup" \
        || ! base=$(git -C "$clone" merge-base HEAD "$old_main"); then
      _ask_warn "ask: not realigned (cannot compare with the old canonical main): ${clone}"
      failed=1
      continue
    fi
    if git -C "$clone" rebase -q --autostash --onto local-sync/main "$base"; then
      git -C "$clone" submodule update --recursive >/dev/null 2>&1 || true
      _ask_info "ask: realigned session clone: ${clone}"
    else
      git -C "$clone" rebase --abort 2>/dev/null || true
      _ask_warn "ask: not realigned (its own commits conflict with the new main): ${clone}"
      _ask_warn "ask:   resolve: git -C '${clone}' rebase --onto local-sync/main ${base}"
      failed=1
    fi
  done < <(agent_session_clones_list "$origin")

  if [[ "$failed" == 1 ]]; then
    _ask_warn "ask: fix the clones above before the next ask sync, or it may bring removed commits back"
  fi
  return 0
}

# ask sync --from-session-clone=<n>: session clone #n wins over canonical. Unpublished
# canonical commits that the clone lacks are removed from main, after a prompt.
# Commits already on origin/main are never removed.
_ask_replace_from_clone() {
  local canonical="$1" index="$2"
  local origin clone old_main new_main removed added backup confirm

  canonical=$(readlink -f "$canonical")
  [[ -d "${canonical}/.git" ]] || { _ask_err "ask: not a git repo: ${canonical}"; return 1; }
  _ask_guard_active_sessions "$canonical" || return 1
  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _ask_err "ask: canonical local repo has no origin remote: ${canonical}"
    return 1
  }

  # Resolve the number first: anything that moves a clone's main can reorder the list.
  clone=$(_ask_session_clone_at_index "$origin" "$index") || {
    _ask_err "ask: no session clone #${index} (see: ask list)"
    return 1
  }
  if _agent_session_is_linked_worktree "$clone"; then
    _ask_err "ask: session clone #${index} is a linked git worktree (not supported): ${clone}"
    return 1
  fi
  if [[ "$(git -C "$clone" branch --show-current)" != main ]]; then
    _ask_err "ask: session clone #${index} is not on main: ${clone}"
    return 1
  fi
  if [[ -f "${clone}/.agentstack-bump" ]]; then
    _ask_err "ask: session clone has pending .agentstack-bump; apply it before ask"
    return 1
  fi
  if [[ "$(git -C "$canonical" branch --show-current)" != main ]]; then
    _ask_err "ask: canonical is not on main: ${canonical}"
    return 1
  fi
  if [[ -n "$(git -C "$canonical" status --porcelain --untracked-files=no --ignore-submodules)" ]]; then
    _ask_err "ask: canonical has uncommitted changes -- commit or stash them first"
    return 1
  fi

  _ask_canonical_assert_not_behind_origin "$canonical" || return 1

  _ask_ensure_local_sync_remote "$clone" "$canonical"
  git -C "$clone" fetch -q local-sync main \
    || { _ask_err "ask: fetch local-sync/main failed in session clone"; return 1; }
  old_main=$(git -C "$clone" rev-parse local-sync/main) || return 1
  new_main=$(git -C "$clone" rev-parse main) || return 1
  if [[ "$old_main" == "$new_main" ]]; then
    _ask_info "ask: nothing to do -- canonical already matches session clone #${index}"
    return 0
  fi

  # Published history must survive: origin/main has to be contained in the clone.
  local published
  published=$(git -C "$canonical" rev-parse -q --verify origin/main) || {
    _ask_err "ask: canonical has no origin/main, so published commits cannot be told apart"
    return 1
  }
  if ! git -C "$clone" merge-base --is-ancestor "$published" "$new_main" 2>/dev/null; then
    _ask_err "ask: session clone #${index} lacks commits already published on origin/main"
    _ask_err "ask:   published history is never removed -- rebase the clone onto origin/main first"
    return 1
  fi

  removed=$(git -C "$clone" log --oneline "${new_main}..${old_main}") || return 1
  added=$(git -C "$clone" log --oneline "${old_main}..${new_main}") || return 1

  _ask_warn "ask: session clone #${index} will win over canonical"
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
  if _ask_clone_has_dirty_worktree "$clone"; then
    _ask_warn "ask: the session clone has uncommitted work, which is NOT included"
  fi
  echo ""

  confirm=""
  read -r -p "ask: replace canonical main with session clone #${index}? [y/N] " confirm </dev/tty \
    || { _ask_err "ask: aborted -- no tty to confirm on"; return 1; }
  if [[ "${confirm,,}" != y && "${confirm,,}" != yes ]]; then
    _ask_info "ask: aborted -- canonical unchanged"
    return 1
  fi

  backup="ask-replaced/$(date +%Y%m%d-%H%M%S)"
  git -C "$canonical" branch "$backup" "$old_main" \
    || { _ask_err "ask: could not create backup branch ${backup}"; return 1; }

  # The lease rejects the push if canonical main moved while the prompt was open.
  if ! git -C "$clone" push --force-with-lease="main:${old_main}" local-sync "${new_main}:refs/heads/main"; then
    git -C "$canonical" branch -q -D "$backup" || true
    _ask_err "ask: push to canonical failed -- canonical unchanged"
    return 1
  fi
  git -C "$canonical" submodule update --recursive >/dev/null 2>&1 || true
  date +%s > "${canonical}/.git/agentstack-ask-last"

  _ask_ok "ask: canonical main is now $(git -C "$canonical" log -1 --oneline main)"
  _ask_info "ask: old main saved as branch ${backup}; to undo:"
  _ask_info "ask:   git -C '${canonical}' reset --keep ${backup}"

  _ask_realign_clones_after_replace "$canonical" "$origin" "$clone" "$old_main" "$backup"
}

_ask_resolve_sync_target() {
  local repo_arg="${1:-}"
  local here sync_target base in_clone

  if [[ -n "$repo_arg" ]]; then
    sync_target=$(_ask_sync_root "$repo_arg") || {
      echo "ask: no canonical local repo found for: ${repo_arg}" >&2
      echo "ask:   set AGENTSTACK_PROJECT_ROOTS to the dir(s) holding your checkouts" >&2
      return 1
    }
  else
    here=$(git rev-parse --show-toplevel 2>/dev/null) || {
      echo "ask: not in a git repo (pwd-oriented -- cd to the repo first)" >&2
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
      sync_target=$(_ask_sync_target_from_worktree "$here") || {
        echo "ask: cannot resolve canonical local repo from: $here" >&2
        return 1
      }
    else
      sync_target="$here"
    fi
  fi

  printf '%s\n' "$(readlink -f "$sync_target")"
}

ask()
{
  local -a _ask_argv
  local arg
  _as_cli_parse_global_flags _ask_argv "$@" || return 1

  for arg in "${_ask_argv[@]}"; do
    case "$arg" in
      -h|--help|help) _ask_main_usage; return 0 ;;
    esac
  done

  if [[ ${#_ask_argv[@]} -eq 0 ]]; then
    _ask_main_usage
    return 0
  fi

  _ask_err "ask: use a subcommand (try: ask help)"
  return 1
}

# Refuse to push over a non-SSH origin. HTTPS hangs on an interactive
# username/password prompt (and GitHub no longer accepts a plain password
# there anyway -- only a PAT), which blocks ask up / ask publish outright and,
# in ask publish's per-consumer loop, would stall every consumer behind it.
# SSH is the only remote scheme ask ever pushes over.
_ask_require_ssh_remote() {
  local repo="$1" url
  url=$(git -C "$repo" remote get-url origin 2>/dev/null) || return 0
  case "$url" in
    git@*|ssh://*) return 0 ;;
  esac
  _ask_err "origin is not an SSH remote (${url}) -- ask only pushes over SSH"
  _ask_err "fix: git -C ${repo} remote set-url origin git@<host>:<owner>/<repo>.git"
  return 1
}

ask_up()
{
  local -a _ask_argv
  _as_cli_parse_global_flags _ask_argv "$@" || return 1
  set -- "${_ask_argv[@]}"
  if _ask_help_requested "${1:-}"; then
    ask_help_up
    return 0
  fi
  if [[ "${1:-}" == "trim" ]]; then
    shift
    ask_up_trim "$@"
    return $?
  fi

  _ask_guard_human_only "ask up" || return 1

  _ask_parse_args "$@" || return 1

  if [[ "$_ASK_PARSE_HELP" == 1 ]]; then
    ask_help_up
    return 0
  fi

  if [[ "$_ASK_PARSE_SYNC" != 1 ]] && [[ "$_ASK_PARSE_FORCE" == 1 || "$_ASK_PARSE_STASHES" == 1 || -n "$_ASK_PARSE_FROM_CLONE" ]]; then
    _ask_err "ask up: -f/--force, --stashes, and --from-session-clone configure the ask sync handoff and require --sync (try: ask up --sync -f)"
    return 1
  fi

  local sync_target
  sync_target=$(_ask_resolve_sync_target "") || return 1

  if [[ -n "$_ASK_PARSE_FROM_CLONE" ]]; then
    _ask_replace_from_clone "$sync_target" "$_ASK_PARSE_FROM_CLONE" || return 1
  elif [[ "$_ASK_PARSE_SYNC" == 1 ]]; then
    _ask_push "$sync_target" "$_ASK_PARSE_FORCE" "$_ASK_PARSE_STASHES" || return 1
  fi

  _ask_require_ssh_remote "$sync_target" || return 1

  _ask_info "ask up: ${sync_target} -> origin main"
  git -C "$sync_target" push origin main
}

# ask drop (upstream) -- copy generic work from a consumer clone into agentstack.
_ask_drop_upstream() {
  local src="$1" dest="${2:-}" here base in_clone=0 as_origin abs_src rel
  local best="" best_t=0 cand t target session_guid desc ledger

  here=$(git rev-parse --show-toplevel 2>/dev/null) || {
    _ask_err "ask drop: not in a git repo"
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
    _ask_err "ask drop: upstream drop runs only from a consumer session clone"
    return 1
  fi

  as_origin=$(git -C "${here}/.agentstack" remote get-url origin 2>/dev/null) || {
    _ask_err "ask drop: no .agentstack submodule here -- not a consumer clone"
    return 1
  }

  abs_src=$(readlink -f "$src" 2>/dev/null) || { _ask_err "ask drop: not found: $src"; return 1; }
  [[ -e "$abs_src" ]] || { _ask_err "ask drop: not found: $src"; return 1; }
  case "$abs_src" in
    "$here"/*) rel="${abs_src#"${here}/"}" ;;
    *) _ask_err "ask drop: <src> must be inside this clone: $abs_src"; return 1 ;;
  esac
  [[ -n "$dest" ]] || dest="$rel"

  while IFS= read -r cand; do
    [[ -n "$cand" ]] || continue
    [[ "$cand" == "$here" ]] && continue
    t=$(git -C "$cand" log -1 --format=%ct 2>/dev/null) || continue
    if [[ "$t" -gt "$best_t" ]]; then
      best_t=$t
      best="$cand"
    fi
  done < <(agent_session_clones_list "$as_origin")

  if [[ -z "$best" ]]; then
    _ask_err "ask drop: no agentstack session clone found (origin: $as_origin)"
    _ask_err "ask drop:   create one (grok/claude worktree, then 'ask adopt') and retry"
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
    _ask_warn "ask drop: multi-file drop; ensure each file carries Dropit-Id: ${session_guid}"
  fi

  if [[ -f "$ledger" ]] && grep -qF "$session_guid" "$ledger" 2>/dev/null; then
    _ask_warn "ask drop: ledger already lists ${session_guid} in ${ledger}"
  else
    printf '%s  %s\n' "$session_guid" "$desc" >> "$ledger"
    _ask_info "ask drop: recorded ${session_guid} in ${ledger} (commit this file in the consumer)"
  fi

  _ask_info "ask drop: ${rel}  ->  ${best}/${dest}"
  _ask_info "ask drop: review + commit in the agentstack clone, then ask sync."
  return 0
}

# Archive and remove one session clone; roll dirty work into survivor when set.
_ask_drop_session_clone() {
  local clone="$1" survivor="$2" canonical="$3"
  local archive_dir detail

  clone=$(readlink -f "$clone")
  [[ -n "$survivor" ]] && survivor=$(readlink -f "$survivor")

  if ! _agent_session_clone_is_valid "$clone" "$(git -C "$canonical" remote get-url origin 2>/dev/null)"; then
    _ask_err "ask drop: not a session clone (nested .agentstack submodule?)"
    _ask_err "ask drop:   ${clone}"
    _ask_err "ask drop: session clones have a .git directory; see: ask list"
    return 1
  fi

  if detail=$(_ask_clone_active_agent_session_detail "$clone"); then
    _ask_err "ask drop: cannot remove clone with an active agent session"
    while IFS= read -r line; do
      [[ -n "$line" ]] && _ask_err "ask drop:   ${line}"
    done <<<"$detail"
    _ask_err "ask drop:   ${clone}"
    return 1
  fi

  if _ask_up_trim_clone_unlanded "$clone" "$canonical"; then
    _ask_err "ask drop: clone has commits not yet in canonical -- run 'ask sync' (or cherry-pick) first"
    _ask_err "ask drop:   ${clone}"
    return 1
  fi

  if _ask_up_trim_clone_dirty "$clone"; then
    if [[ -z "$survivor" ]]; then
      _ask_err "ask drop: only session clone and dirty -- commit or clear work first"
      _ask_err "ask drop:   ${clone}"
      return 1
    fi
    _ask_info "ask drop: consolidating dirty work -> ${survivor}"
    read -r _f _c < <(_ask_up_trim_rollover "$clone" "$survivor")
  fi

  archive_dir=$(_ask_up_trim_resolve_archive_dir "$canonical" "")
  _ask_up_trim_archive_clone "$clone" "$archive_dir" 0 \
    || { _ask_err "ask drop: archive failed -- clone left in place"; return 1; }
  return 0
}

# ask drop (no args) -- archive every session clone except #1 (collapse into one).
_ask_drop_all() {
  local force="${1:-0}"
  local canonical origin repo_name pwd_here survivor
  local -a clones=()
  local clone agent head idx line

  canonical=$(_ask_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  if [[ "$pwd_here" != "$canonical" ]]; then
    _ask_warn "ask drop: pwd is not canonical -- dropping clones for ${repo_name} anyway"
    _ask_warn "ask drop:   canonical: ${canonical}"
    _ask_warn "ask drop:   pwd:       ${pwd_here}"
  fi

  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _ask_err "ask drop: canonical has no origin remote"
    return 1
  }

  mapfile -t clones < <(agent_session_clones_list "$origin")
  if [[ ${#clones[@]} -eq 0 ]]; then
    _ask_info "ask drop: no session clones for ${repo_name}"
    return 0
  fi
  if [[ ${#clones[@]} -eq 1 ]]; then
    _ask_info "ask drop: one session clone already (#1) -- nothing to drop"
    return 0
  fi

  survivor=$(readlink -f "${clones[0]}")
  agent=$(_ask_session_agent_kind "$survivor")
  head=$(git -C "$survivor" rev-parse --short HEAD 2>/dev/null || echo '?')
  _ask_info "ask drop: keeping #1 ${agent} @ ${head}"
  _ask_info "ask drop:   ${survivor}"
  _ask_info "ask drop: removing ${#clones[@]} other session clone(s)"

  read -r -p "ask drop: remove $(( ${#clones[@]} - 1 )) session clone(s), keep #1? [y/N] " line
  [[ "$line" == [yY] || "$line" == [yY][eE][sS] ]] || {
    _ask_info "ask drop: aborted"
    return 1
  }

  for ((idx=${#clones[@]}-1; idx>=1; idx--)); do
    clone=$(readlink -f "${clones[idx]}")
    agent=$(_ask_session_agent_kind "$clone")
    head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')
    _ask_info "ask drop: #$((idx + 1)) ${agent} @ ${head}"
    _ask_info "ask drop:   ${clone}"
    if [[ "$force" -ne 1 && "$clone" == "$pwd_here" ]]; then
      _ask_warn "ask drop: skipping your current pwd clone (use --force to include it)"
      continue
    fi
    _ask_drop_session_clone "$clone" "$survivor" "$canonical" || return 1
    _ask_ok "ask drop: removed #$((idx + 1)) (${agent})"
  done

  _ask_ok "ask drop: collapsed to one session clone (#1)"
  return 0
}

# ask drop -- archive session clone(s), or copy generic work upstream (consumer pwd).
ask_drop() {
  local -a _ask_argv clones=() rest=()
  local index canonical origin repo_name pwd_here clone survivor
  local agent head force=0 arg

  if _ask_help_requested "${1:-}"; then
    ask_help_drop
    return 0
  fi

  _as_cli_parse_global_flags _ask_argv "$@" || return 1

  # Pull --force/-f out (applies to index drops: override the #1 / pwd guard).
  for arg in "${_ask_argv[@]}"; do
    case "$arg" in
      --force|-f) force=1 ;;
      *) rest+=("$arg") ;;
    esac
  done
  _ask_argv=("${rest[@]}")

  if [[ ${#_ask_argv[@]} -eq 0 ]]; then
    _ask_drop_all "$force"
    return $?
  fi
  if [[ ${#_ask_argv[@]} -le 2 && ! "${_ask_argv[0]}" =~ ^[0-9]+$ ]]; then
    _ask_drop_upstream "${_ask_argv[@]}"
    return $?
  fi
  if [[ ${#_ask_argv[@]} -ne 1 ]]; then
    _ask_err "ask drop: usage: ask drop | ask drop <n> | ask drop <src> [<dest>]"
    return 1
  fi
  index="${_ask_argv[0]}"
  if ! [[ "$index" =~ ^[0-9]+$ ]]; then
    _ask_err "ask drop: invalid index: ${index} (see: ask list)"
    return 1
  fi

  canonical=$(_ask_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)

  if [[ "$pwd_here" != "$canonical" ]]; then
    _ask_warn "ask drop: pwd is not canonical -- dropping clone for ${repo_name} anyway"
    _ask_warn "ask drop:   canonical: ${canonical}"
    _ask_warn "ask drop:   pwd:       ${pwd_here}"
  fi

  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _ask_err "ask drop: canonical has no origin remote"
    return 1
  }

  clone=$(_ask_session_clone_at_index "$origin" "$index") || {
    mapfile -t clones < <(agent_session_clones_list "$origin")
    _ask_err "ask drop: invalid index: ${index} (${#clones[@]} session clone(s); see: ask list)"
    return 1
  }
  clone=$(readlink -f "$clone")

  mapfile -t clones < <(agent_session_clones_list "$origin")
  agent=$(_ask_session_agent_kind "$clone")
  head=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo '?')

  _ask_info "ask drop: #${index} ${agent} @ ${head}"
  _ask_info "ask drop:   ${clone}"

  # Guard: refuse to remove the primary (#1, the 1* active rollover target) or the
  # pwd clone without --force -- the active agent session is almost always one of
  # these, and cwd-based session detection can miss a session run from canonical.
  local is_primary=0 is_pwd=0 what=""
  [[ "$index" -eq 1 ]] && is_primary=1
  [[ "$clone" == "$pwd_here" ]] && is_pwd=1
  if [[ "$force" -ne 1 && ( "$is_primary" -eq 1 || "$is_pwd" -eq 1 ) ]]; then
    [[ "$is_primary" -eq 1 ]] && what="the primary (#1, active) session clone"
    [[ "$is_pwd" -eq 1 ]] && what="${what:+${what} / }your current pwd clone"
    _ask_err "ask drop: refusing to remove ${what} without --force"
    _ask_err "ask drop:   ${clone}"
    _ask_err "ask drop: if you are sure, rerun: ask drop ${index} --force"
    return 1
  fi

  # Hard interactive gate: dropping the LAST agent session for the repo always
  # requires an explicit y, even with --force (no clones would remain otherwise).
  if [[ ${#clones[@]} -eq 1 ]]; then
    local confirm=""
    if { exec 3</dev/tty; } 2>/dev/null; then
      read -r -p "ask drop: this is the LAST agent session for ${repo_name}. Drop it? [y/N] " confirm <&3
      exec 3<&-
    fi
    [[ "$confirm" == [yY] || "$confirm" == [yY][eE][sS] ]] || {
      _ask_info "ask drop: aborted -- last agent session kept"
      return 1
    }
  fi

  survivor=$(_ask_drop_rollover_survivor "$clone" "${clones[@]}") || survivor=""
  _ask_drop_session_clone "$clone" "$survivor" "$canonical" || return 1
  _ask_ok "ask drop: removed #${index} (${agent})"
  return 0
}

# Append a newline to $1 when its last byte is not one (safe to call on missing/empty).
_ask_ensure_trailing_newline() {
  local file="$1"
  [[ -s "$file" ]] || return 0
  [[ -n $(tail -c 1 "$file" | tr -d '\n') ]] && printf '\n' >> "$file"
  return 0
}

# Write gitignored .agentstack.env into a session worktree so init_* can align it.
_ask_adopt_write_env() {
  local canonical="$1" clone_path="$2" origin="$3" title="${4:-}"
  local env_file="${clone_path}/.agentstack.env" project_name

  project_name="$(basename "$canonical")"
  if [[ -f "${canonical}/.agentstack.env" ]]; then
    cp "${canonical}/.agentstack.env" "$env_file"
    # A copied env without a trailing newline would fuse with the first appended
    # line (e.g. ORIGIN_URL=...gitAGENT_SESSION_CLONE_PARENT=...). Normalize first.
    _ask_ensure_trailing_newline "$env_file"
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
  # Optional human-set session title (ask adopt --title). Preferred over the
  # agent-derived title in ask list. Rewrite via grep+append so an arbitrary
  # title (slashes, '>', etc.) never reaches sed as a replacement string.
  if [[ -n "$title" ]]; then
    if grep -q '^ASK_SESSION_TITLE=' "$env_file" 2>/dev/null; then
      grep -v '^ASK_SESSION_TITLE=' "$env_file" > "${env_file}.tmp" \
        && mv "${env_file}.tmp" "$env_file"
    fi
    printf 'ASK_SESSION_TITLE=%s\n' "$title" >> "$env_file"
  fi
}

# ask adopt [--grok|--claude] [--title T] [PATH] -- make an agent-created worktree
# ask-aware: write its .agentstack.env (derived from canonical) and align it via
# init_*_session.sh. ask does NOT create worktrees -- grok/claude do, under their own
# ~/.grok/worktrees / ~/.claude/worktrees. Idempotent. PATH defaults to pwd.
ask_adopt() {
  local agent="" canonical canonical_arg="" origin canonical_origin script_dir worktree gitdir
  local title="" path_arg=""
  if _ask_help_requested "${1:-}"; then
    ask_help_adopt
    return 0
  fi
  _ask_guard_human_only "ask adopt" || return 1
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --grok) agent=grok; shift ;;
      --claude) agent=claude; shift ;;
      --canonical) shift
        [[ $# -gt 0 ]] || { _ask_err "ask adopt: --canonical requires a path"; return 1; }
        canonical_arg="$1"; shift ;;
      --canonical=*) canonical_arg="${1#--canonical=}"; shift ;;
      --title) shift
        [[ $# -gt 0 ]] || { _ask_err "ask adopt: --title requires a value"; return 1; }
        title="$1"; shift ;;
      --title=*) title="${1#--title=}"; shift ;;
      -*) _ask_err "ask adopt: unknown option: $1"; return 1 ;;
      *)
        [[ -z "$path_arg" ]] || { _ask_err "ask adopt: unexpected extra argument: $1"; return 1; }
        path_arg="$1"; shift ;;
    esac
  done
  path_arg="${path_arg:-.}"
  [[ -d "$path_arg" ]] || { _ask_err "ask adopt: path not found: ${path_arg}"; return 1; }
  worktree=$(git -C "$path_arg" rev-parse --show-toplevel 2>/dev/null) || {
    _ask_err "ask adopt: not a git repo: ${path_arg} (point at an agent-created worktree)"
    return 1
  }
  worktree=$(readlink -f "$worktree")
  origin=$(git -C "$worktree" remote get-url origin 2>/dev/null) || {
    _ask_err "ask adopt: worktree has no origin remote"; return 1
  }
  if [[ -n "$canonical_arg" ]]; then
    # Caller (e.g. ask discover) already knows the canonical repo -- use it
    # directly instead of re-resolving by origin URL, which can fail or match the
    # wrong checkout when several share an origin.
    canonical=$(git -C "$canonical_arg" rev-parse --show-toplevel 2>/dev/null) || {
      _ask_err "ask adopt: --canonical is not a git repo: ${canonical_arg}"; return 1
    }
    canonical=$(readlink -f "$canonical")
    canonical_origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
      _ask_err "ask adopt: --canonical repo has no origin remote: ${canonical}"; return 1
    }
    # Guard against adopting a worktree into an unrelated canonical repo.
    if [[ "$canonical_origin" != "$origin" ]]; then
      # A worktree made with 'git clone <canonical-local-path>' has its origin set
      # to that local path, not the shared origin URL -- so it fails this guard and
      # would also be invisible to ask's origin-URL discovery. When the worktree
      # origin resolves to the canonical repo itself, normalize it to the canonical
      # origin URL so all downstream matching works, instead of erroring out.
      local origin_resolved=""
      [[ -e "$origin" ]] && origin_resolved=$(readlink -f "$origin" 2>/dev/null || echo "$origin")
      if [[ -n "$origin_resolved" && "$origin_resolved" == "$canonical" ]]; then
        git -C "$worktree" remote set-url origin "$canonical_origin"
        origin="$canonical_origin"
        _ask_info "ask adopt: normalized worktree origin to ${canonical_origin}"
      else
        _ask_err "ask adopt: worktree origin does not match --canonical origin:"
        _ask_err "ask adopt:   worktree:  ${origin}"
        _ask_err "ask adopt:   canonical: ${canonical_origin} (${canonical})"
        return 1
      fi
    fi
  else
    canonical=$(_ask_sync_target_from_worktree "$worktree") || {
      _ask_err "ask adopt: cannot resolve the canonical local repo for origin ${origin}"
      _ask_err "ask adopt:   set AGENTSTACK_PROJECT_ROOTS to the dir(s) holding your canonical checkouts"
      _ask_err "ask adopt:   or pass --canonical <path> explicitly"
      return 1
    }
    canonical=$(readlink -f "$canonical")
  fi
  [[ "$worktree" != "$canonical" ]] || {
    _ask_err "ask adopt: that path is the canonical repo, not a session worktree"; return 1
  }
  # Agent kind: explicit flag wins; otherwise infer from the worktree path/marker.
  if [[ -z "$agent" ]]; then
    agent=$(_ask_session_agent_kind "$worktree")
    case "$agent" in
      grok|claude) _ask_info "ask adopt: inferred agent: ${agent}" ;;
      *) _ask_err "ask adopt: cannot infer agent for ${worktree} (pass --grok or --claude)"; return 1 ;;
    esac
  fi
  _ask_adopt_write_env "$canonical" "$worktree" "$origin" "$title"
  script_dir="${_ASK_ALIASES_LIB_DIR}/.."
  "${script_dir}/init_agent_session.sh" "--${agent}" "$worktree" || return 1
  _ask_ok "ask adopt: ${agent} worktree ready: ${worktree}"
  if _agent_session_is_linked_worktree "$worktree"; then
    _ask_warn "ask adopt: this is a linked git worktree (shares canonical's repo);"
    _ask_warn "ask adopt:   'ask sync' handoff for linked worktrees is not yet supported --"
    _ask_warn "ask adopt:   land its branch into canonical main manually for now."
  else
    _ask_info "ask adopt: land its commits into canonical with 'ask sync' (run from canonical)"
  fi
}

# ask discover [--adopt] -- from canonical pwd, list agent worktrees for this repo
# (by origin URL) and whether each is adopted (has .agentstack.env). With
# --adopt, adopt any that are not yet ask-aware.
ask_discover() {
  local -a _ask_argv clones=()
  local do_adopt=0 arg canonical origin repo_name clone n_unadopted=0

  if _ask_help_requested "${1:-}"; then
    ask_help_discover
    return 0
  fi
  _as_cli_parse_global_flags _ask_argv "$@" || return 1
  for arg in "${_ask_argv[@]}"; do
    case "$arg" in
      --adopt) do_adopt=1 ;;
      *) _ask_err "ask discover: unexpected argument: ${arg}"; return 1 ;;
    esac
  done

  canonical=$(_ask_resolve_sync_target "") || return 1
  canonical=$(readlink -f "$canonical")
  repo_name=$(basename "$canonical")
  origin=$(git -C "$canonical" remote get-url origin 2>/dev/null) || {
    _ask_err "ask discover: canonical has no origin remote"; return 1
  }

  _ask_info "ask discover: ${repo_name} -- agent worktrees under: ${AGENT_SESSION_CLONE_PARENT}"
  mapfile -t clones < <(agent_session_clones_list "$origin")
  if [[ ${#clones[@]} -eq 0 ]]; then
    _ask_info "ask discover: none found (grok/claude create worktrees under their own roots)"
    return 0
  fi
  for clone in "${clones[@]}"; do
    if [[ -f "${clone}/.agentstack.env" ]]; then
      _ask_info "ask discover:   [adopted]   ${clone}"
    else
      n_unadopted=$((n_unadopted + 1))
      _ask_warn "ask discover:   [unadopted] ${clone}"
      if [[ "$do_adopt" == 1 ]]; then
        # Pass the canonical this discover already resolved, so adoption never
        # re-resolves by origin URL (which could fail or match the wrong checkout).
        ask_adopt --canonical "$canonical" "$clone" \
          || _ask_err "ask discover:   adopt failed for ${clone}"
      fi
    fi
  done
  if [[ "$n_unadopted" -gt 0 && "$do_adopt" != 1 ]]; then
    _ask_info "ask discover: adopt with 'ask adopt <path>' (or rerun: ask discover --adopt)"
  fi
  return 0
}

# ask up trim -- consolidate and prune stale agent session clones for a consumer.
# See docs/ask.md and workflow.md.

_ask_up_trim_load_env() {
  local canonical="$1" env_file="${canonical}/.agentstack.env"
  PROJECT_NAME="$(basename "$canonical")"
  ACTIVE_GUARD_PGREP=""
  AGENTSTACK_CLONE_ARCHIVE_DIR=""
  # Reset all to empty before sourcing so a value from one consumer's env file
  # does not leak to the next consumer in the ask publish loop. The default (on)
  # and legacy fallbacks are applied in _ask_up_trim_autotrim_enabled.
  ASK_PUBLISH_AUTOTRIM=""
  ASK_UP_ALL_AUTOTRIM=""
  # Pre-rename (ass) names, still honored for envs that predate ass -> ask.
  ASS_PUBLISH_AUTOTRIM=""
  ASS_UP_ALL_AUTOTRIM=""
  [[ -f "$env_file" ]] || return 0
  # shellcheck source=/dev/null
  source "$env_file"
  return 0
}

_ask_up_trim_autotrim_enabled() {
  local canonical="$1"
  _ask_up_trim_load_env "$canonical"
  # Prefer ASK_PUBLISH_AUTOTRIM; honor legacy ASK_UP_ALL_AUTOTRIM, then the
  # older pre-rename ASS_PUBLISH_AUTOTRIM / ASS_UP_ALL_AUTOTRIM; default on.
  [[ "${ASK_PUBLISH_AUTOTRIM:-${ASK_UP_ALL_AUTOTRIM:-${ASS_PUBLISH_AUTOTRIM:-${ASS_UP_ALL_AUTOTRIM:-1}}}}" != "0" ]]
}

# Returns: 0 ok to trim; 2 skip (consumer CLI / long-running tool active -- a
# benign skip, NOT a failure); 1 real error (env load failed).
_ask_up_trim_guard() {
  local canonical="$1" name="$2"
  _ask_up_trim_load_env "$canonical" || return 1
  if [[ -n "${ACTIVE_GUARD_PGREP:-}" ]] \
     && pgrep -af "$ACTIVE_GUARD_PGREP" >/dev/null 2>&1; then
    echo "ask up trim: ${name} CLI active (ACTIVE_GUARD_PGREP) -- skipping" >&2
    return 2
  fi
  _ask_guard_active_sessions "$canonical" || return 2
}

_ask_up_trim_clone_mtime() {
  stat -c %Y "$1/.git" 2>/dev/null || stat -c %Y "$1" 2>/dev/null || echo 0
}

_ask_up_trim_clone_dirty() {
  [[ -n "$(git -C "$1" status --porcelain 2>/dev/null)" ]]
}

# True when the clone has commits not yet handed off to canonical (these would be
# lost if the clone were removed). "Landed" means the clone HEAD is an ancestor of
# canonical's main (i.e. reached canonical via ask sync / local-sync). Pushing
# canonical to origin is a separate human step and does NOT gate drop/trim --
# work already in canonical is durable even before git push.
_ask_up_trim_clone_unlanded() {
  local clone="$1" canonical="$2" head
  head=$(git -C "$clone" rev-parse HEAD 2>/dev/null) || return 1
  ! git -C "$canonical" merge-base --is-ancestor "$head" main 2>/dev/null
}

_ask_up_trim_harness() {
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

_ask_up_trim_resolve_archive_dir() {
  local canonical="$1" override="$2" name
  _ask_up_trim_load_env "$canonical"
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

_ask_up_trim_rollover() {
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

  patch=$(mktemp "${TMPDIR:-/tmp}/ask-up-trim-patch.XXXXXX")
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
_ask_up_trim_build_kept_set() {
  local keep_latest="$1" invoked_from="$2"
  shift 2
  local -a all_clones_list=("$@")
  local -a kept=() sorted=()
  local clone mtime best_mtime=0 rollover_target="" t

  mapfile -t sorted < <(
    for clone in "${all_clones_list[@]}"; do
      printf '%s %s\n' "$(_ask_up_trim_clone_mtime "$clone")" "$clone"
    done | sort -rn -k1,1 | awk '{print $2}'
  )

  t=0
  for clone in "${sorted[@]}"; do
    [[ "$t" -ge "$keep_latest" ]] && break
    _ask_up_trim_kept_contains "$clone" "${kept[@]}" || kept+=("$clone")
    t=$((t + 1))
  done

  if [[ -n "$invoked_from" ]] \
     && ! _ask_up_trim_kept_contains "$invoked_from" "${kept[@]}"; then
    kept+=("$invoked_from")
  fi

  for clone in "${kept[@]}"; do
    mtime=$(_ask_up_trim_clone_mtime "$clone")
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

_ask_up_trim_archive_clone() {
  local clone="$1" archive_dir="$2" dry_run="$3"
  local parent base harness shortsha datestamp dest tarball detail

  clone=$(readlink -f "$clone")
  parent=$(dirname "$clone")
  base=$(basename "$clone")
  [[ -d "${clone}/.git" ]] || {
    echo "ask up trim:   ERROR ${clone} has no .git directory -- refusing" >&2
    return 1
  }

  if detail=$(_ask_clone_active_agent_session_detail "$clone"); then
    echo "ask up trim:   ERROR active agent session on ${clone}" >&2
    while IFS= read -r line; do
      [[ -n "$line" ]] && echo "ask up trim:     ${line}" >&2
    done <<<"$detail"
    return 1
  fi

  harness=$(_ask_up_trim_harness "$clone")
  shortsha=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo unknown)
  datestamp=$(date +%Y%m%d)
  dest="${archive_dir}/${harness}-${base}-${shortsha}-${datestamp}.tar.gz"

  if [[ "$dry_run" == 1 ]]; then
    echo "ask up trim:   [dry-run] prune ${clone} -> ${dest}"
    echo "ask up trim:   [dry-run] rm -rf ${clone}"
    return 0
  fi

  mkdir -p "$archive_dir"
  tarball="$dest"
  if ! tar czf "$tarball" -C "$parent" "$base"; then
    echo "ask up trim:   ERROR archiving ${clone}" >&2
    return 1
  fi
  if ! tar tzf "$tarball" >/dev/null 2>&1; then
    echo "ask up trim:   ERROR verifying ${tarball} -- source left in place" >&2
    rm -f "$tarball"
    return 1
  fi
  # HARD RULE (docs/workflow.md): session clones may only be removed after verified archive.
  [[ -f "$tarball" ]] || {
    echo "ask up trim:   ERROR missing archive ${tarball} -- refusing rm" >&2
    return 1
  }
  rm -rf "$clone"
  echo "ask up trim:   pruned ${clone} -> ${tarball}"
  return 0
}

_ask_up_trim_resolve_invoked_from() {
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
  if [[ "$(_ask_sync_target_from_worktree "$here" 2>/dev/null || true)" == "$(readlink -f "$canonical")" ]]; then
    printf '%s\n' "$here"
  fi
}

_ask_up_trim_kept_contains() {
  local needle="$1" k
  shift
  for k in "$@"; do
    [[ "$k" == "$needle" ]] && return 0
  done
  return 1
}

_ask_up_trim_one() {
  local name="$1" dry_run="$2" yes="$3" no_rollover="$4" keep_latest="$5" archive_override="$6"
  local canonical archive_dir invoked_from rollover_target detail
  local -a all_clones_list=() kept=() to_archive=() kept_lines=()
  local clone mtime dirty unlanded archived=0 rolled=0 kept_unlanded=0 kept_dirty=0
  local kept_current=0 files conflicts subjects line reason pwd_here head markers
  local tarball_dest harness shortsha datestamp base

  canonical=$(_ask_sync_root "$name") || {
    echo "ask up trim: no canonical local repo for: ${name}" >&2
    return 1
  }
  canonical=$(readlink -f "$canonical")

  _ask_up_trim_guard "$canonical" "$name" || return $?

  archive_dir=$(_ask_up_trim_resolve_archive_dir "$canonical" "$archive_override")
  invoked_from=$(_ask_up_trim_resolve_invoked_from "$canonical" || true)

  while IFS= read -r clone; do
    [[ -n "$clone" ]] || continue
    all_clones_list+=("$(readlink -f "$clone")")
  done < <(_ask_session_clones_for_consumer "$name")

  if [[ "${#all_clones_list[@]}" -eq 0 ]]; then
    echo "ask up trim: ${name} -- no session clones found"
    return 0
  fi

  mapfile -t kept_lines < <(_ask_up_trim_build_kept_set "$keep_latest" "$invoked_from" \
    "${all_clones_list[@]}")
  rollover_target="${kept_lines[0]:-}"
  kept=()
  if [[ ${#kept_lines[@]} -gt 1 ]]; then
    kept=("${kept_lines[@]:1}")
  fi

  to_archive=()
  for clone in "${all_clones_list[@]}"; do
    _ask_up_trim_kept_contains "$clone" "${kept[@]}" && continue
    to_archive+=("$clone")
  done
  mapfile -t to_archive < <(
    for clone in "${to_archive[@]}"; do
      printf '%s %s\n' "$(_ask_up_trim_clone_mtime "$clone")" "$clone"
    done | sort -n -k1,1 | awk '{print $2}'
  )

  git -C "$canonical" fetch -q origin 2>/dev/null || true

  pwd_here=$(readlink -f "$(pwd)" 2>/dev/null || pwd)
  echo "ask up trim: pwd: ${pwd_here}"
  echo "ask up trim: canonical (${name}): ${canonical}"
  if [[ "$pwd_here" == "$canonical" ]]; then
    echo "ask up trim: pwd is canonical (expected)"
  elif [[ -n "$invoked_from" ]]; then
    echo "ask up trim: pwd session clone: ${invoked_from}"
  fi
  echo "ask up trim: rollover target: newest mtime in kept set"
  echo "ask up trim: session clones (${#all_clones_list[@]}):"
  for clone in "${all_clones_list[@]}"; do
    head=$(git -C "$clone" log -1 --oneline main 2>/dev/null || echo "(no commits)")
    markers=""
    _ask_up_trim_clone_dirty "$clone" && markers="${markers} dirty"
    _ask_up_trim_clone_unlanded "$clone" "$canonical" && markers="${markers} unlanded"
    printf 'ask up trim:   %s\n' "$clone"
    printf 'ask up trim:     HEAD %s  behind canonical: %s commit(s)%s\n' \
      "$head" "$(_ask_clone_behind_canonical "$clone" "$canonical")" "$markers"
  done
  echo "ask up trim: plan (keep-latest=${keep_latest}):"
  for clone in "${all_clones_list[@]}"; do
    if _ask_up_trim_clone_unlanded "$clone" "$canonical"; then
      printf 'ask up trim:   keep (unlanded): %s\n' "$clone"
      continue
    fi
    if _ask_up_trim_kept_contains "$clone" "${kept[@]}"; then
      reason="keep-latest (mtime)"
      [[ "$clone" == "$rollover_target" ]] && reason="rollover target (newest mtime)"
      [[ -n "$invoked_from" && "$clone" == "$invoked_from" ]] && reason="current (pwd)"
      printf 'ask up trim:   keep (%s): %s\n' "$reason" "$clone"
      continue
    fi
    if detail=$(_ask_clone_active_agent_session_detail "$clone"); then
      printf 'ask up trim:   keep (active agent session): %s\n' "$clone"
      while IFS= read -r line; do
        [[ -n "$line" ]] && printf 'ask up trim:     %s\n' "$line"
      done <<<"$detail"
      continue
    fi
    harness=$(_ask_up_trim_harness "$clone")
    shortsha=$(git -C "$clone" rev-parse --short HEAD 2>/dev/null || echo unknown)
    datestamp=$(date +%Y%m%d)
    base=$(basename "$clone")
    tarball_dest="${archive_dir}/${harness}-${base}-${shortsha}-${datestamp}.tar.gz"
    if [[ "$dry_run" == 1 ]]; then
      printf 'ask up trim:   prune (dry-run): %s -> %s\n' "$clone" "$tarball_dest"
    else
      printf 'ask up trim:   prune: %s -> %s\n' "$clone" "$tarball_dest"
    fi
  done
  printf 'ask up trim:   rollover target: %s\n' "$rollover_target"

  if [[ "$dry_run" == 1 ]]; then
    echo "ask up trim: dry-run -- not consolidated or pruned (re-run without --dry-run to confirm)"
  elif [[ "$yes" != 1 ]]; then
    read -r -p "ask up trim: consolidate and prune ${#to_archive[@]} session clone(s) for ${name}? [y/N] " line
    [[ "$line" == [yY] || "$line" == [yY][eE][sS] ]] || {
      echo "ask up trim: aborted (not consolidated or pruned)"
      return 1
    }
  fi

  for clone in "${to_archive[@]}"; do
    dirty=0
    unlanded=0
    _ask_up_trim_clone_dirty "$clone" && dirty=1
    _ask_up_trim_clone_unlanded "$clone" "$canonical" && unlanded=1

    if [[ "$unlanded" == 1 ]]; then
      subjects=$(git -C "$clone" log --oneline origin/main..HEAD 2>/dev/null | head -5)
      echo "ask up trim:   kept (unlanded): ${clone}"
      [[ -n "$subjects" ]] && echo "ask up trim:     ${subjects}"
      kept_unlanded=$((kept_unlanded + 1))
      continue
    fi

    if detail=$(_ask_clone_active_agent_session_detail "$clone"); then
      echo "ask up trim:   kept (active agent session): ${clone}"
      while IFS= read -r line; do
        [[ -n "$line" ]] && echo "ask up trim:     ${line}"
      done <<<"$detail"
      continue
    fi

    if [[ "$dirty" == 1 ]]; then
      if [[ "$no_rollover" == 1 ]]; then
        echo "ask up trim:   kept (dirty, --no-rollover): ${clone}"
        kept_dirty=$((kept_dirty + 1))
        continue
      fi
      if [[ "$dry_run" == 1 ]]; then
        echo "ask up trim:   [dry-run] would roll over dirty: ${clone} -> ${rollover_target}"
      else
        read -r files conflicts < <(_ask_up_trim_rollover "$clone" "$rollover_target")
        if [[ "$conflicts" == 1 ]]; then
          echo "ask up trim:   rolled over: ${clone} (${files} file(s); conflicts left for agent)"
        else
          echo "ask up trim:   rolled over: ${clone} (${files} file(s))"
        fi
        rolled=$((rolled + 1))
      fi
    fi

    if _ask_up_trim_archive_clone "$clone" "$archive_dir" "$dry_run"; then
      archived=$((archived + 1))
    else
      return 1
    fi
  done

  if [[ -n "$invoked_from" ]] && _ask_up_trim_kept_contains "$invoked_from" "${kept[@]}"; then
    kept_current=1
  fi

  if [[ "$dry_run" == 1 ]]; then
    echo "ask up trim: ${name} -- dry-run: ${archived} would archive, ${rolled} would roll over -> $(basename "${rollover_target:-none}"), ${kept_unlanded} kept (unlanded), ${kept_dirty} kept (dirty), ${kept_current} kept (current)"
  else
    echo "ask up trim: ${name} -- ${archived} archived, ${rolled} rolled over -> $(basename "${rollover_target:-none}"), ${kept_unlanded} kept (unlanded), ${kept_dirty} kept (dirty), ${kept_current} kept (current)"
    echo "ask up trim: done -- archives in ${archive_dir}"
  fi
  return 0
}

ask_up_trim() {
  local repo="" all=0 dry_run=0 yes=0 no_rollover=0 keep_latest=1 archive_dir=""
  local name host failed=0 ok=0

  if _ask_help_requested "${1:-}"; then
    ask_help_up_trim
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
          echo "ask up trim: --keep-latest requires a number" >&2
          return 1
        }
        ;;
      --archive-dir)
        shift
        archive_dir="${1:-}"
        [[ -n "$archive_dir" ]] || {
          echo "ask up trim: --archive-dir requires a path" >&2
          return 1
        }
        ;;
      -*)
        echo "ask up trim: unknown option: $1 (try: ask up trim help)" >&2
        return 1
        ;;
      *)
        if [[ -n "$repo" ]]; then
          echo "ask up trim: unexpected argument: $1" >&2
          return 1
        fi
        repo="$1"
        ;;
    esac
    shift
  done

  if [[ "$all" == 1 ]]; then
    local rc skipped=0
    while IFS= read -r host; do
      [[ -n "$host" ]] || continue
      name=$(basename "$host")
      _ask_up_trim_one "$name" "$dry_run" "$yes" "$no_rollover" "$keep_latest" "$archive_dir"
      rc=$?
      if [[ "$rc" -eq 0 ]]; then
        ok=$((ok + 1))
      elif [[ "$rc" -eq 2 ]]; then
        skipped=$((skipped + 1))
      else
        failed=$((failed + 1))
      fi
    done < <(_ask_publish_consumer_roots | sort -u)
    echo "ask up trim: done -- ${ok} ok, ${skipped} skipped (active), ${failed} failed"
    [[ "$failed" -eq 0 ]]
    return $?
  fi

  if [[ -z "$repo" ]]; then
    repo=$(_ask_resolve_sync_target "" 2>/dev/null | xargs basename 2>/dev/null) || {
      echo "ask up trim: not in a git repo (try: ask up trim <name>)" >&2
      return 1
    }
  fi

  _ask_up_trim_one "$repo" "$dry_run" "$yes" "$no_rollover" "$keep_latest" "$archive_dir"
}

# Run only from agentstack canonical local repo; ask up template, refresh consumers.
_ask_publish_assert_here() {
  local here sync_root

  _ask_guard_human_only "ask publish" || return 1

  here=$(git rev-parse --show-toplevel 2>/dev/null) || {
    echo "ask publish: not in a git repo" >&2
    return 1
  }
  here=$(readlink -f "$here")

  sync_root=$(_ask_sync_root agentstack) || {
    echo "ask publish: agentstack canonical local repo not found" >&2
    return 1
  }

  if [[ "$here" != "$sync_root" ]]; then
    echo "ask publish: run only from agentstack canonical local repo: ${sync_root}" >&2
    return 1
  fi
}

_ask_publish_consumer_roots() {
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
# flight). ask_publish defers a consumer's auto-bump while any of its clones is
# busy, so committing + pushing the bump cannot diverge the clone (its next ask
# would otherwise be a non-fast-forward and clobber the agent mid-work).

# Echo in-flight session clones for a consumer, one per line: "<clone><TAB><reason>".
# In-flight = uncommitted changes, or commits ahead of local-sync/main. An
# in-flight clone would turn into a non-fast-forward on its next ask if canonical
# advanced, so ask_publish does not auto-commit a consumer's bump while any of its
# clones is in-flight -- it drops a watch file instead (see _ask_publish_flag_clone).
_ask_publish_busy_sessions() {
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
  done < <(_ask_session_clones_for_consumer "$name")

  # This function communicates via stdout only; under `set -e`, a plain
  # `busy=$(_ask_publish_busy_sessions ...)` assignment (unlike `local x=$(...)`,
  # which bash masks) propagates a nonzero exit here straight into the caller
  # killing the whole ask.sh process. The last loop iteration's `[[ ... ]] &&`
  # exits 1 whenever that clone isn't busy, so make success explicit.
  return 0
}

# Drop a gitignored watch file in a session clone telling its agent to pull the
# pending .agentstack bump into the clone before its next commit. The file
# lives at the clone root and is excluded via .git/info/exclude, so it never
# shows in git status, is never committed, and survives reset --hard + clean -fd.
_ask_publish_flag_clone() {
  local clone="$1" sha="$2"
  local exclude="${clone}/.git/info/exclude"
  local flag="${clone}/.agentstack-bump"

  mkdir -p "${clone}/.git/info"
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

Written by ask publish at $(date -Is).
EOF
}

ask_publish()
{
  if _ask_help_requested "${1:-}"; then
    ask_help_publish
    return 0
  fi

  if [[ -n "${1:-}" ]]; then
    _ask_err "ask publish takes no arguments (try: ask publish help)"
    return 1
  fi

  _ask_publish_assert_here || return 1

  # Adopt any agent-created worktrees for this repo first, so their work is
  # ask-aware and picked up by the ask up handoff below. Best-effort: a discovery
  # hiccup must not block publishing.
  _ask_info "publish: adopting any unadopted agent worktrees (ask discover --adopt)"
  ask_discover --adopt \
    || _ask_warn "publish: ask discover --adopt reported an error; continuing"

  ask_up --sync || return 1

  # Authoritative bump target = agentstack canonical HEAD (just pushed by
  # ask up). The in-flight branch must advertise this, not the consumer's stale
  # (and possibly dirty) submodule working-tree HEAD.
  local as_sha
  as_sha=$(git rev-parse --short HEAD) || return 1

  local host name busy iclone ireason sub_sha clone n_flag old_sha new_sha trim_rc
  local bumped=0 flagged=0 current=0 failed=0 needs_agent=0 trim_skipped=0
  while IFS= read -r host; do
    [[ -n "$host" ]] || continue
    name=$(basename "$host")
    _ask_info "${name}"

    busy=$(_ask_publish_busy_sessions "$name")
    if [[ -n "$busy" ]]; then
      sub_sha="$as_sha"
      n_flag=0
      while IFS= read -r clone; do
        [[ -n "$clone" ]] || continue
        _ask_publish_flag_clone "$clone" "$sub_sha"
        n_flag=$((n_flag + 1))
      done < <(_ask_session_clones_for_consumer "$name")
      _ask_info "  in-flight session(s); flagged ${n_flag} clone(s) for bump -> ${sub_sha}"
      _ask_info "  (rides along on the next agent commit/ask)"
      while IFS=$'\t' read -r iclone ireason; do
        [[ -n "$iclone" ]] && _ask_info "    in-flight: ${iclone} (${ireason})"
      done <<< "$busy"
      flagged=$((flagged + 1))
    else
      old_sha=$(git -C "${host}/.agentstack" rev-parse HEAD 2>/dev/null)
      _ask_info "  submodule update --remote .agentstack"
      if ! git -C "$host" submodule update --init --recursive --remote .agentstack; then
        _ask_err "  submodule update failed"
        failed=$((failed + 1))
      elif [[ -z "$(git -C "$host" status --porcelain -- .agentstack 2>/dev/null)" ]]; then
        _ask_ok "  already current"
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
          _ask_warn "  delta ${old_sha:0:7}..${new_sha:0:7} carries CONSUMER-ACTION(s); NOT auto-bumped"
          _ask_warn "  start an agent session so it reads the delta and reconciles"
          needs_agent=$((needs_agent + 1))
        else
          sub_sha=$(git -C "${host}/.agentstack" rev-parse --short HEAD 2>/dev/null)
          _ask_info "  committing bump to ${sub_sha} (action-free delta)"
          if ! git -C "$host" commit -m "Bump .agentstack to ${sub_sha}" -- .agentstack; then
            _ask_err "  commit of bump failed"
            failed=$((failed + 1))
          elif ! _ask_require_ssh_remote "$host"; then
            failed=$((failed + 1))
          elif ! git -C "$host" push origin main; then
            _ask_warn "  committed bump but origin push failed"
            failed=$((failed + 1))
          else
            _ask_ok "  bumped -> ${sub_sha} and pushed"
            bumped=$((bumped + 1))
          fi
        fi
      fi
    fi

    if _ask_up_trim_autotrim_enabled "$host"; then
      ask_up_trim "$name" --yes
      trim_rc=$?
      if [[ "$trim_rc" -eq 0 ]]; then
        _ask_info "  consolidated and pruned"
      elif [[ "$trim_rc" -eq 2 ]]; then
        _ask_warn "  trim skipped (consumer CLI/session active)"
        trim_skipped=$((trim_skipped + 1))
      else
        _ask_err "  trim failed (logged; continuing)"
        failed=$((failed + 1))
      fi
    else
      _ask_info "  autotrim disabled (ASK_PUBLISH_AUTOTRIM=0)"
    fi
  done < <(_ask_publish_consumer_roots | sort -u)

  local summary="done -- ${bumped} bumped, ${current} already current, ${flagged} flagged (in-flight), ${needs_agent} need agent (actions), ${trim_skipped} trim-skipped, ${failed} failed"
  if [[ "$failed" -eq 0 ]]; then
    _ask_ok "publish: ${summary}"
  else
    _ask_warn "publish: ${summary}"
  fi
  [[ "$failed" -eq 0 ]]
}
