#!/usr/bin/env bash
# Wire agentstack into a host project: wrappers, config, stubs.
#
# Run from host project root after:
#   git submodule add git@github.com:farscapian/agentstack.git .agentstack
set -euo pipefail

info() { printf '[INFO] %s\n' "$*"; }
ok()   { printf '[OK]   %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }

AGENTSTACK_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOST_ROOT="$(cd "${AGENTSTACK_ROOT}/.." && pwd)"
SUBMODULE_DIR=".agentstack"

if [[ ! -d "${HOST_ROOT}/.git" ]]; then
  echo "[ERR]  Host project root must be a git repo: ${HOST_ROOT}" >&2
  exit 1
fi

if [[ "$(readlink -f "$AGENTSTACK_ROOT")" != "$(readlink -f "${HOST_ROOT}/${SUBMODULE_DIR}")" ]]; then
  echo "[ERR]  Run from host project with agentstack submodule at ./${SUBMODULE_DIR}" >&2
  exit 1
fi

PROJECT_NAME="$(basename "$HOST_ROOT")"
DISPLAY_NAME="${DISPLAY_NAME:-$PROJECT_NAME}"
ORIGIN_URL="$(git -C "$HOST_ROOT" remote get-url origin 2>/dev/null || true)"
CANONICAL_LOCAL_REPO="${HOST_ROOT}"

# agentstack only ever pushes over SSH (see docs/submodule-integration.md); an HTTPS
# origin hangs agentstack up / agentstack publish on an interactive credential prompt (and
# GitHub no longer accepts a plain password there anyway -- only a PAT).
# Catch it here, before it gets baked into .agentstack.env and CLAUDE.md.
case "$ORIGIN_URL" in
  ""|git@*|ssh://*) : ;;
  *)
    echo "[ERR]  origin is not an SSH remote (${ORIGIN_URL})" >&2
    echo "[ERR]  fix: git -C ${HOST_ROOT} remote set-url origin git@<host>:<owner>/<repo>.git" >&2
    exit 1
    ;;
esac

write_wrapper() {
  local dest="$1"
  local target="$2"
  mkdir -p "$(dirname "$dest")"
  cat >"$dest" <<EOF
#!/usr/bin/env bash
set -euo pipefail
ROOT="\$(git rev-parse --show-toplevel 2>/dev/null || echo "${HOST_ROOT}")"
exec "\${ROOT}/${target}" "\$@"
EOF
  chmod +x "$dest"
}

# -- .agentstack.env -----------------------------------------------------

ENV_FILE="${HOST_ROOT}/.agentstack.env"
if [[ -f "$ENV_FILE" ]]; then
  warn ".agentstack.env already exists -- skipping"
else
  cat >"$ENV_FILE" <<EOF
# Agent session workflow identity (see .agentstack/agentstack/submodule-integration.md)
PROJECT_NAME=${PROJECT_NAME}
DISPLAY_NAME=${DISPLAY_NAME}
CANONICAL_LOCAL_REPO=${CANONICAL_LOCAL_REPO}
ORIGIN_URL=${ORIGIN_URL}

# Optional: pgrep pattern while CLI is running (blocks agentstack sync)
# ACTIVE_GUARD_PGREP='consumer_repo (build|flash)'
EOF
  ok "Created .agentstack.env"
fi

# -- Wrapper scripts ----------------------------------------------------------

write_wrapper "${HOST_ROOT}/scripts/init_grok_session.sh" "${SUBMODULE_DIR}/scripts/init_grok_session.sh"
write_wrapper "${HOST_ROOT}/scripts/init_claude_session.sh" "${SUBMODULE_DIR}/scripts/init_claude_session.sh"
write_wrapper "${HOST_ROOT}/scripts/install-githooks.sh" "${SUBMODULE_DIR}/scripts/install-githooks.sh"
write_wrapper "${HOST_ROOT}/scripts/shellcheck-staged.sh" "${SUBMODULE_DIR}/scripts/shellcheck-staged.sh"
write_wrapper "${HOST_ROOT}/scripts/install-session-start-hook.sh" "${SUBMODULE_DIR}/scripts/install-session-start-hook.sh"
write_wrapper "${HOST_ROOT}/scripts/install-stop-autocommit-hook.sh" "${SUBMODULE_DIR}/scripts/install-stop-autocommit-hook.sh"
ok "Created scripts/*.sh wrappers"

