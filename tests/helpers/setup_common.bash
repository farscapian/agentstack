# Shared bats setup helpers for the agentstartstack test suite.
# ASCII-only. Sourced by every *.bats file via `load`.

# Absolute path to the repo root (two levels up from tests/helpers/).
_ass_repo_root() {
  cd "${BATS_TEST_DIRNAME}/.." && pwd
}

# Common setup: isolate HOME and a scratch dir under the per-test tmpdir, and
# put the repo's scripts/lib on a shell variable for sourcing.
common_setup() {
  REPO_ROOT="$(_ass_repo_root)"
  LIB_DIR="${REPO_ROOT}/scripts/lib"
  export HOME="${BATS_TEST_TMPDIR}/home"
  mkdir -p "${HOME}"
  SCRATCH="${BATS_TEST_TMPDIR}/scratch"
  mkdir -p "${SCRATCH}"
}

# Prepend a directory of stub executables to PATH so a test can shadow a real
# command (e.g. force the BSD branch of a helper). Usage: stub_dir=$(make_stub_dir).
make_stub_dir() {
  local d="${BATS_TEST_TMPDIR}/stubs.$$.${RANDOM}"
  mkdir -p "$d"
  printf '%s\n' "$d"
}
