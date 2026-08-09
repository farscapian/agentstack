# ask CLI help menus

How `ask` structures terminal help (iotstack-style). Help text lives in
**external files** under `docs/help/`; shell code only routes to the right file.

## Design goals

1. **Main menu lists direct subcommands only** -- no flags, no nested verbs.
2. **Each command owns its help file** -- options, subcommands, examples, and
   cross-links stay out of the main menu.
3. **Nested subcommands get their own files** -- e.g. `ask sync all` and
   `ask up trim` are not summarized on the main menu; their help files describe
   them fully.
4. **Single source of truth** -- edit the `.txt` file, not a heredoc in shell.

## Help file layout

| File | Shown by |
|------|----------|
| `docs/help/ask.txt` | `ask`, `ask help` |
| `docs/help/ask-sync.txt` | `ask sync help`, `ask help sync` |
| `docs/help/ask-sync-all.txt` | `ask sync all help`, `ask help sync all` |
| `docs/help/ask-adopt.txt` | `ask adopt help`, `ask help adopt` |
| `docs/help/ask-discover.txt` | `ask discover help`, `ask help discover` |
| `docs/help/ask-list.txt` | `ask list help`, `ask help list` |
| `docs/help/ask-status.txt` | `ask status help`, `ask help status` |
| `docs/help/ask-info.txt` | `ask info help`, `ask help info` |
| `docs/help/ask-drop.txt` | `ask drop help`, `ask help drop` (collapse all, clone #n, upstream copy) |
| `docs/help/ask-up.txt` | `ask up help`, `ask help up` |
| `docs/help/ask-up-trim.txt` | `ask up trim help`, `ask help up trim` |
| `docs/help/ask-publish.txt` | `ask publish help`, `ask help publish` |

Naming convention (mirrors iotstack `iotstack-<command>.txt`):

- `ask.txt` -- top-level command catalog
- `ask-<command>.txt` -- one file per help topic the router can dispatch
- `ask-<parent>-<nested>.txt` -- nested subcommand help

## Invocation patterns

All of these are equivalent where noted:

```bash
ask                          # main menu (same as ask help)
ask help
ask help sync
ask sync help
ask sync -h                  # legacy; prefer ask sync help
ask help sync all
ask sync all help
ask help up trim
ask up trim help
ask publish help
```

Router entry points:

- `scripts/ask.sh` -- `help` / `-h` / `--help` as first arg; `ask help <topic>`
- `scripts/lib/ask-aliases.sh` -- each `ask_*` function checks `help` as first
  positional arg after global flags are stripped

Implementation helpers:

- `_ask_cat_help <filename>` -- print `docs/help/<filename>`
- `_ask_help_requested <arg>` -- true for `help`, `-h`, `--help`
- `ask_help_topic <command> [nested]` -- dispatch from `ask help ...`

## Main menu format (`ask.txt`)

Follow the iotstack main menu shape:

1. **Title line** -- `ask -- <one-line description>`
2. **Short intro** -- pwd-oriented usage note (one paragraph)
3. **`Commands:`** -- flat list of **direct** subcommands only (name + one-line blurb)
4. **Help pointer** -- `Use 'ask <command> help' for detailed help...`
5. **`Global Options:`** -- flags valid on any invocation
6. **Environment / paths** -- repo roots, session clone parents
7. **See also** -- links to markdown docs (not duplicated in terminal)

Do **not** put on the main menu:

- Per-command flags (`-f`, `--stashes`, `--dry-run`, ...)
- Nested subcommands (`sync all`, `up trim`)
- Usage examples for individual commands

## Subcommand help format (`ask-<command>.txt`)

Each subcommand file should include as needed:

1. **Title** -- `ask <command> -- <description>`
2. **Intro** -- what it does, where to run it from
3. **`Usage:`** -- invocation patterns
4. **`Subcommands:`** -- only direct children of this command
5. **`Options:`** / **`Arguments:`** -- flags and positional args
6. **`Help:`** -- list accepted help invocations for this topic
7. **`See also:`** -- other help files or `docs/*.md`

Nested files (`ask-sync-all.txt`, `ask-up-trim.txt`) follow the same sections but
omit unrelated subcommands.

**Multi-mode commands:** `ask-drop.txt` documents three behaviors in one file
(bare `ask drop`, `ask drop <n>`, `ask drop <src> [<dest>]`), selected at
runtime by argument shape. Do not split into separate top-level commands on the
main menu.

## Adding a new subcommand

1. Add a one-line entry under `Commands:` in `docs/help/ask.txt` (if top-level).
2. Create `docs/help/ask-<name>.txt` with full detail.
3. Add `ask_help_<name>()` in `scripts/lib/ask-aliases.sh` calling `_ask_cat_help`.
4. Wire `ask_help_topic` and the command function's `_ask_help_requested` check.
5. Update this file's table and `docs/help/README.md`.

## Relationship to markdown docs

| Layer | Purpose |
|-------|---------|
| `docs/help/*.txt` | Terminal help (`ask ... help`) -- concise, copy-paste ready |
| `docs/ask.md` | Workflow, semantics, human/agent policy |
| `docs/cli.md` | Log tags, global flags, log file paths |
| `docs/cli-help.md` | This file -- help menu structure and maintenance |

Optional future pattern (iotstack): `ask-<command>-detailed.txt` for deep dives
referenced from quick help but not printed by default.

## iotstack reference

agentstack copied this pattern from the iotstack repo:

- `docs/help/iotstack.txt` -- main menu, commands only
- `docs/help/iotstack-<command>.txt` -- per-command terminal help
- `iotstack <command> help` and `iotstack help <command>`
- Thin `help_*()` functions that `cat` external files

See iotstack `docs/help/README.md` for its command catalog.