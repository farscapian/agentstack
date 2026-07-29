#!/usr/bin/env bats
# Integration tests for install-shell-aliases.sh file mutation: the managed
# ass() block must land in the login shell's rc file (zsh -> ~/.zshrc; bash ->
# ~/.bash_aliases plus a source line in ~/.bashrc), exactly once, idempotently.
# These guard the awk block-merge and the source-line branch -- logic the pure
# rc-target helper tests (installer.bats) do not exercise.
# ASCII-only.

load helpers/setup_common

setup() {
  common_setup
  INSTALLER="${REPO_ROOT}/scripts/install-shell-aliases.sh"
  # Deterministic ass.sh resolution independent of clone heuristics: a roots dir
  # whose 'agentstartstack' entry points at this repo.
  ROOTS="${SCRATCH}/roots"; mkdir -p "$ROOTS"
  ln -s "$REPO_ROOT" "${ROOTS}/agentstartstack"
  export AGENTSTARTSTACK_PROJECT_ROOTS="$ROOTS"
}

_install_for_shell() {
  export SHELL="$1"
  run bash "$INSTALLER"
}

@test "zsh install writes ass() into ~/.zshrc only, and stays idempotent" {
  _install_for_shell /bin/zsh
  [ "$status" -eq 0 ]
  [ -f "${HOME}/.zshrc" ]
  # Block goes straight into ~/.zshrc; the bash-only files are never touched.
  [ ! -e "${HOME}/.bash_aliases" ]
  [ ! -e "${HOME}/.bashrc" ]
  run grep -c 'ass() {' "${HOME}/.zshrc"
  [ "$output" -eq 1 ]
  grep -q 'AGENTSTARTSTACK_BASH' "${HOME}/.zshrc"

  # Re-run replaces the managed block in place -- no duplicate, no growth.
  _install_for_shell /bin/zsh
  [ "$status" -eq 0 ]
  run grep -c 'ass() {' "${HOME}/.zshrc"
  [ "$output" -eq 1 ]
}

@test "bash install writes ass() into ~/.bash_aliases and sources it from ~/.bashrc" {
  _install_for_shell /bin/bash
  [ "$status" -eq 0 ]
  [ -f "${HOME}/.bash_aliases" ]
  run grep -c 'ass() {' "${HOME}/.bash_aliases"
  [ "$output" -eq 1 ]
  # ~/.bashrc gets the sourcing indirection, not the ass() definition.
  [ -f "${HOME}/.bashrc" ]
  grep -q '\.bash_aliases' "${HOME}/.bashrc"
  run grep -c 'ass() {' "${HOME}/.bashrc"
  [ "$output" -eq 0 ]
}