# -- .githooks ----------------------------------------------------------------

mkdir -p "${HOST_ROOT}/.githooks"
write_wrapper "${HOST_ROOT}/.githooks/pre-commit" "scripts/shellcheck-staged.sh"
ok "Created .githooks/pre-commit"

# -- Project docs stub --------------------------------------------------------
# Project-specific agent docs live in docs/, NOT a dir named agentstack/
# (that name collides with the template/submodule and confuses contributors).

GUIDANCE_DIR="${HOST_ROOT}/docs"
if [[ -d "$GUIDANCE_DIR" && -f "${GUIDANCE_DIR}/README.md" ]]; then
  warn "docs/ already exists -- skipping stub"
else
  mkdir -p "$GUIDANCE_DIR"
  cp "${AGENTSTACK_ROOT}/templates/docs-README.md" "${GUIDANCE_DIR}/README.md"
  ok "Created docs/README.md stub"
fi

# -- CLAUDE.md stub -----------------------------------------------------------

CLAUDE_FILE="${HOST_ROOT}/CLAUDE.md"
if [[ -f "$CLAUDE_FILE" ]]; then
  warn "CLAUDE.md already exists -- merge agentstack index manually"
  info "See templates/CLAUDE.md.project-stub for reference"
else
  sed \
    -e "s|@DISPLAY_NAME@|${DISPLAY_NAME}|g" \
    -e "s|@PROJECT_NAME@|${PROJECT_NAME}|g" \
    -e "s|@CANONICAL_LOCAL_REPO@|${CANONICAL_LOCAL_REPO}|g" \
    -e "s|@ORIGIN_URL@|${ORIGIN_URL}|g" \
    "${AGENTSTACK_ROOT}/templates/CLAUDE.md.project-stub" >"$CLAUDE_FILE"
  ok "Created CLAUDE.md"
fi

# -- SessionStart bootstrap hook ----------------------------------------------
# Wire the Claude Code SessionStart hook now, at first integration, so new
# consumers get deterministic session-clone provisioning from commit one
# instead of relying on the manual, easy-to-forget step in docs/workflow.md.

if command -v jq >/dev/null 2>&1; then
  "${AGENTSTACK_ROOT}/scripts/install-session-start-hook.sh" "$HOST_ROOT"
else
  warn "jq not found -- skipping SessionStart hook install."
  warn "  Install jq, then run: scripts/install-session-start-hook.sh"
fi

# -- Stop auto-commit hook -----------------------------------------------------
# Wire the Claude Code Stop hook now too, so session-clone work an agent makes
# after the one-time align-time auto-commit is still committed automatically,
# turn by turn, instead of sitting in the working tree until someone remembers.

if command -v jq >/dev/null 2>&1; then
  "${AGENTSTACK_ROOT}/scripts/install-stop-autocommit-hook.sh" "$HOST_ROOT"
else
  warn "jq not found -- skipping Stop auto-commit hook install."
  warn "  Install jq, then run: scripts/install-stop-autocommit-hook.sh"
fi

# -- Git receive config -------------------------------------------------------

if git -C "$HOST_ROOT" config --get receive.denyCurrentBranch >/dev/null 2>&1; then
  info "receive.denyCurrentBranch already set"
else
  git -C "$HOST_ROOT" config receive.denyCurrentBranch updateInstead
  ok "Set receive.denyCurrentBranch = updateInstead"
fi

echo ""
ok "agentstack wired into ${HOST_ROOT}"
info "Next: edit .agentstack.env, CLAUDE.md, and docs/"
info ".agentstack.env is gitignored (per-machine CANONICAL_LOCAL_REPO) -- do not add it"
info "Then: git add .agentstack scripts .githooks docs CLAUDE.md .claude"