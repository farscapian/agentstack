# CLI output conventions

Shared logging for the **ask** handoff CLI (`scripts/ask.sh`, `scripts/lib/ask-aliases.sh`)
and for host-project entry scripts that source `scripts/lib/cli-log.sh`.

## Message tags

| Tag | Stream | When |
|-----|--------|------|
| `[INFO]` | stdout | Progress, context |
| `[OK]   ` | stdout | Success terminus |
| `[WARN]` | stderr | Recoverable issues |
| `[ERR]  ` | stderr | Failure (always shown, even in quiet mode) |
| `[DEBUG]` | stderr | Only with `-v` / `--verbose` |

Tags are colored on a TTY (iotstack-style): blue `[INFO]`, green `[OK]`, yellow
`[WARN]`, red `[ERR]`, dim `[DEBUG]`. Set `NO_COLOR=1` or `AS_CLI_COLOR=0` to
disable. Log files (`--log-id`) always store plain ASCII tags without escapes.

## Global flags (ask sync / ask up)

Parsed **before** subcommands and passed through nested calls where applicable:

| Flag | Effect |
|------|--------|
| `-v`, `--verbose` | Emit `[DEBUG]` lines |
| `-q`, `--quiet` | Suppress `[INFO]` / `[OK]` / `[WARN]` (not `[ERR]`) |
| `--timestamp` | Prefix each line with ISO-8601 timestamp |
| `--log-id=ID` | Mirror full output to `~/.agentstack/logs/ask-<ID>.log` (implies `-v` and `--timestamp`; incompatible with `-q`) |

Examples:

```bash
ask sync -v
ask up --timestamp
ask sync --log-id=handoff-20260626
bash scripts/ask.sh up trim --dry-run -v
```

## Log files

When `--log-id` is set, `cli-log.sh` opens:

`$AGENTSTACK_CLI_LOG_DIR/<AGENTSTACK_CLI_LOG_PREFIX>-<id>.log`

Defaults: `~/.agentstack/logs/ask-<id>.log` (prefix `ask` when sourced from ask-aliases).

### LOG_TO_FILE (persistent transcript)

Set `LOG_TO_FILE=1` in the repo's `.agentstack.env` to append a **full
transcript** of *every* `ask` command (all stdout/stderr, including git output)
to `~/.agentstack/ask.log`. Override the path with `AGENTSTACK_LOG_FILE`.

Each invocation is preceded by a `===== ask <timestamp> | pwd <dir> | args: … =====`
header. The transcript is tee'd, so color auto-disables and the log stays clean
ASCII. This differs from `--log-id` (per-run file, only `_as_cli_*` tagged lines):
`LOG_TO_FILE` is an always-on, single-file audit log of the whole session output.
It is read from `.agentstack.env` without sourcing the file (key scan only).

## Implementation

- Library: [`scripts/lib/cli-log.sh`](../scripts/lib/cli-log.sh)
- Ask integration: [`scripts/lib/ask-aliases.sh`](../scripts/lib/ask-aliases.sh) (`_ask_info`, `_ask_ok`, …)
- Host projects: source `cli-log.sh` and use `_as_cli_*` directly, or wrap with project-specific prefixes

See also [conventions.md](conventions.md) (Script output).