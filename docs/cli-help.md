# agentstack CLI help menus

How `agentstack` structures terminal help. Help text lives in
**external files** under `docs/help/`; shell code only routes to the right file.

## Design goals

1. **Main menu lists direct subcommands only** -- no flags, no nested verbs.
2. **Each command owns its help file** -- options, subcommands, examples, and
   cross-links stay out of the main menu.
3. **Nested subcommands get their own files** -- e.g. `agentstack sync all` and
   `agentstack up trim` are not summarized on the main menu; their help files describe
   them fully.
4. **Single source of truth** -- edit the `.txt` file, not a heredoc in shell.

## Help file layout

| File | Shown by |
|------|----------|
| `docs/help/agentstack.txt` | `agentstack`, `agentstack help` |
| `docs/help/agentstack-sync.txt` | `agentstack sync help`, `agentstack help sync` |
| `docs/help/agentstack-sync-all.txt` | `agentstack sync all help`, `agentstack help sync all` |
| `docs/help/agentstack-new.txt` | `agentstack new help`, `agentstack help new` |
| `docs/help/agentstack-adopt.txt` | `agentstack adopt help`, `agentstack help adopt` |
| `docs/help/agentstack-discover.txt` | `agentstack discover help`, `agentstack help discover` |
| `docs/help/agentstack-list.txt` | `agentstack list help`, `agentstack help list` |
| `docs/help/agentstack-status.txt` | `agentstack status help`, `agentstack help status` |
| `docs/help/agentstack-info.txt` | `agentstack info help`, `agentstack help info` |
| `docs/help/agentstack-drop.txt` | `agentstack drop help`, `agentstack help drop` (collapse all, clone #n, upstream copy) |
| `docs/help/agentstack-up.txt` | `agentstack up help`, `agentstack help up` |
| `docs/help/agentstack-up-trim.txt` | `agentstack up trim help`, `agentstack help up trim` |
| `docs/help/agentstack-publish.txt` | `agentstack publish help`, `agentstack help publish` |

Naming convention (a consumer_repo CLI uses the same `consumer_repo-<command>.txt` shape):

- `agentstack.txt` -- top-level command catalog
- `agentstack-<command>.txt` -- one file per help topic the router can dispatch
- `agentstack-<parent>-<nested>.txt` -- nested subcommand help

## Invocation patterns

All of these are equivalent where noted:

```bash
agentstack                          # main menu (same as agentstack help)
agentstack help
agentstack help sync
agentstack sync help
agentstack sync -h                  # legacy; prefer agentstack sync help
agentstack help sync all
agentstack sync all help
agentstack help up trim
agentstack up trim help
agentstack publish help
```

Router entry points:

- `agentstack.sh` (repo root) -- `help` / `-h` / `--help` as first arg; `agentstack help <topic>`
- `scripts/lib/agentstack-aliases.sh` -- each `agentstack_*` function checks `help` as first
  positional arg after global flags are stripped

Implementation helpers:

- `_agentstack_cat_help <filename>` -- print `docs/help/<filename>`
- `_agentstack_help_requested <arg>` -- true for `help`, `-h`, `--help`
- `agentstack_help_topic <command> [nested]` -- dispatch from `agentstack help ...`

## Main menu format (`agentstack.txt`)

Main menu shape:

1. **Title line** -- `agentstack -- <one-line description>`
2. **Short intro** -- pwd-oriented usage note (one paragraph)
3. **`Commands:`** -- flat list of **direct** subcommands only (name + one-line blurb)
4. **Help pointer** -- `Use 'agentstack <command> help' for detailed help...`
5. **`Global Options:`** -- flags valid on any invocation
6. **Environment / paths** -- repo roots, session clone parents
7. **See also** -- links to markdown docs (not duplicated in terminal)

Do **not** put on the main menu:

- Per-command flags (`-f`, `--stashes`, `--dry-run`, ...)
- Nested subcommands (`sync all`, `up trim`)
- Usage examples for individual commands

## Subcommand help format (`agentstack-<command>.txt`)

Each subcommand file should include as needed:

1. **Title** -- `agentstack <command> -- <description>`
2. **Intro** -- what it does, where to run it from
3. **`Usage:`** -- invocation patterns
4. **`Subcommands:`** -- only direct children of this command
5. **`Options:`** / **`Arguments:`** -- flags and positional args
6. **`Help:`** -- list accepted help invocations for this topic
7. **`See also:`** -- other help files or `docs/*.md`

Nested files (`agentstack-sync-all.txt`, `agentstack-up-trim.txt`) follow the same sections but
omit unrelated subcommands.

**Multi-mode commands:** `agentstack-drop.txt` documents three behaviors in one file
(bare `agentstack drop`, `agentstack drop <n>`, `agentstack drop <src> [<dest>]`), selected at
runtime by argument shape. Do not split into separate top-level commands on the
main menu.

## Adding a new subcommand

1. Add a one-line entry under `Commands:` in `docs/help/agentstack.txt` (if top-level).
2. Create `docs/help/agentstack-<name>.txt` with full detail.
3. Add `agentstack_help_<name>()` in `scripts/lib/agentstack-aliases.sh` calling `_agentstack_cat_help`.
4. Add `cmd_<name>()` and its `case` line in `agentstack.sh`.
5. Wire `agentstack_help_topic` and the command function's `_agentstack_help_requested` check.
6. Update this file's table and `docs/help/README.md`.

## Relationship to markdown docs

| Layer | Purpose |
|-------|---------|
| `docs/help/*.txt` | Terminal help (`agentstack ... help`) -- concise, copy-paste ready |
| `docs/agentstack.md` | Workflow, semantics, human/agent policy |
| `docs/cli.md` | Log tags, global flags, log file paths |
| `docs/cli-help.md` | This file -- help menu structure and maintenance |

Optional future pattern: `agentstack-<command>-detailed.txt` for deep dives
referenced from quick help but not printed by default.

## consumer_repo pattern

A consumer_repo CLI follows the same layout:

- `docs/help/consumer_repo.txt` -- main menu, commands only
- `docs/help/consumer_repo-<command>.txt` -- per-command terminal help
- `consumer_repo <command> help` and `consumer_repo help <command>`
- Thin `help_*()` functions that `cat` external files