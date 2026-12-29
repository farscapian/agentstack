# ask -- local-sync with canonical local repo

Human-side helper for the AI git workflow step **local-sync** (session clone -> canonical local repo via the `local-sync` remote). Agents commit in the session clone; the human runs `ask sync` to local-sync with the canonical local repo, reviews, then `git push origin main`. Bare `ask` shows the main help menu (iotstack-style).

**Canonical source:** [`scripts/ask.sh`](../scripts/ask.sh) and [`scripts/lib/ask-aliases.sh`](../scripts/lib/ask-aliases.sh) (tracked). Install the thin `ask()` wrapper with [`scripts/install-shell-aliases.sh`](../scripts/install-shell-aliases.sh) (both `init_*_session.sh` call it). Do **not** hand-edit the managed block in `~/.bash_aliases`.

## Why "ask"

Canonical backronym: **A**gent**S**tac**K**. Short, memorable, and broader-appeal than its predecessor "ass" (**A**gent**S**tart**S**tack).

Performs local-sync from the matching session clone (Claude or Grok) into the canonical local repo (`CANONICAL_LOCAL_REPO` in host `.agentstack.env`; defaults to the repo root). **Pwd-oriented:** `cd` to the canonical repo, then run `ask sync` or `ask up` -- no repo-name argument. `ask sync`, `ask up`, `ask publish`, and `ask adopt` are **canonical-only**: they refuse to run from an agent session clone (see [Guards](#guards)).

**Canonical entry:** [`scripts/ask.sh`](../scripts/ask.sh) (tracked), with implementation in [`scripts/lib/ask-aliases.sh`](../scripts/lib/ask-aliases.sh). After `install-shell-aliases.sh`, your shell defines only a thin `ask()` wrapper that runs `bash scripts/ask.sh`.

Retired names: `s2s`, `land`, `s2ps`, `s2is`, `push`, `ass push`.

## Usage

```bash
ask                 # main help menu
ask help            # same as bare ask
ask sync            # local-sync handoff (pwd: canonical or session clone)
ask sync -f         # handoff only from a post-last-ask session clone
ask sync --stashes  # opt in: prompt to move canonical stashes to session clone
ask sync --from-session-clone=1  # session clone #1 wins over canonical (prompts)
ask sync all        # align every session clone behind canonical
ask sync all --dry-run
ask adopt           # make an agent-created worktree ask-aware (write env + align)
ask adopt --grok    # force Grok (overrides path/marker inference)
ask adopt --claude  # force Claude Code
ask discover        # list agent worktrees for this repo + adopt status
ask discover --adopt  # adopt every unadopted worktree found
# ask does NOT create worktrees. grok/claude create their own under
# ~/.grok/worktrees and ~/.claude/worktrees; adopt/discover make them ask-aware.
ask drop            # archive all session clones except #1 (collapse into one)
ask drop <n>        # archive and remove session clone #n (see ask list)
ask drop <src>      # from consumer clone: copy generic work upstream
ask status          # ahead/behind origin/main for canonical and session clones
ask info <n>        # plain-language summary for session #n (from ask status)
ask list            # session clones for canonical pwd (by origin URL)
ask up              # git push origin main from canonical (no handoff)
ask up --sync       # ask sync, then git push origin main
ask up --sync -f    # as ask sync -f, then push
ask up --sync --stashes  # as ask sync --stashes, then push
ask up trim         # consolidate and prune stale session clones
ask publish         # ask up --sync agentstack, then bump .agentstack in consumers
ask help            # main menu (direct subcommands only)
ask help sync       # detailed sync help (external file: docs/help/ask-sync.txt)
ask sync help       # same as ask help sync
ask sync all help
ask up help
ask up trim help
ask publish help
```

**`ask`** -- show the main help menu (direct subcommands only). Nested commands
(`sync all`, `up trim`) and per-command flags appear in their own
help files under `docs/help/`. Structure: [cli-help.md](cli-help.md).

Same pattern as iotstack (`iotstack <command> help`, files in `docs/help/`).

**`ask sync`** -- local-sync handoff: session clone -> canonical local repo. Human reviews before publishing.
Before handoff, **auto-syncs** any session clone behind canonical (no prompt), checks that
canonical is not behind `origin/main` (prompts to ff-only merge if it is), then picks the
session clone **farthest ahead of canonical** for handoff. Prints **pwd**, canonical, every
session clone (ahead/behind canonical), and which clone is selected.

**`ask up`** -- publish canonical to `origin/main` (`git push origin main`). Does **not** local-sync by itself. Agents never run `ask up` themselves. Refuses if `origin` is not SSH (`git@...`/`ssh://...`) -- see [submodule-integration.md](submodule-integration.md#agentstackenv).

**`ask up --sync`** -- full human handoff in one step: `ask sync`, then publish to `origin/main`. This is what plain `ask up` used to do before `--sync` was split out.

**`-f` / `--force`** (on `ask sync` / `ask up --sync`) -- among session clones for the repo, ignore any initialized **before** the last successful `ask` (tracked in the canonical repo as `.git/agentstack-ask-last`). Among the remaining clones, pick the one **farthest ahead of canonical** (tie: newest commit on `main`). Use when you started a fresh session after the previous ask and an older session clone still exists on disk. Requires `--sync` on `ask up` (these flags configure the handoff step).

**`--stashes`** -- opt in to canonical stash prompts during handoff. Works with `ask sync` and `ask up --sync` (e.g. `ask sync --stashes`, `ask up --sync --stashes`, `ask sync -f --stashes`). Requires `--sync` on `ask up`.

**`--from-session-clone=<n>`** -- make session clone `#n` (numbered as in `ask list` / `ask status`) win over canonical. Use it when history was rewritten in the clone on purpose, e.g. commits squashed after they were already synced. Plain `ask sync` treats canonical as authoritative and would rebase the clone back onto the old commits.

- Unpublished canonical commits that the clone lacks are **removed** from canonical `main`. Commits already on `origin/main` are never removed: it refuses if the clone does not contain them.
- It lists the commits removed and added plus the file changes, then prompts (default no). Without a tty it aborts.
- It refuses if canonical has uncommitted changes. Uncommitted work in the clone is not included; it warns.
- The old `main` is kept in canonical as branch `ask-replaced/<timestamp>`, and the undo command is printed. Delete the branch when you no longer need it.
- Other session clones are moved to the new `main` with only their own commits, so the removed commits do not return on the next `ask sync`. Any clone that cannot be moved is reported.

Cannot be combined with `-f` or `--stashes`. On `ask up` it requires `--sync`.

**`ask publish`** -- template publish plus submodule refresh and bump. Run only from the agentstack canonical local repo (not a session clone, not another repo). It **first runs `ask discover --adopt`** (best-effort) so any agent-created worktree for this repo is adopted and its work rides along in the handoff. Then it local-syncs and pushes agentstack, then for every host canonical local repo whose `.gitmodules` references `farscapian/agentstack`:

- **No in-flight session clone** -- `git submodule update --remote` to see the delta it would adopt. If that delta is **action-free** (no `CONSUMER-ACTION:` in any producer commit), **auto-commit** the bump (`Bump .agentstack to <sha>`) and `git push origin main`. If the delta **carries a `CONSUMER-ACTION:`**, do **not** auto-commit (a blind pointer move would skip the actions) -- restore the submodule and report the consumer under "need agent (actions)" so an agent session reconciles it. That deferral is not left to chance: the next `init_*_session.sh` for the consumer detects the behind-remote action-bearing delta and **drops the `.agentstack-bump` watch file**, so its pre-commit reminder keeps resurfacing on every commit until the agent reconciles -- a persistent nudge, not a commit blocker (see [workflow.md](workflow.md#the-agentstack-bump-watch-file)). Unchanged consumers report "already current".
- **In-flight session clone(s)** -- uncommitted changes, or commits ahead of `local-sync/main`. Auto-committing the canonical bump would turn an in-flight clone's next `ask` into a non-fast-forward, so canonical is left untouched. Instead `ask publish` drops a gitignored **`.agentstack-bump` watch file** in every clone of that consumer (see [The .agentstack-bump watch file](workflow.md#the-agentstack-bump-watch-file)). The bump then **rides along**: the agent applies the submodule update on its next commit, and the bump reaches canonical via that agent's normal `ask` (a fast-forward). Other clones find canonical already current on their next align and just clear the flag.

The loop is per-consumer resilient: one failure (update, commit, or push) is logged and counted but does not abort the rest. A summary line reports `bumped / already current / flagged (in-flight) / need agent (actions) / trim-skipped / failed`.

**Conventions**

| Item | Path |
|------|------|
| Canonical local repo | `CANONICAL_LOCAL_REPO` in `.agentstack.env` (defaults to the repo root) |
| Project-roots search | `AGENTSTACK_PROJECT_ROOTS` (colon-separated dirs holding `<name>/`) |
| Session clones | `~/.claude/worktrees/<name>/*` |
| | `~/.grok/worktrees/<name>/*` |

Session clones are matched by `origin` URL so repos cannot cross-contaminate. Handoff selects the clone **farthest ahead of canonical** (tie: newest commit on `main`). Session clones must never stay behind canonical -- `ask sync` auto-syncs them before handoff; use `ask sync all` to align every clone manually from canonical pwd. Canonical must not lag `origin/main`; `ask sync` warns and prompts to ff-only merge if it does.

## Guards

`ask sync`, `ask up`, `ask publish`, and `ask adopt` refuse to run with pwd inside an agent
session clone (`~/.claude/worktrees/*`, `~/.grok/worktrees/*`) -- these are human-only
commands, run from the canonical local repo. `ask up trim` is exempt (see
[ask up trim](#ask-up-trim-consolidate-and-prune)); read-only commands (`status`, `info`,
`list`, `discover`, `drop`) also work from a session clone.

`ask sync` refuses to run while long-running tools are active on the canonical local repo (local-sync updates its working tree via `receive.denyCurrentBranch = updateInstead`):

| Repo | Blocks while |
|------|----------------|
| iotstack | `iotstack` / `iotstack.sh` running |
| printstack | `printstack` / `printstack.sh` running |
| wrtstack | `wrtstack (build|flash)` running |

To add a guard for a new project, extend `_ask_guard_active_sessions` in `scripts/lib/ask-aliases.sh` (see Source below).

## Workflow

1. Agent commits in session clone
2. Human reviews (optional): `ask sync` local-syncs with the canonical local repo
3. Human publishes: `git push origin main` from the canonical local repo (`ask up`), or combine steps 2-3: `ask up --sync`

Agents never run `ask sync` or `ask up` unless the human explicitly asks -- and cannot run
them (nor `ask publish` / `ask adopt`) from inside their own session clone regardless; see
[Guards](#guards).

See [workflow.md](workflow.md) for session align, agent clone paths, and full git policy.

## ask drop (upstream copy)

`ask drop <src> [<dest>]` -- from a **consumer** session clone, copy a generic feature or doc that belongs upstream in agentstack into agentstack's **latest session clone** (newest by commit, discovered by origin URL), so it can be committed there and flow upstream instead of being forked into the consumer. It implements the "originate upstream, don't fork" rule in [workflow.md](workflow.md).

- Distinct from `ask drop <n>` (archive session clone by index). Upstream mode is selected when the first argument is not a plain integer.
- Runs **only** from a consumer session clone (under `AGENT_SESSION_CLONE_PARENT`, with a `.agentstack` submodule). Refuses from a canonical repo or from agentstack's own clone.
- `<dest>` defaults to `<src>`'s path relative to the consumer clone root.
- Copy-only: it does not edit the consumer or commit in the agentstack clone. After it copies, review + commit in the agentstack clone and hand off with `ask sync`; if `<src>` was a fork created in the consumer, delete it there.
- Stamps `Dropit-Id: <session-guid>` on single-file drops (when missing) and appends to `.agentstack-dropits` in the consumer. See [Dropit + GUID](workflow.md#dropit--guid-traceable-upstream-handoff) in `workflow.md`.

## ask up trim (consolidate and prune)

`ask up trim` **consolidates and prunes** stale agent **session clones** for a consumer.
**Consolidate** rolls uncommitted work from older clones into the newest kept clone
(unless `--no-rollover`). **Prune** archives each stale clone as a verified `.tar.gz`,
then removes the source directory. Clones with commits not yet handed off to
canonical (unlanded) are **kept** and reported for cherry-pick; clones whose work
is already in canonical are prunable even before canonical is pushed to `origin`.

**HARD RULE:** session clones may only be removed after archive (see [workflow.md](workflow.md)
HARD RULES). `ask drop` and `ask up trim` are the **only** supported removal paths -- never
`rm -rf` a session clone by hand.

```bash
ask up trim                 # consumer inferred from pwd
ask up trim iotstack        # named consumer
ask up trim --all           # every configured consumer
ask up trim --dry-run       # plan only (never removes clones)
ask up trim --yes           # skip confirmation prompt
ask up trim --keep-latest 2 # keep two newest clones
```

Run from **canonical** or a **session clone**. Trim discovers every session clone for that
consumer, builds a **kept set** (`--keep-latest N` by mtime, plus the pwd clone when
applicable), and picks a **rollover target** (newest mtime in the kept set). Dirty work from
stale clones is rolled into the rollover target, then stale clones are archived and removed.
Before acting, it prints **pwd**, the **canonical** repo, each session clone (HEAD,
behind-canonical, dirty/unlanded), tarball destinations, and a **keep/prune plan**. Archives
and removals run only after `--yes` or an interactive `y` (not on `--dry-run`).

`ask publish` calls `ask up trim --yes` for each consumer as its final step (opt out with `ASK_PUBLISH_AUTOTRIM=0` in `.agentstack.env`; legacy `ASK_UP_ALL_AUTOTRIM=0`, `ASS_PUBLISH_AUTOTRIM=0`, and `ASS_UP_ALL_AUTOTRIM=0` still honored). Set `AGENTSTACK_CLONE_ARCHIVE_DIR` to control where tarballs land (e.g. `~/.iotstack/archives/agent_clones`).

## ask list (session clones)

Lists every agent session clone for the project, discovered by **git origin URL**
(not folder name). Run from the **canonical** repo:

```bash
ask list
```

Shows agent kind (`grok` / `claude` from `.git/agentstack-session-agent`), `HEAD`,
commits **behind canonical**, and path (`~` shortens `$HOME`). Newest clone first;
the primary (newest) clone is marked **`1*`**, and the numeric index (`1`, `2`,
`3`, ...) is the argument for `ask drop` / `ask info`. Use `ask status` for
ahead/behind counts vs `origin/main`.

## ask sync all (align clones to canonical)

After you commit or `ask up` from the **canonical** repo, run `ask sync all` to pull
those commits into every session clone that is **behind canonical**. Run from the
canonical local repo:

```bash
ask sync all
ask sync all --dry-run    # plan only
```

For each clone discovered by origin URL:

- **Behind canonical** -- fast-forwards when the clone has no local commits, or
  rebases onto `local-sync/main` when it has diverged (agent commits not yet handed off).
- **Already aligned (0 behind)** -- skipped.
- **Dirty** -- auto-committed first (`auto-commit-session-work.sh`), then synced if still behind.

Use after publishing from canonical so active agent sessions pick up your changes
without re-running `init_*_session.sh` (which hard-resets). See also
[Re-align before committing](workflow.md#re-align-before-committing-mandatory) for
per-clone fast-forward during a session.

## ask status (agent session clones)

`ask status` lists **agent session clones only** (newest commit on `main` first;
ties — e.g. all clones aligned to the same canonical HEAD — break by newest session) — not canonical.
Each row shows ahead/behind vs **canonical/main**, then vs **`origin/main`**. Reference
SHAs appear in the table group-title row (`canonical (SHA) --> origin/main (SHA)`).
Session **#1** shows **`-->`** after **wip** (local-sync handoff to canonical). Run from
the canonical repo or any session clone (pwd-oriented).

`ask status` is **read-only** -- it never local-syncs. Run `ask sync` yourself when
you want to land agent work to canonical before reporting.

```bash
ask status
```

| Column | Meaning |
|--------|---------|
| **#** | `1*` = primary (newest) clone, the rollover target; `^` = rolls into #1 on trim/drop (`ask list` has numeric index for `ask drop`) |
| **agent** | `grok` / `claude` from `.git/agentstack-session-agent` |
| **wip** | Uncommitted work not yet in canonical: `-` (clean) or `dirty` |
| **-->** (after wip) | Session **#1** local-syncs to canonical (`ask sync` handoff); blank on other rows |
| **canonical** (group title) | First ahead/behind pair vs canonical/main |
| **ahead / behind** | Under **canonical** — vs canonical/main (ref in INFO line) |
| **origin/main** (group title) | Second ahead/behind pair vs `origin/main` (SHA in group-title row) |
| **ahead / behind** | Under **origin/main** — vs `origin/main` |
| **path** | Clone directory (`~` shortens `$HOME`) |

Example: a clone at **1 ahead** of canonical has one commit waiting for `ask` / `ask up`.

## ask info (session summary)

`ask info <n>` prints a short plain-language summary (1-2 paragraphs, no `[INFO]` tags) for
session clone **`n`** -- same index as the `#` column in `ask status`. Paragraph one covers
agent kind, init time, HEAD, sync position vs canonical and `origin/main`, and whether the
worktree is clean. Paragraph two appears when needed: commit subjects not yet in canonical,
and/or a dirty-work analysis (file counts, diff size, largest edited paths).

```bash
ask status
ask info 2
```

## Session titles (ask list)

`ask list` shows the **agent session title** for each clone in its own column:

- **grok** -- `session_summary` from the newest `~/.grok/sessions/<clone>/<uuid>/summary.json`.
- **claude** -- the latest `ai-title` from the Claude Code session that edited the clone
  (located by scanning `~/.claude/projects/*/*.jsonl` for the clone path; every
  the agent's claude session edits its worktree by absolute path, so the match is exact).

The full title is shown, word-wrapped onto continuation lines (indented under the
title column) when it is longer than the column. `ask status` does **not** show
the title -- use `ask list` for titles. Note the claude `ai-title` is generated by
Claude Code and refreshes only periodically, so it can lag the latest work.

## ask drop (archive session clones)

`ask drop` archives and removes session clones from the **canonical** repo. Same
archive-first HARD RULE as `ask up trim` -- if archiving or verification fails, the clone
is left in place. Dirty work rolls into another session clone when one exists; refuses
unlanded commits. **Refuses clones with an active grok or Claude session** (detected via
running `grok --resume` for that workspace, or a `claude` process with cwd in the clone) --
quit or close the agent session first.

Two additional safety guards (the cwd check above can miss a session run from
canonical, so these do not rely on it):

- **Primary / pwd guard:** `ask drop <n>` refuses to remove the **primary** clone
  (`#1`, the `1*` active rollover target) or the clone at your current **pwd**
  unless you pass **`--force`** (`-f`). Bare `ask drop` likewise skips the pwd clone
  without `--force`.
- **Last-session prompt:** dropping the **last remaining** agent session clone for
  the repo **always** prompts and proceeds only on an explicit `y` -- even with
  `--force` -- since no session clone would remain.

```bash
ask drop                  # archive all clones except #1 (collapse into one)
ask list                  # see # column
ask drop 2                # archive and remove clone #2
ask drop 1 --force        # drop the primary/pwd clone (override the guard)
```

Bare `ask drop` keeps session clone **#1** (newest commit on `main`) and archives every
other clone, rolling dirty work into #1. Prompts for confirmation when removing more than
one clone.

From a **consumer** session clone, `ask drop <src> [<dest>]` copies generic work upstream
into agentstack (see `docs/help/ask-drop.txt`).

## Source

The functions and aliases live in the tracked canonical file
[`scripts/lib/ask-aliases.sh`](../scripts/lib/ask-aliases.sh) -- `_ask_*` helpers and command
functions (`ask`, `ask_up`, `ask_up_trim`, `ask_publish`, `ask_adopt`,
`ask_discover`, `ask_status`, `ask_info`, `ask_list`, `ask_sync`, `ask_sync_all`,
`ask_drop`).
[`scripts/ask.sh`](../scripts/ask.sh) is the subcommand router.

Install / update the thin `ask()` wrapper in your shell:

```bash
scripts/install-shell-aliases.sh
source ~/.bashrc
```

The managed block in `~/.bash_aliases` defines only `ask() { bash "${AGENTSTACK_ASK_CLI}" "$@"; }`.
All logic stays in the repo. Never hand-edit the managed block.
