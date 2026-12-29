# CLI output conventions

Shared logging for the **agentstack** handoff CLI (`agentstack.sh`, `scripts/lib/agentstack-aliases.sh`)
and for host-project entry scripts that source `scripts/lib/cli-log.sh`.

## Message tags

| Tag | Stream | When |
|-----|--------|------|
| `[INFO]` | stdout | Progress, context |
| `[OK]   ` | stdout | Success terminus |
| `[WARN]` | stderr | Recoverable issues |
| `[ERR]  ` | stderr | Failure (always shown, even in quiet mode) |
| `[DEBUG]` | stderr | Only with `-v` / `--verbose` |

Tags are colored on a TTY: blue `[INFO]`, green `[OK]`, yellow
`[WARN]`, red `[ERR]`, dim `[DEBUG]`. Set `NO_COLOR=1` or `AS_CLI_COLOR=0` to
disable. Log files (`--log-id`) always store plain ASCII tags without escapes.

## No command banners

A command never opens with a line that only repeats what was typed or where it
runs, such as `[INFO] agentstack list: <repo>`. Every `[INFO]` line must tell the
reader something new: a path, a commit, a count, a result or a next step.

## Global flags

Valid **before or after** any subcommand (`_as_cli_parse_global_argv`) and kept through nested calls.
`-v` and `-q` are mutually exclusive:

| Flag | Effect |
|------|--------|
| `-v`, `--verbose` | Emit `[DEBUG]` lines |
| `-q`, `--quiet` | Suppress `[INFO]` / `[OK]` / `[WARN]` (not `[ERR]`) |
| `--timestamp` | Prefix each line with ISO-8601 timestamp |
| `--log-id=ID` | Mirror full output to `~/.agentstack/logs/agentstack-<ID>.log` (implies `-v` and `--timestamp`; incompatible with `-q`) |

Examples:

```bash
agentstack sync -v
agentstack up --timestamp
agentstack sync --log-id=handoff-20260626
agentstack -v list                   # same as: agentstack list -v
```

## Log files

When `--log-id` is set, `cli-log.sh` opens:

`$AGENTSTACK_CLI_LOG_DIR/<AGENTSTACK_CLI_LOG_PREFIX>-<id>.log`

Defaults: `~/.agentstack/logs/agentstack-<id>.log` (prefix `agentstack` when sourced from agentstack-aliases).

### LOG_TO_FILE (persistent transcript)

Set `LOG_TO_FILE=1` in the repo's `.agentstack.env` to append a **full
transcript** of *every* `agentstack` command (all stdout/stderr, including git output)
to `~/.agentstack/agentstack.log`. Override the path with `AGENTSTACK_LOG_FILE`.

Each invocation is preceded by a `===== agentstack <timestamp> | pwd <dir> | args: … =====`
header. The transcript is tee'd, so color auto-disables and the log stays clean
ASCII. This differs from `--log-id` (per-run file, only `_as_cli_*` tagged lines):
`LOG_TO_FILE` is an always-on, single-file audit log of the whole session output.
It is read from `.agentstack.env` without sourcing the file (key scan only).

## Implementation

- Library: [`scripts/lib/cli-log.sh`](../scripts/lib/cli-log.sh)
- agentstack integration: [`scripts/lib/agentstack-aliases.sh`](../scripts/lib/agentstack-aliases.sh) (`_agentstack_info`, `_agentstack_ok`, …)
- Host projects: source `cli-log.sh` and use `_as_cli_*` directly, or wrap with project-specific prefixes

See also [conventions.md](conventions.md) (Script output).