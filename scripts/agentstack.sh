#!/usr/bin/env bash
# agentstack.sh -- human-side git handoff CLI
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/agentstack-aliases.sh
source "${SCRIPT_DIR}/lib/agentstack-aliases.sh"

_agentstack_cli_usage() {
  _agentstack_main_usage
}

# Read LOG_TO_FILE from the pwd repo's .agentstack.env without sourcing it
# (avoids pulling in other env vars). Echoes the raw value, comments stripped.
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

# True when $1 is a global flag that belongs to agentstack sync (legacy: bare agentstack -f).
_agentstack_cli_is_sync_flag() {
  case "${1:-}" in
    -f|--force|--stashes|-v|-q|--verbose|--quiet|--timestamp|--dry-run) return 0 ;;
    --log-id|--log-id=*) return 0 ;;
    *) return 1 ;;
  esac
}

main() {
  local cmd="${1:-}"
  case "$cmd" in
    -h|--help|help)
      if [[ -n "${2:-}" ]]; then
        agentstack_help_topic "${2}" "${3:-}"
      else
        _agentstack_cli_usage
      fi
      ;;
    '')
      _agentstack_cli_usage
      ;;
    adopt) shift; agentstack_adopt "$@" ;;
    discover) shift; agentstack_discover "$@" ;;
    drop)  shift; agentstack_drop "$@" ;;
    publish) shift; agentstack_publish "$@" ;;
    up)
      shift
      if [[ "${1:-}" == trim ]]; then
        shift; agentstack_up_trim "$@"
      elif [[ "${1:-}" == --all || "${1:-}" == all ]]; then
        printf '[ERR]  agentstack up --all has been renamed: use "agentstack publish" (try: agentstack publish help)\n' >&2
        return 1
      else
        agentstack_up "$@"
      fi
      ;;
    status) shift; agentstack_status "$@" ;;
    info)   shift; agentstack_info "$@" ;;
    list)   shift; agentstack_list "$@" ;;
    sync)   shift; agentstack_sync "$@" ;;
    -f|--force|--stashes)
      agentstack_sync "$@"
      ;;
    --dry-run)
      agentstack_sync all "$@"
      ;;
    --log-id|--log-id=*)
      agentstack_sync "$@"
      ;;
    -v|-q|--verbose|--quiet|--timestamp)
      if [[ $# -eq 1 ]]; then
        _agentstack_cli_usage
      else
        agentstack_sync "$@"
      fi
      ;;
    --*)
      if _agentstack_cli_is_sync_flag "$cmd"; then
        agentstack_sync "$@"
      else
        printf '[ERR]  agentstack: unknown option: %s (try: agentstack help)\n' "$cmd" >&2
        return 1
      fi
      ;;
    *)
      printf '[ERR]  agentstack: unknown command: %s (try: agentstack help)\n' "$cmd" >&2
      return 1
      ;;
  esac
}

_agentstack_cli_start_file_log "$@"
main "$@"