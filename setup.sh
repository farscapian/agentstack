#!/usr/bin/env bash
# setup.sh -- ensure the `ass` command is available in your shell.
#
# Run from the root of this repo:
#
#   ./setup.sh
#
# Thin entry point: delegates to scripts/install-shell-aliases.sh (the single
# source of truth), which idempotently writes a managed `ass()` wrapper into the
# login shell's rc file (~/.zshrc for zsh, ~/.bash_aliases + ~/.bashrc for bash).
# No sudo, no system files -- everything lives under $HOME and inside this repo.
#
# macOS note: ass needs bash >= 4.3 (the system bash is 3.2). Install one with
# `brew install bash`; the installer bakes its path into the ass() wrapper.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# For the shell-aware reload hint below (also carries the bash resolver, safe
# under 3.2 -- the installer it invokes self-enforces bash>=4.3).
# shellcheck source=scripts/lib/portable.sh
source "${REPO_ROOT}/scripts/lib/portable.sh"

info() { printf '[INFO] %s\n' "$*"; }
ok()   { printf '[OK]   %s\n' "$*"; }
err()  { printf '[ERR]  %s\n' "$*" >&2; exit 1; }

INSTALLER="${REPO_ROOT}/scripts/install-shell-aliases.sh"
[[ -f "$INSTALLER" ]] || err "Installer not found: $INSTALLER (run setup.sh from the repo root)"

info "Ensuring the 'ass' command is available..."
bash "$INSTALLER"

RELOAD_FILE="$(_ass_rc_reload_file "$(basename "${SHELL:-bash}")")"
ok "'ass' is wired up. Load it into your current shell with:"
info "  source ~/${RELOAD_FILE#"${HOME}"/}"
info "Then verify with: ass help"
