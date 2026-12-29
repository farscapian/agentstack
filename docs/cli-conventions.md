# CLI conventions (host projects that ship a CLI)

Requirements for any repo that consumes agentstack **and** ships a shell CLI
(`consumer_repo`). They are derived from the reference consumer_repo CLI and
from `agentstack` itself. The terminal help-file *layout*
lives in [cli-help.md](cli-help.md); this file covers the CLI's **structure,
output, flags, and behavior**. Load both when building or extending a project CLI.

Language: **SHALL** = required for a conforming CLI; **SHOULD** = strong default,
deviate only with reason. All CLI text stays ASCII-only (see [conventions.md](conventions.md)).

## 1. Single entrypoint, subcommand dispatch (SHALL)

- One executable `<project>.sh` with `set -euo pipefail`, invoked as a bare
  `<project>` command via an alias, symlink, or thin wrapper.
- When invocation is via symlink, `SCRIPT_DIR` SHALL be derived through
  `readlink -f` before `dirname`, not `dirname "${BASH_SOURCE[0]}"` alone:
  `BASH_SOURCE[0]` is the symlink's own path (e.g. `/usr/local/bin/<project>`),
  not its target, so a bare `dirname` resolves to the symlink's directory
  instead of the repo root and breaks every path built from `SCRIPT_DIR`
  (see the reference implementation below):
  `SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"`.
- Guard the entrypoint so it can be sourced for tests:
  `if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then main "$@"; fi`.
- `main()` normalizes global flags (see 4), then dispatches with
  `case "$command"` to a `cmd_<name>` function per subcommand.
- An unknown command SHALL fail and point at help:
  `err "Unknown command: <x>. Try '<project> help'"`. Same for unknown
  subcommands of a group (`<project> matter <x>`).

## 2. Help is data, not code (SHALL)

**The help-file layout, naming (`<project>-<command>.txt`), main-menu shape, and
per-command file sections are specified in [cli-help.md](cli-help.md) -- follow
that document; it is not restated here.** This section states only the behavioral
requirements a conforming CLI SHALL meet:

- Help text lives in external `docs/help/*.txt` files; `help_<cmd>()` functions
  only `cat` the matching file. Never embed help as heredocs in shell.
- Three equivalent access forms SHALL work:
  `<project>` / `<project> help` (top-level), `<project> <cmd> help`, and
  `<project> help <cmd>`. Every `cmd_<name>` checks `help` as its first arg and
  prints that command's file.
- Contextual/per-entity help is encouraged where the CLI has a primary noun
  (e.g. `<project> help <role>`, `<project> <cmd> <role> help`).

## 3. Message helpers with tagged, gated output (SHALL)

- Define `err / ok / warn / info / debug` once, emitting the standard tags
  `[ERROR] / [OK] / [WARN] / [INFO] / [DEBUG]` (aligns with the agentstack
  `[OK]/[INFO]/[ERR]` output-tag convention in [conventions.md](conventions.md)).
- Define colors once (`RED/GRN/YLW/BLU/DIM/RST`) and disable them when stdout is
  not a tty or when a `--no-color`/`NO_COLOR` signal is present.
- `err` writes to **stderr** and `exit 1`. `debug` writes to stderr and is gated
  on verbose. `ok/warn/info/debug` are all suppressed under `--quiet`.

## 4. Global flags valid anywhere (SHALL)

- A global-argv parser SHALL accept global flags **before or after** the
  subcommand and rewrite the positional args (e.g. `consumer_repo_parse_global_argv`
  -> `CONSUMER_REPO_ARGV`). `<project> -v update x` and `<project> update x -v` behave
  identically.
- Standard global set: `-v/--verbose` and `-q/--quiet` (mutually exclusive),
  `--timestamp`, `--dry-run`, `--json`, and log flags (`--create-log` /
  `--log-id`, or a `LOG_TO_FILE` env toggle as `agentstack` uses).

## 5. Exit codes and actionable errors (SHALL)

- Fail non-zero (via `err`, which exits 1); succeed zero. Do not swallow errors.
- Every user-facing error SHALL name the fix, not just the fault:
  - bad input -> list the valid values (e.g. an unknown role lists roles and
    points to `<project> roles`);
  - a recoverable condition -> print a copy-paste remediation command (e.g. a
    serial-port-in-use error prints the exact `kill`/`screen` line);
  - a usage error -> reference the help file (`... (see: <project> <cmd> help)`).

