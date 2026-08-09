#!/usr/bin/env bash
# ask.sh -- human-side git handoff CLI
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/ask-aliases.sh
source "${SCRIPT_DIR}/lib/ask-aliases.sh"

_ask_cli_usage() {
  _ask_main_usage
}

# Read LOG_TO_FILE from the pwd repo's .agentstack.env without sourcing it
# (avoids pulling in other env vars). Echoes the raw value, comments stripped.
_ask_cli_env_value() {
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
# of this invocation to ~/.agentstack/ask.log (override: AGENTSTACK_LOG_FILE).
# Output is tee'd, so colors auto-disable and the log stays clean ASCII.
_ask_cli_start_file_log() {
  local val log dir
  val=$(_ask_cli_env_value LOG_TO_FILE) || return 0
  case "$val" in 1|true|yes|on) ;; *) return 0 ;; esac
  log="${AGENTSTACK_LOG_FILE:-${HOME}/.agentstack/ask.log}"
  dir=$(dirname "$log")
  mkdir -p "$dir" 2>/dev/null || true
  printf '\n===== ask %s | pwd %s | args: %s =====\n' \
    "$(date -Is 2>/dev/null || date)" "$(pwd 2>/dev/null || echo '?')" "$*" \
    >> "$log" 2>/dev/null || return 0
  exec > >(tee -a "$log") 2>&1
}

# True when $1 is a global flag that belongs to ask sync (legacy: bare ask -f).
_ask_cli_is_sync_flag() {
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
        ask_help_topic "${2}" "${3:-}"
      else
        _ask_cli_usage
      fi
      ;;
    '')
      _ask_cli_usage
      ;;
    adopt) shift; ask_adopt "$@" ;;
    discover) shift; ask_discover "$@" ;;
    drop)  shift; ask_drop "$@" ;;
    publish) shift; ask_publish "$@" ;;
    up)
      shift
      if [[ "${1:-}" == trim ]]; then
        shift; ask_up_trim "$@"
      elif [[ "${1:-}" == --all || "${1:-}" == all ]]; then
        printf '[ERR]  ask up --all has been renamed: use "ask publish" (try: ask publish help)\n' >&2
        return 1
      else
        ask_up "$@"
      fi
      ;;
    status) shift; ask_status "$@" ;;
    info)   shift; ask_info "$@" ;;
    list)   shift; ask_list "$@" ;;
    sync)   shift; ask_sync "$@" ;;
    -f|--force|--stashes)
      ask_sync "$@"
      ;;
    --dry-run)
      ask_sync all "$@"
      ;;
    --log-id|--log-id=*)
      ask_sync "$@"
      ;;
    -v|-q|--verbose|--quiet|--timestamp)
      if [[ $# -eq 1 ]]; then
        _ask_cli_usage
      else
        ask_sync "$@"
      fi
      ;;
    --*)
      if _ask_cli_is_sync_flag "$cmd"; then
        ask_sync "$@"
      else
        printf '[ERR]  ask: unknown option: %s (try: ask help)\n' "$cmd" >&2
        return 1
      fi
      ;;
    *)
      printf '[ERR]  ask: unknown command: %s (try: ask help)\n' "$cmd" >&2
      return 1
      ;;
  esac
}

_ask_cli_start_file_log "$@"
main "$@"