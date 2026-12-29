#!/usr/bin/env bash
# setup.sh -- ensure the `agentstack` command is available in your shell.
#
# Run from the root of this repo:
#
#   ./setup.sh
#
# Thin entry point: delegates to scripts/install-shell-aliases.sh (the single
# source of truth), which idempotently writes a managed `agentstack()` wrapper into
# ~/.bash_aliases and ensures ~/.bashrc sources it. No sudo, no system files --
# everything lives under $HOME and inside this repo.
#
# Setup only: subcommands are parsed and dispatched by agentstack.sh, never here.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

info() { printf '[INFO] %s\n' "$*"; }
ok()   { printf '[OK]   %s\n' "$*"; }
err()  { printf '[ERR]  %s\n' "$*" >&2; exit 1; }

INSTALLER="${REPO_ROOT}/scripts/install-shell-aliases.sh"
[[ -f "$INSTALLER" ]] || err "Installer not found: $INSTALLER (run setup.sh from the repo root)"

info "Ensuring the 'agentstack' command is available..."
bash "$INSTALLER"

# -- Git receive config -------------------------------------------------------
# agentstack sync/up local-syncs into this repo's checked-out branch; without this,
# git refuses the push with "refusing to update checked out branch".

if git -C "$REPO_ROOT" config --get receive.denyCurrentBranch >/dev/null 2>&1; then
  info "receive.denyCurrentBranch already set"
else
  git -C "$REPO_ROOT" config receive.denyCurrentBranch updateInstead
  ok "Set receive.denyCurrentBranch = updateInstead"
fi

ok "'agentstack' is wired up. Load it into your current shell with:"
info "  source ~/.bashrc"
info "Then verify with: agentstack help"
