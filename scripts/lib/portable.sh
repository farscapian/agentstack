#!/usr/bin/env bash
# portable.sh -- cross-platform (GNU/Linux vs BSD/macOS) shell helpers plus the
# bash>=4.3 interpreter resolver. Sourced first by the other lib files.
#
# IMPORTANT: everything in this file MUST be bash 3.2 safe (no mapfile, no
# ${var,,}, no declare -A, no local -n). It runs under the system bash on macOS
# to decide whether to re-exec into a newer bash, so it cannot itself use the
# features that require one.
#
# Sourced, not executed. Double-source guarded.

[ -n "${_ASS_PORTABLE_SOURCED:-}" ] && return 0
_ASS_PORTABLE_SOURCED=1

# --- bash >= 4.3 resolver / enforcer ----------------------------------------
# ass uses bash 4.3+ features (mapfile, ${var,,}, declare -A, local -n namerefs)
# that the macOS system bash (3.2) lacks. These helpers find and enforce a new
# enough interpreter. They MUST stay 3.2 safe (they run under the old shell).

# True if $1 is an executable bash reporting version >= 4.3.
_ass_bash_ok() {
  [ -x "$1" ] || return 1
  local v
  v=$("$1" -c 'printf "%s.%s" "${BASH_VERSINFO[0]}" "${BASH_VERSINFO[1]}"' 2>/dev/null) || return 1
  case "$v" in
    4.[3-9] | 4.[1-9][0-9] | [5-9].* | [1-9][0-9].*) return 0 ;;
    *) return 1 ;;
  esac
}

# Echo the path to a bash >= 4.3, or return non-zero if none is found. Order:
# $AGENTSTARTSTACK_BASH, bash on PATH, then common Homebrew locations
# (overridable via ASS_BASH_CANDIDATES, colon-separated, mainly for tests).
_ass_resolve_bash() {
  local cand candidates
  if [ -n "${AGENTSTARTSTACK_BASH:-}" ] && _ass_bash_ok "${AGENTSTARTSTACK_BASH}"; then
    printf '%s\n' "${AGENTSTARTSTACK_BASH}"
    return 0
  fi
  cand=$(command -v bash 2>/dev/null) \
    && _ass_bash_ok "$cand" \
    && { printf '%s\n' "$cand"; return 0; }
  candidates="${ASS_BASH_CANDIDATES-/opt/homebrew/bin/bash:/usr/local/bin/bash}"
  local IFS=:
  for cand in $candidates; do
    [ -n "$cand" ] || continue
    _ass_bash_ok "$cand" && { printf '%s\n' "$cand"; return 0; }
  done
  return 1
}

# Print an actionable error to stderr when no bash >= 4.3 is available.
_ass_die_no_bash4() {
  {
    printf 'ass: requires bash >= 4.3 (this shell is %s).\n' "${BASH_VERSION:-unknown}"
    printf '     macOS ships an old bash; install a modern one:\n'
    printf '         brew install bash\n'
    printf '     then re-run:  ./setup.sh\n'
    printf '     or point ass at one:  export AGENTSTARTSTACK_BASH=/path/to/bash\n'
  } >&2
}

# Entry-point guard: if the running shell is older than 4.3, re-exec the script
# under a resolved bash >= 4.3; die with guidance if none exists. Call FIRST in
# each entry point, before any bash-4 syntax: _ass_require_bash43 "$0" "$@".
_ass_require_bash43() {
  if [ "${BASH_VERSINFO:-0}" -ge 5 ]; then return 0; fi
  if [ "${BASH_VERSINFO:-0}" -eq 4 ] && [ "${BASH_VERSINFO[1]:-0}" -ge 3 ]; then return 0; fi
  local resolved
  resolved=$(_ass_resolve_bash) || { _ass_die_no_bash4; exit 1; }
  exec "$resolved" "$@"
}

# --- config-driven derivation helpers ---------------------------------------
# Derive "owner/repo" from a GitHub remote URL (scp, https, or ssh:// form),
# stripping any trailing .git. Returns non-zero for a non-GitHub or empty URL so
# callers can fall back to a default. $1 = remote URL.
_ass_owner_repo_from_url() {
  local url="$1" rest
  case "$url" in
    *github.com[:/]*)
      rest="${url#*github.com}"
      rest="${rest#[:/]}"
      rest="${rest%.git}"
      [ -n "$rest" ] && { printf '%s\n' "$rest"; return 0; }
      ;;
  esac
  return 1
}

