#!/usr/bin/env bats
# Tests for the shell-aware rc-target helpers in scripts/lib/portable.sh.
# ASCII-only.

load helpers/setup_common

setup() {
  common_setup
  source "${LIB_DIR}/portable.sh"
}

# --- _ass_rc_block_file: where the managed ass() block is written ------------

@test "zsh writes the block into ~/.zshrc" {
  run _ass_rc_block_file zsh
  [ "$output" = "${HOME}/.zshrc" ]
}

@test "bash writes the block into ~/.bash_aliases" {
  run _ass_rc_block_file bash
  [ "$output" = "${HOME}/.bash_aliases" ]
}

@test "unknown shell defaults to the bash block file" {
  run _ass_rc_block_file fish
  [ "$output" = "${HOME}/.bash_aliases" ]
}

# --- _ass_rc_reload_file: what the user sources to load it -------------------

@test "zsh reloads via ~/.zshrc" {
  run _ass_rc_reload_file zsh
  [ "$output" = "${HOME}/.zshrc" ]
}

@test "bash reloads via ~/.bashrc" {
  run _ass_rc_reload_file bash
  [ "$output" = "${HOME}/.bashrc" ]
}

@test "unknown shell reloads via the bash rc" {
  run _ass_rc_reload_file fish
  [ "$output" = "${HOME}/.bashrc" ]
}

# --- The block==reload invariant that drives the installer's source step -----

@test "zsh block file equals its reload file (no separate source line needed)" {
  [ "$(_ass_rc_block_file zsh)" = "$(_ass_rc_reload_file zsh)" ]
}

@test "bash block file differs from its reload file (source line needed)" {
  [ "$(_ass_rc_block_file bash)" != "$(_ass_rc_reload_file bash)" ]
}
