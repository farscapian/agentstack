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