# Read a KEY=value from a .agentstartstack.env file without sourcing it (avoids
# pulling in unrelated vars). Strips a trailing '# comment' and trims surrounding
# whitespace, but preserves internal spaces (ACTIVE_GUARD_PGREP can be a pgrep
# pattern like 'wrtstack (build|flash)'). $1 = file, $2 = key. Non-zero if absent.
_ass_env_value_from() {
  local file="$1" key="$2" line
  [ -f "$file" ] || return 1
  line=$(grep -E "^[[:space:]]*${key}=" "$file" 2>/dev/null | tail -1) || return 1
  [ -n "$line" ] || return 1
  line="${line#*=}"
  line="${line%%#*}"
  # Trim leading then trailing whitespace (keep internal).
  line="${line#"${line%%[![:space:]]*}"}"
  line="${line%"${line##*[![:space:]]}"}"
  printf '%s\n' "$line"
}

# --- shell-aware rc file targets --------------------------------------------
# Where the managed ass() block is written for a given login shell. zsh sources
# ~/.zshrc directly, so the block lives there; bash (and unknown shells, which
# default to the bash arrangement) put it in ~/.bash_aliases. $1 = shell basename.
_ass_rc_block_file() {
  case "$1" in
    zsh) printf '%s\n' "${HOME}/.zshrc" ;;
    *) printf '%s\n' "${HOME}/.bash_aliases" ;;
  esac
}

# What the user sources to (re)load the block. Equals the block file for zsh; for
# bash it is ~/.bashrc, which sources ~/.bash_aliases. $1 = shell basename.
# When block_file != reload_file the installer must add a sourcing line.
_ass_rc_reload_file() {
  case "$1" in
    zsh) printf '%s\n' "${HOME}/.zshrc" ;;
    *) printf '%s\n' "${HOME}/.bashrc" ;;
  esac
}

# mtime of a path in epoch seconds. GNU `stat -c %Y` first, BSD `stat -f %m`
# fallback, 0 when the path is missing/unreadable. Always exits 0 so callers can
# use the value directly (matches the old inline `... || echo 0` behavior).
_ass_mtime() {
  stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0
}

# Working directory of a live pid. Linux procfs first, macOS `lsof` fallback.
# Echoes the path and returns 0 on success; returns 1 (no output) for a dead
# pid or when neither method resolves a directory.
_ass_pid_cwd() {
  local pid="$1" cwd
  cwd="$(readlink -f "/proc/${pid}/cwd" 2>/dev/null)"
  if [ -n "$cwd" ]; then
    printf '%s\n' "$cwd"
    return 0
  fi
  cwd="$(lsof -a -p "$pid" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | head -1)"
  if [ -n "$cwd" ]; then
    printf '%s\n' "$cwd"
    return 0
  fi
  return 1
}

# Format an epoch timestamp. GNU `date -d @ts` first, BSD `date -r ts` fallback,
# and a legible last resort. $1=epoch, $2=strftime format (default Y-m-d H:M).
_ass_epoch_fmt() {
  local ts="$1" fmt="${2:-%Y-%m-%d %H:%M}"
  date -d "@${ts}" "+${fmt}" 2>/dev/null \
    || date -r "${ts}" "+${fmt}" 2>/dev/null \
    || echo "epoch ${ts}"
}

# In-place file edit without GNU `sed -i` (BSD `sed -i` needs a backup-suffix
# arg and would misread the sed expression as one). Writes through a temp file
# and cats it back, preserving the original file's inode and permissions.
# $1=sed expression, $2=file. Returns sed's exit status.
_ass_sed_inplace() {
  local expr="$1" file="$2" tmp rc
  tmp="$(mktemp "${TMPDIR:-/tmp}/ass-sed.XXXXXX")" || return 1
  if sed "$expr" "$file" > "$tmp"; then
    cat "$tmp" > "$file"
    rc=0
  else
    rc=$?
  fi
  rm -f "$tmp"
  return "$rc"
}
