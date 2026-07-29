#!/usr/bin/env bats
# Tests for the config-driven pure helpers in scripts/lib/portable.sh:
# owner/repo derivation and .agentstartstack.env value reading.
# ASCII-only.

load helpers/setup_common

setup() {
  common_setup
  source "${LIB_DIR}/portable.sh"
}

# --- _ass_owner_repo_from_url -----------------------------------------------

@test "parses an scp-style GitHub URL" {
  run _ass_owner_repo_from_url "git@github.com:farscapian/agentstartstack.git"
  [ "$status" -eq 0 ]
  [ "$output" = "farscapian/agentstartstack" ]
}

@test "parses an https GitHub URL with .git" {
  run _ass_owner_repo_from_url "https://github.com/octocat/Hello-World.git"
  [ "$status" -eq 0 ]
  [ "$output" = "octocat/Hello-World" ]
}

@test "parses an https GitHub URL without .git" {
  run _ass_owner_repo_from_url "https://github.com/octocat/Hello-World"
  [ "$status" -eq 0 ]
  [ "$output" = "octocat/Hello-World" ]
}

@test "parses an ssh:// GitHub URL" {
  run _ass_owner_repo_from_url "ssh://git@github.com/me/proj.git"
  [ "$status" -eq 0 ]
  [ "$output" = "me/proj" ]
}

@test "returns non-zero for a non-GitHub URL" {
  run _ass_owner_repo_from_url "git@gitlab.com:me/proj.git"
  [ "$status" -ne 0 ]
}

@test "returns non-zero for an empty URL" {
  run _ass_owner_repo_from_url ""
  [ "$status" -ne 0 ]
}

# --- _ass_env_value_from ----------------------------------------------------

@test "reads a simple key value" {
  local f="${SCRATCH}/env"
  printf 'PROJECT_NAME=wrtstack\nACTIVE_GUARD_PGREP=myproc\n' > "$f"
  run _ass_env_value_from "$f" ACTIVE_GUARD_PGREP
  [ "$status" -eq 0 ]
  [ "$output" = "myproc" ]
}

@test "preserves internal spaces (pgrep patterns) but trims the ends" {
  local f="${SCRATCH}/env"
  printf 'ACTIVE_GUARD_PGREP=  wrtstack (build|flash)  \n' > "$f"
  run _ass_env_value_from "$f" ACTIVE_GUARD_PGREP
  [ "$status" -eq 0 ]
  [ "$output" = "wrtstack (build|flash)" ]
}

@test "strips a trailing comment" {
  local f="${SCRATCH}/env"
  printf 'ACTIVE_GUARD_PGREP=myproc   # guard\n' > "$f"
  run _ass_env_value_from "$f" ACTIVE_GUARD_PGREP
  [ "$output" = "myproc" ]
}

@test "returns non-zero for a missing key" {
  local f="${SCRATCH}/env"
  printf 'PROJECT_NAME=x\n' > "$f"
  run _ass_env_value_from "$f" ACTIVE_GUARD_PGREP
  [ "$status" -ne 0 ]
}

@test "returns non-zero for a missing file" {
  run _ass_env_value_from "${SCRATCH}/nope.env" ACTIVE_GUARD_PGREP
  [ "$status" -ne 0 ]
}
