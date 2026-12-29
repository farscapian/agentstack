#!/usr/bin/env bash
# agentstack.sh -- CLI entrypoint: parses global flags and dispatches subcommands.
#
# Invoked as `agentstack` (alias `agent`) through the wrapper that
# scripts/install-shell-aliases.sh installs. Command implementations live in
# scripts/lib/agentstack-aliases.sh; help text lives in docs/help/*.txt.
# Structure follows docs/cli-conventions.md.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# shellcheck source=scripts/lib/agentstack-aliases.sh
source "${SCRIPT_DIR}/scripts/lib/agentstack-aliases.sh"

# Read a key from the pwd repo's .agentstack.env without sourcing it (avoids
# pulling in other env vars). Echoes the raw value, comments stripped.
_agentstack_cli_env_value() {
  local key="$1" root env line
  root=$(git rev-parse --show-toplevel 2>/dev/null) || return 1
  env="${root}/.agentstack.env"
  [[ -f "$env" ]] || return 1
  line=$(grep -E "^[[:space:]]*${key}=" "$env" 2>/dev/null | tail -1) || return 1
  line="${line#*=}"
  line="${line%%#*}"
  printf '%s' "$line" | tr -d '[:space:]'
}

# When LOG_TO_FILE=1 (in the repo's .agentstack.env), append a full transcript
# of this invocation to ~/.agentstack/agentstack.log (override: AGENTSTACK_LOG_FILE).
# Output is tee'd, so colors auto-disable and the log stays clean ASCII.
_agentstack_cli_start_file_log() {
  local val log dir
  val=$(_agentstack_cli_env_value LOG_TO_FILE) || return 0
  case "$val" in 1|true|yes|on) ;; *) return 0 ;; esac
  log="${AGENTSTACK_LOG_FILE:-${HOME}/.agentstack/agentstack.log}"
  dir=$(dirname "$log")
  mkdir -p "$dir" 2>/dev/null || true
  printf '\n===== agentstack %s | pwd %s | args: %s =====\n' \
    "$(date -Is 2>/dev/null || date)" "$(pwd 2>/dev/null || echo '?')" "$*" \
    >> "$log" 2>/dev/null || return 0
  exec > >(tee -a "$log") 2>&1
}

# -- Subcommands --------------------------------------------------------------
# Each cmd_<name> handles `help` as its first argument (via agentstack_<name>).

cmd_help() {
  if [[ -n "${1:-}" ]]; then
    agentstack_help_topic "$1" "${2:-}"
  else
    _agentstack_main_usage
  fi
}

cmd_adopt()    { agentstack_adopt "$@"; }
cmd_discover() { agentstack_discover "$@"; }
cmd_drop()     { agentstack_drop "$@"; }
cmd_info()     { agentstack_info "$@"; }
cmd_list()     { agentstack_list "$@"; }
cmd_new()      { agentstack_new "$@"; }
cmd_publish()  { agentstack_publish "$@"; }
cmd_sync()     { agentstack_sync "$@"; }

cmd_up() {
  case "${1:-}" in
    trim) shift; agentstack_up_trim "$@" ;;
    all|--all)
      _agentstack_err "agentstack up --all has been renamed: use 'agentstack publish' (try: agentstack publish help)"
      return 1
      ;;
    *) agentstack_up "$@" ;;
  esac
}

# Deprecated: sync options given without a subcommand.
cmd_legacy_sync() {
  _agentstack_warn "agentstack $1 without a subcommand is deprecated -- use: agentstack ${2}"
  shift 2
  agentstack_sync "$@"
}

main() {
  local -a args=()
  local command

  _agentstack_cli_start_file_log "$@"

  # Global flags are valid before or after the subcommand.
  _as_cli_parse_global_argv args "$@" || return 1
  set -- "${args[@]}"

  # A leading --dry-run belongs to the subcommand. Commands without a dry-run
  # mode reject it, so it never turns into a real run.
  if [[ "${1:-}" == --dry-run && $# -gt 1 ]]; then
    shift
    set -- "$@" --dry-run
  fi

  command="${1:-help}"
  [[ $# -eq 0 ]] || shift

  case "$command" in
    help|-h|--help) cmd_help "$@" ;;
    adopt)    cmd_adopt "$@" ;;
    discover) cmd_discover "$@" ;;
    drop)     cmd_drop "$@" ;;
    info)     cmd_info "$@" ;;
    list)     cmd_list "$@" ;;
    new)      cmd_new "$@" ;;
    publish)  cmd_publish "$@" ;;
    status)
      _agentstack_err "agentstack status has been merged: use 'agentstack list' (add --remotes for origin and other remotes)"
      return 1
      ;;
    sync)     cmd_sync "$@" ;;
    up)       cmd_up "$@" ;;
    -f|--force|--stashes)
      cmd_legacy_sync "$command" "sync ${command}" "$command" "$@"
      ;;
    --dry-run)
      cmd_legacy_sync "$command" "sync all --dry-run" all --dry-run
      ;;
    -*)
      _agentstack_err "Unknown option: ${command}. Try 'agentstack help'"
      return 1
      ;;
    *)
      _agentstack_err "Unknown command: ${command}. Try 'agentstack help'"
      return 1
      ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi
