#!/usr/bin/env bats
# Tests for scripts/lib/portable.sh -- the cross-platform (GNU/BSD) helpers.
# ASCII-only.

load helpers/setup_common

setup() {
  common_setup
  source "${LIB_DIR}/portable.sh"
}

# --- _ass_mtime -------------------------------------------------------------

@test "_ass_mtime returns the file mtime in epoch seconds" {
  local f="${SCRATCH}/f"
  : > "$f"
  # touch to a known time: 2020-01-02 03:04:05 local. Both GNU and BSD touch
  # accept the [[CC]YY]MMDDhhmm[.ss] form.
  touch -t 202001020304.05 "$f"
  run _ass_mtime "$f"
  [ "$status" -eq 0 ]
  # Epoch for that local time varies by TZ, so just assert it is a plausible
  # 10-digit epoch in the 2020 range, not 0.
  [[ "$output" =~ ^1[0-9]{9}$ ]]
}

@test "_ass_mtime echoes 0 for a missing path" {
  run _ass_mtime "${SCRATCH}/does-not-exist"
  [ "$status" -eq 0 ]
  [ "$output" = "0" ]
}

@test "_ass_mtime works when only BSD stat is available (GNU stat shadowed to fail)" {
  local stubdir; stubdir="$(make_stub_dir)"
  # Shadow `stat` with a wrapper that rejects the GNU -c form but delegates the
  # BSD -f form to the real stat, proving the fallback path.
  cat > "${stubdir}/stat" <<'EOF'
#!/bin/sh
if [ "$1" = "-c" ]; then exit 1; fi
exec /usr/bin/stat "$@"
EOF
  chmod +x "${stubdir}/stat"
  local f="${SCRATCH}/f"; : > "$f"; touch -t 202001020304.05 "$f"
  PATH="${stubdir}:${PATH}" run _ass_mtime "$f"
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^1[0-9]{9}$ ]]
}

# --- _ass_epoch_fmt ---------------------------------------------------------

@test "_ass_epoch_fmt formats an epoch with the default format" {
  # 1577934245 = 2020-01-02 03:04:05 UTC. Force UTC for a deterministic string.
  TZ=UTC run _ass_epoch_fmt 1577934245
  [ "$status" -eq 0 ]
  [ "$output" = "2020-01-02 03:04" ]
}

@test "_ass_epoch_fmt honors a custom strftime format" {
  TZ=UTC run _ass_epoch_fmt 1577934245 '%Y'
  [ "$status" -eq 0 ]
  [ "$output" = "2020" ]
}

@test "_ass_epoch_fmt falls back to BSD date -r when GNU date -d is unavailable" {
  local stubdir; stubdir="$(make_stub_dir)"
  # Shadow `date` to reject the GNU -d form but delegate -r to real date.
  cat > "${stubdir}/date" <<'EOF'
#!/bin/sh
if [ "$1" = "-d" ]; then exit 1; fi
exec /bin/date "$@"
EOF
  chmod +x "${stubdir}/date"
  PATH="${stubdir}:${PATH}" TZ=UTC run _ass_epoch_fmt 1577934245 '%Y-%m-%d'
  [ "$status" -eq 0 ]
  [ "$output" = "2020-01-02" ]
}

# --- _ass_sed_inplace -------------------------------------------------------

@test "_ass_sed_inplace edits a file in place without a backup suffix" {
  local f="${SCRATCH}/env"
  printf 'KEY=old\nOTHER=keep\n' > "$f"
  run _ass_sed_inplace 's|^KEY=.*|KEY=new|' "$f"
  [ "$status" -eq 0 ]
  run cat "$f"
  [ "${lines[0]}" = "KEY=new" ]
  [ "${lines[1]}" = "OTHER=keep" ]
  # No BSD-style backup file left behind.
  [ ! -e "${f}''" ]
  [ ! -e "${f}.bak" ]
}

@test "_ass_sed_inplace preserves file permissions" {
  local f="${SCRATCH}/perm"
  printf 'a\n' > "$f"
  chmod 640 "$f"
  _ass_sed_inplace 's|a|b|' "$f"
  # Portable perm read via the helper's own platform handling is overkill here;
  # use ls to compare the mode string.
  run stat -f '%Lp' "$f"
  [ "$output" = "640" ]
}

# --- _ass_pid_cwd -----------------------------------------------------------

@test "_ass_pid_cwd resolves the working directory of a live pid" {
  local d="${SCRATCH}/livedir"
  mkdir -p "$d"
  ( cd "$d" && exec sleep 30 ) &
  local pid=$!
  # Give the child a moment to exec into the target dir.
  sleep 0.3
  run _ass_pid_cwd "$pid"
  kill "$pid" 2>/dev/null || true
  [ "$status" -eq 0 ]
  # Resolve symlinks on the expected side too (macOS /var -> /private/var).
  local want; want="$(cd "$d" && pwd -P)"
  [ "$(cd "$output" && pwd -P)" = "$want" ]
}

@test "_ass_pid_cwd returns non-zero for a dead pid" {
  run _ass_pid_cwd 999999
  [ "$status" -ne 0 ]
}