## 6. Destructive or multi-target ops confirm (SHALL)

- Prompt before any irreversible action or one that affects more than one target;
  default **No** (`y/N`). Skip the prompt for a single, safe target.
- A `-f/--force` flag bypasses the prompt for scripted use. A CLI SHALL NOT take
  a destructive action with neither a confirmation nor `--force`.

## 7. Dry-run and machine output (SHOULD)

- `--dry-run` performs all computation and prints what *would* happen with **no
  side effects**.
- `--json` emits machine-readable output, guarded by a `command -v jq` check that
  errors clearly when jq is absent. Human table output stays the default.

## 8. Discover valid inputs, do not hardcode (SHOULD)

- Enumerate targets/roles/subjects from files or config at runtime rather than
  baking a fixed list into the script (e.g. discover roles from a config file
  or directory). Keeps the CLI correct as the project grows and avoids the
  org/path hardcoding this repo is trying to shed.

## 9. Deprecations forward with a warning (SHOULD)

- Keep a renamed command working: `warn` that it is deprecated, name the
  replacement, then forward to it (e.g. `<old>` -> `<group> <new>`).
  Remove only after a grace period.

## 10. Session logging (SHOULD)

- Long-running CLIs SHOULD support teeing console output to a per-command log
  (`--create-log` / `--log-id`, or `LOG_TO_FILE=1` like `agentstack`), implying
  `--timestamp`. Logs stay ASCII-clean (color auto-disabled when tee'd).

## 11. Introspection: list and stop running work (SHOULD)

- A CLI that launches long or parallel operations SHOULD offer a way to list
  running invocations and stop them (e.g. `<project> ps` / `kill`).

## 12. Per-invocation preamble (SHALL)

- Every consumer CLI SHALL invoke the shared preamble via a single static
  `eval "$(.agentstack/scripts/cli-preamble.sh "$REPO_ROOT")"` at the top of
  `main()`, before command dispatch, and record `$AGENTSTACK_CLI_HEAD` as run
  provenance. On a dirty **canonical** repo the preamble auto-commits the working
  tree so `GIT HEAD` documents the exact code that ran (a greppable, discardable
  auto-commit; opt-in undo trap peels it back on completion, configured in
  `.agentstack.env` not the CLI file). It is a strict no-op inside an agent
  session clone, keeping the consumer stub permanently static. Full spec, wiring,
  and toggles: **[cli-preamble.md](cli-preamble.md)**.

## Reconciling an existing project CLI

When this guidance lands in a consumer, run the discovery helper from the
consumer repo root to get a concrete worklist -- it lists your CLI-related
project docs and root `CLAUDE.md` CLI pointers, then leaves the (judgement)
reconciliation to you. It edits nothing.

```bash
.agentstack/scripts/reconcile-cli-guidance.sh
```

Then: trim project-local CLI conventions now covered generically here, refactor
what remains under your `docs/` down to project-specific specifics only, and
update your `CLAUDE.md` CLI pointers. (This is the `CONSUMER-ACTION` that rides
the commit introducing this file.)

## Reference implementation

- **consumer_repo** -- `consumer_repo.sh` (entrypoint, `main()` dispatch, message
  helpers, global-argv parser) and `docs/help/*.txt` (help catalog).
- **agentstack** -- `agentstack.sh` (entrypoint, global-argv parsing, `main()` dispatch
  to `cmd_<name>`), `scripts/lib/agentstack-aliases.sh` (implementation),
  `scripts/lib/cli-log.sh` (message helpers), and `docs/help/*.txt`. Known
  exceptions: no `--json`; `--dry-run` only on `sync all` and `up trim`; and no
  preamble (section 12), because `agentstack sync` prompts about dirty canonical
  work itself and an auto-commit would bypass that prompt.

See also: [cli-help.md](cli-help.md) (help-file layout), [conventions.md](conventions.md)
(output tags, ASCII), [code-quality.md](code-quality.md) (shellcheck),
[implementation.md](implementation.md) (prompts, traps, env loading).
