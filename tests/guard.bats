#!/usr/bin/env bats
# Integration tests for the config-driven active-session guard in ass-aliases.sh.
# ASCII-only.

load helpers/setup_common

setup() {
  common_setup
  # shellcheck source=/dev/null
  source "${LIB_DIR}/ass-aliases.sh"
}

# A stub `pgrep` on PATH that always exits with $1 (0 = "match/running").
_stub_pgrep() {
  local d; d="$(make_stub_dir)"
  printf '#!/bin/sh\nexit %s\n' "$1" > "${d}/pgrep"
  chmod +x "${d}/pgrep"
  printf '%s\n' "$d"
}

@test "config guard blocks when ACTIVE_GUARD_PGREP matches a running process" {
  local proj="${SCRATCH}/proj"; mkdir -p "$proj"
  printf 'ACTIVE_GUARD_PGREP=myproc\n' > "${proj}/.agentstartstack.env"
  local sd; sd="$(_stub_pgrep 0)"
  PATH="${sd}:${PATH}" run _ass_guard_active_sessions "$proj"
  [ "$status" -eq 1 ]
  [[ "$output" == *ACTIVE_GUARD_PGREP* ]]
}

@test "config guard allows when the guarded process is not running" {
  local proj="${SCRATCH}/proj"; mkdir -p "$proj"
  printf 'ACTIVE_GUARD_PGREP=myproc\n' > "${proj}/.agentstartstack.env"
  local sd; sd="$(_stub_pgrep 1)"
  PATH="${sd}:${PATH}" run _ass_guard_active_sessions "$proj"
  [ "$status" -eq 0 ]
}

@test "no ACTIVE_GUARD_PGREP and a non-special repo name is allowed" {
  local proj="${SCRATCH}/plainrepo"; mkdir -p "$proj"
  local sd; sd="$(_stub_pgrep 0)"
  PATH="${sd}:${PATH}" run _ass_guard_active_sessions "$proj"
  [ "$status" -eq 0 ]
}

@test "hardcoded fallback still fires for a known project name" {
  local proj="${SCRATCH}/iotstack"; mkdir -p "$proj"   # no env file -> config path skipped
  local sd; sd="$(_stub_pgrep 0)"
  PATH="${sd}:${PATH}" run _ass_guard_active_sessions "$proj"
  [ "$status" -eq 1 ]
  [[ "$output" == *iotstack* ]]
}
