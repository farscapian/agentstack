# agentstack -- local-sync with canonical local repo

Human-side helper for the AI git workflow step **local-sync** (session clone -> canonical local repo via the `local-sync` remote). Agents commit in the session clone; the human runs `agentstack sync` to local-sync with the canonical local repo, reviews, then `git push origin main`. Bare `agentstack` shows the main help menu.

**Canonical source:** [`agentstack.sh`](../agentstack.sh) and [`scripts/lib/agentstack-aliases.sh`](../scripts/lib/agentstack-aliases.sh) (tracked). Install the thin `agentstack()` wrapper with [`scripts/install-shell-aliases.sh`](../scripts/install-shell-aliases.sh) (both `init_*_session.sh` call it). Do **not** hand-edit the managed block in `~/.bash_aliases`.

## Name and alias

The command is named after the project. `agent` is a shell alias for it: `agent sync` is `agentstack sync`. The alias exists only in interactive shells; scripts should call `agentstack.sh`. If another tool installs an `agent` binary, the alias hides it at the prompt (use `command agent` to reach the binary).

Performs local-sync from the matching session clone (Claude or Grok) into the canonical local repo (`CANONICAL_LOCAL_REPO` in host `.agentstack.env`; defaults to the repo root). **Pwd-oriented:** `cd` to the canonical repo, then run `agentstack sync` or `agentstack up` -- no repo-name argument. `agentstack sync`, `agentstack up`, `agentstack publish`, and `agentstack adopt` are **canonical-only**: they refuse to run from an agent session clone (see [Guards](#guards)).

**Canonical entry:** [`agentstack.sh`](../agentstack.sh) (tracked), with implementation in [`scripts/lib/agentstack-aliases.sh`](../scripts/lib/agentstack-aliases.sh). After `install-shell-aliases.sh`, your shell defines only a thin `agentstack()` wrapper that runs `bash agentstack.sh`.

Retired names: `s2s`, `land`, `s2ps`, `s2is`, `push`, `ass push`, `ask` (formerly `nut`, then `ass`).

## Usage

```bash
agentstack                 # main help menu
agentstack help            # same as bare agentstack
agentstack sync            # local-sync handoff (pwd: canonical or session clone)
agentstack sync -f         # handoff only from a post-last-sync session clone
agentstack sync --stashes  # opt in: prompt to move canonical stashes to session clone
agentstack sync --session-clone=1  # session clone #1 wins over canonical (prompts)
agentstack sync all        # align every session clone behind canonical
agentstack sync all --dry-run
agentstack new             # create the shared clone ~/.agentstack/clones/<repo> (once)
agentstack new <branch> --claude  # session branch + worktree in it (or --grok)
agentstack adopt           # make an agent-created worktree agentstack-aware (write env + align)
agentstack adopt --grok    # force Grok (overrides path/marker inference)
agentstack adopt --claude  # force Claude Code
agentstack discover        # list agent worktrees for this repo + adopt status
agentstack discover --adopt  # adopt every unadopted worktree found
# adopt/discover are for worktrees grok/claude created themselves under
# ~/.grok/worktrees and ~/.claude/worktrees; 'agentstack new' sessions need neither.
agentstack drop            # archive all session clones except #1 (collapse into one)
agentstack drop <n>        # archive and remove session clone #n (see agentstack list)
agentstack drop <src>      # from consumer clone: copy generic work upstream
agentstack status          # ahead/behind origin/main for canonical and session clones
agentstack info <n>        # plain-language summary for session #n (from agentstack status)
agentstack list            # session clones for canonical pwd (by origin URL)
agentstack up              # git push origin main from canonical (no handoff)
agentstack up --sync       # agentstack sync, then git push origin main
agentstack up --sync -f    # as agentstack sync -f, then push
agentstack up --sync --stashes  # as agentstack sync --stashes, then push
agentstack up trim         # consolidate and prune stale session clones
agentstack publish         # agentstack up --sync agentstack, then bump .agentstack in consumers
agentstack help            # main menu (direct subcommands only)
agentstack help sync       # detailed sync help (external file: docs/help/agentstack-sync.txt)
agentstack sync help       # same as agentstack help sync
agentstack sync all help
agentstack up help
agentstack up trim help
agentstack publish help
```

**`agentstack`** -- show the main help menu (direct subcommands only). Nested commands
(`sync all`, `up trim`) and per-command flags appear in their own
help files under `docs/help/`. Structure: [cli-help.md](cli-help.md).

Files live in `docs/help/` (see [cli-help.md](cli-help.md)).

**`agentstack sync`** -- local-sync handoff: session clone -> canonical local repo. Human reviews before publishing.
Before handoff, **auto-syncs** any session clone behind canonical (no prompt), checks that
canonical is not behind `origin/main` (prompts to ff-only merge if it is), then picks the
session clone **farthest ahead of canonical** for handoff. Prints **pwd**, canonical, every
session clone (ahead/behind canonical), and which clone is selected.

**`agentstack up`** -- publish canonical to `origin/main` (`git push origin main`). Does **not** local-sync by itself. Agents never run `agentstack up` themselves. Refuses if `origin` is not SSH (`git@...`/`ssh://...`) -- see [submodule-integration.md](submodule-integration.md#agentstackenv).

**`agentstack up --sync`** -- full human handoff in one step: `agentstack sync`, then publish to `origin/main`. This is what plain `agentstack up` used to do before `--sync` was split out.

**`-f` / `--force`** (on `agentstack sync` / `agentstack up --sync`) -- among session clones for the repo, ignore any initialized **before** the last successful `agentstack sync` (tracked in the canonical repo as `.git/agentstack-ask-last`). Among the remaining clones, pick the one **farthest ahead of canonical** (tie: newest `HEAD` commit), merges its checked-out branch into its clone's `main`, and pushes that `main`. A merge conflict stops the handoff with canonical unchanged. Each run lands one session. Use when you started a fresh session after the previous agentstack and an older session clone still exists on disk. Requires `--sync` on `agentstack up` (these flags configure the handoff step).

**`--stashes`** -- opt in to canonical stash prompts during handoff. Works with `agentstack sync` and `agentstack up --sync` (e.g. `agentstack sync --stashes`, `agentstack up --sync --stashes`, `agentstack sync -f --stashes`). Requires `--sync` on `agentstack up`.

**`--session-clone=<n>`** -- make session clone `#n` (numbered as in `agentstack list` / `agentstack status`) win over canonical. Use it when history was rewritten in the clone on purpose, e.g. commits squashed after they were already synced. Plain `agentstack sync` treats canonical as authoritative and would rebase the clone back onto the old commits.

- Unpublished canonical commits that the clone lacks are **removed** from canonical `main`. Commits already on `origin/main` are never removed: it refuses if the clone does not contain them.
- It lists the commits removed and added plus the file changes, then prompts (default no). Without a tty it aborts.
- It refuses if canonical has uncommitted changes. Uncommitted work in the clone is not included; it warns.
- The old `main` is kept in canonical as branch `agentstack-replaced/<timestamp>`, and the undo command is printed. Delete the branch when you no longer need it.
- Other session clones are moved to the new `main` with only their own commits, so the removed commits do not return on the next `agentstack sync`. Any clone that cannot be moved is reported.

Cannot be combined with `-f` or `--stashes`. On `agentstack up` it requires `--sync`.

**`agentstack publish`** -- template publish plus submodule refresh and bump. Run only from the agentstack canonical local repo (not a session clone, not another repo). It **first runs `agentstack discover --adopt`** (best-effort) so any agent-created worktree for this repo is adopted and its work rides along in the handoff. Then it local-syncs and pushes agentstack, then for every host canonical local repo whose `.gitmodules` references `farscapian/agentstack`:

- **No in-flight session clone** -- `git submodule update --remote` to see the delta it would adopt. If that delta is **action-free** (no `CONSUMER-ACTION:` in any producer commit), **auto-commit** the bump (`Bump .agentstack to <sha>`) and `git push origin main`. If the delta **carries a `CONSUMER-ACTION:`**, do **not** auto-commit (a blind pointer move would skip the actions) -- restore the submodule and report the consumer under "need agent (actions)" so an agent session reconciles it. That deferral is not left to chance: the next `init_*_session.sh` for the consumer detects the behind-remote action-bearing delta and **drops the `.agentstack-bump` watch file**, so its pre-commit reminder keeps resurfacing on every commit until the agent reconciles -- a persistent nudge, not a commit blocker (see [workflow.md](workflow.md#the-agentstack-bump-watch-file)). Unchanged consumers report "already current".
- **In-flight session clone(s)** -- uncommitted changes, or commits ahead of `local-sync/main`. Auto-committing the canonical bump would turn an in-flight clone's next `agentstack sync` into a non-fast-forward, so canonical is left untouched. Instead `agentstack publish` drops a gitignored **`.agentstack-bump` watch file** in every clone of that consumer (see [The .agentstack-bump watch file](workflow.md#the-agentstack-bump-watch-file)). The bump then **rides along**: the agent applies the submodule update on its next commit, and the bump reaches canonical via that agent's normal `agentstack` (a fast-forward). Other clones find canonical already current on their next align and just clear the flag.

The loop is per-consumer resilient: one failure (update, commit, or push) is logged and counted but does not abort the rest. A summary line reports `bumped / already current / flagged (in-flight) / need agent (actions) / failed`.

**Conventions**

| Item | Path |
|------|------|
| Canonical local repo | `CANONICAL_LOCAL_REPO` in `.agentstack.env` (defaults to the repo root) |
| Project-roots search | `AGENTSTACK_PROJECT_ROOTS` (colon-separated dirs holding `<name>/`) |
| Shared clone (one per repo, stays on `main`) | `~/.agentstack/clones/<name>` |
| Sessions | `~/.agentstack/worktrees/<name>/<branch>` |
| Agent-created sessions | `~/.claude/worktrees/<name>/*` |
| | `~/.grok/worktrees/<name>/*` |

Session clones are matched by `origin` URL so repos cannot cross-contaminate. Handoff selects the clone **farthest ahead of canonical** (tie: newest commit on `main`). Session clones must never stay behind canonical -- `agentstack sync` auto-syncs them before handoff; use `agentstack sync all` to align every clone manually from canonical pwd. Canonical must not lag `origin/main`; `agentstack sync` warns and prompts to ff-only merge if it does.

## Guards

`agentstack sync`, `agentstack up`, `agentstack publish`, and `agentstack adopt` refuse to run with pwd inside an agent
session clone (anything under `AGENT_SESSION_CLONE_PARENT`) -- these are human-only
commands, run from the canonical local repo. `agentstack up trim` is exempt (see
[agentstack up trim](#agentstack-up-trim-consolidate-and-prune)); read-only commands (`status`, `info`,
`list`, `discover`, `drop`) also work from a session clone.

`agentstack sync` refuses to run while long-running tools are active on the canonical local repo (local-sync updates its working tree via `receive.denyCurrentBranch = updateInstead`).

The guard reads `ACTIVE_GUARD_PGREP` from the consumer_repo's canonical `.agentstack.env` and blocks while `pgrep -af` matches it. Example:

```bash
ACTIVE_GUARD_PGREP='consumer_repo (build|flash)'
```

Unset or empty means no guard. `agentstack up trim` applies the same check (skip, not fail).

## Workflow

1. Agent commits in session clone
2. Human reviews (optional): `agentstack sync` local-syncs with the canonical local repo
3. Human publishes: `git push origin main` from the canonical local repo (`agentstack up`), or combine steps 2-3: `agentstack up --sync`

Agents never run `agentstack sync` or `agentstack up` unless the human explicitly asks -- and cannot run
them (nor `agentstack publish` / `agentstack adopt`) from inside their own session clone regardless; see
[Guards](#guards).

See [workflow.md](workflow.md) for session align, agent clone paths, and full git policy.

## agentstack drop (upstream copy)

`agentstack drop <src> [<dest>]` -- from a **consumer** session clone, copy a generic feature or doc that belongs upstream in agentstack into agentstack's **latest session clone** (newest by commit, discovered by origin URL), so it can be committed there and flow upstream instead of being forked into the consumer. It implements the "originate upstream, don't fork" rule in [workflow.md](workflow.md).

- Distinct from `agentstack drop <n>` (archive session clone by index). Upstream mode is selected when the first argument is not a plain integer.
- Runs **only** from a consumer session clone (under `AGENT_SESSION_CLONE_PARENT`, with a `.agentstack` submodule). Refuses from a canonical repo or from agentstack's own clone.
- `<dest>` defaults to `<src>`'s path relative to the consumer clone root.
- Copy-only: it does not edit the consumer or commit in the agentstack clone. After it copies, review + commit in the agentstack clone and hand off with `agentstack sync`; if `<src>` was a fork created in the consumer, delete it there.
- Stamps `Dropit-Id: <session-guid>` on single-file drops (when missing) and appends to `.agentstack-dropits` in the consumer. See [Dropit + GUID](workflow.md#dropit--guid-traceable-upstream-handoff) in `workflow.md`.

## agentstack up trim (consolidate and prune)

`agentstack up trim` **consolidates and prunes** stale agent **session clones** for a consumer.
**Consolidate** rolls uncommitted work from older clones into the newest kept clone
(unless `--no-rollover`). **Prune** archives each stale clone as a verified `.tar.gz`,
then removes the source directory. Clones with commits not yet handed off to
canonical (unlanded) are **kept** and reported for cherry-pick; clones whose work
is already in canonical are prunable even before canonical is pushed to `origin`.

**HARD RULE:** session clones may only be removed after archive (see [workflow.md](workflow.md)
HARD RULES). `agentstack drop` and `agentstack up trim` are the **only** supported removal paths -- never
`rm -rf` a session clone by hand.

```bash
agentstack up trim                 # consumer inferred from pwd
agentstack up trim consumer_repo   # named consumer
agentstack up trim --all           # every configured consumer
agentstack up trim --dry-run       # plan only (never removes clones)
agentstack up trim --yes           # skip confirmation prompt
agentstack up trim --keep-latest 2 # keep two newest clones
```

Run from **canonical** or a **session clone**. Trim discovers every session clone for that
consumer, builds a **kept set** (`--keep-latest N` by mtime, plus the pwd clone when
applicable), and picks a **rollover target** (newest mtime in the kept set). Dirty work from
stale clones is rolled into the rollover target, then stale clones are archived and removed.
Before acting, it prints **pwd**, the **canonical** repo, each session clone (HEAD,
behind-canonical, dirty/unlanded), tarball destinations, and a **keep/prune plan**. Archives
and removals run only after `--yes` or an interactive `y` (not on `--dry-run`).

agentstack itself never reads a consumer's `.agentstack.env`. `agentstack publish` therefore does not trim consumer clones, and `agentstack up trim --all` / `agentstack up trim <consumer>` are refused with pwd inside the agentstack repo; run `agentstack up trim` from the consumer. `AGENTSTACK_PUBLISH_AUTOTRIM` (and its `ASK_*` / `ASS_*` predecessors) no longer has any effect. Set `AGENTSTACK_CLONE_ARCHIVE_DIR` to control where tarballs land (e.g. `~/.consumer_repo/archives/agent_clones`).

## agentstack list (session clones)

Lists every agent session clone for the project, discovered by **git origin URL**
(not folder name). Run from the **canonical** repo:

```bash
agentstack list
```

Shows agent kind (`grok` / `claude` from `.git/agentstack-session-agent`), `HEAD`,
commits **behind canonical**, and path (`~` shortens `$HOME`). Newest clone first;
the primary (newest) clone is marked **`1*`**, and the numeric index (`1`, `2`,
`3`, ...) is the argument for `agentstack drop` / `agentstack info`. Use `agentstack status` for
ahead/behind counts vs `origin/main`.

## agentstack sync all (align clones to canonical)

After you commit or `agentstack up` from the **canonical** repo, run `agentstack sync all` to pull
those commits into every session clone that is **behind canonical**. Run from the
canonical local repo:

```bash
agentstack sync all
agentstack sync all --dry-run    # plan only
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

## agentstack status (agent session clones)

`agentstack status` lists **agent session clones only** (newest commit on `main` first;
ties — e.g. all clones aligned to the same canonical HEAD — break by newest session) — not canonical.
Each row shows ahead/behind vs **canonical/main**, then vs **`origin/main`**. Reference
SHAs appear in the table group-title row (`canonical (SHA) --> origin/main (SHA)`).
Session **#1** shows **`-->`** after **wip** (local-sync handoff to canonical). Run from
the canonical repo or any session clone (pwd-oriented).

`agentstack status` is **read-only** -- it never local-syncs. Run `agentstack sync` yourself when
you want to land agent work to canonical before reporting.

```bash
agentstack status
```

| Column | Meaning |
|--------|---------|
| **#** | `1*` = primary (newest) clone, the rollover target; `^` = rolls into #1 on trim/drop (`agentstack list` has numeric index for `agentstack drop`) |
| **agent** | `grok` / `claude` from `.git/agentstack-session-agent` |
| **wip** | Uncommitted work not yet in canonical: `-` (clean) or `dirty` |
| **-->** (after wip) | Session **#1** local-syncs to canonical (`agentstack sync` handoff); blank on other rows |
| **canonical** (group title) | First ahead/behind pair vs canonical/main |
| **ahead / behind** | Under **canonical** — vs canonical/main (ref in INFO line) |
| **origin/main** (group title) | Second ahead/behind pair vs `origin/main` (SHA in group-title row) |
| **ahead / behind** | Under **origin/main** — vs `origin/main` |
| **path** | Clone directory (`~` shortens `$HOME`) |

Example: a clone at **1 ahead** of canonical has one commit waiting for `agentstack up`.

## agentstack info (session summary)

`agentstack info <n>` prints a short plain-language summary (1-2 paragraphs, no `[INFO]` tags) for
session clone **`n`** -- same index as the `#` column in `agentstack status`. Paragraph one covers
agent kind, init time, HEAD, sync position vs canonical and `origin/main`, and whether the
worktree is clean. Paragraph two appears when needed: commit subjects not yet in canonical,
and/or a dirty-work analysis (file counts, diff size, largest edited paths).

```bash
agentstack status
agentstack info 2
```

## Session titles (agentstack list)

`agentstack list` shows the **agent session title** for each clone in its own column:

- **grok** -- `session_summary` from the newest `~/.grok/sessions/<clone>/<uuid>/summary.json`.
- **claude** -- the latest `ai-title` from the Claude Code session that edited the clone
  (located by scanning `~/.claude/projects/*/*.jsonl` for the clone path; every
  the agent's claude session edits its worktree by absolute path, so the match is exact).

The full title is shown, word-wrapped onto continuation lines (indented under the
title column) when it is longer than the column. `agentstack status` does **not** show
the title -- use `agentstack list` for titles. Note the claude `ai-title` is generated by
Claude Code and refreshes only periodically, so it can lag the latest work.

## agentstack drop (archive session clones)

`agentstack drop` archives and removes session clones from the **canonical** repo. Same
archive-first HARD RULE as `agentstack up trim` -- if archiving or verification fails, the clone
is left in place. Dirty work rolls into another session clone when one exists; refuses
unlanded commits. **Refuses clones with an active grok or Claude session** (detected via
running `grok --resume` for that workspace, or a `claude` process with cwd in the clone) --
quit or close the agent session first.

Two additional safety guards (the cwd check above can miss a session run from
canonical, so these do not rely on it):

- **Primary / pwd guard:** `agentstack drop <n>` refuses to remove the **primary** clone
  (`#1`, the `1*` active rollover target) or the clone at your current **pwd**
  unless you pass **`--force`** (`-f`). Bare `agentstack drop` likewise skips the pwd clone
  without `--force`.
- **Last-session prompt:** dropping the **last remaining** agent session clone for
  the repo **always** prompts and proceeds only on an explicit `y` -- even with
  `--force` -- since no session clone would remain.

```bash
agentstack drop                  # archive all clones except #1 (collapse into one)
agentstack list                  # see # column
agentstack drop 2                # archive and remove clone #2
agentstack drop 1 --force        # drop the primary/pwd clone (override the guard)
```

Bare `agentstack drop` keeps session clone **#1** (newest commit on `main`) and archives every
other clone, rolling dirty work into #1. Prompts for confirmation when removing more than
one clone.

From a **consumer** session clone, `agentstack drop <src> [<dest>]` copies generic work upstream
into agentstack (see `docs/help/agentstack-drop.txt`).

## Source

The functions and aliases live in the tracked canonical file
[`scripts/lib/agentstack-aliases.sh`](../scripts/lib/agentstack-aliases.sh) -- `_agentstack_*` helpers and command
functions (`agentstack_up`, `agentstack_up_trim`, `agentstack_publish`, `agentstack_adopt`,
`agentstack_discover`, `agentstack_status`, `agentstack_info`, `agentstack_list`, `agentstack_sync`, `agentstack_sync_all`,
`agentstack_drop`).
[`agentstack.sh`](../agentstack.sh) at the repo root is the entrypoint: it parses global flags and
dispatches each subcommand to a `cmd_<name>` function. `setup.sh` only installs the shell wrapper.

Install / update the thin `agentstack()` wrapper in your shell:

```bash
scripts/install-shell-aliases.sh
source ~/.bashrc
```

The managed block in `~/.bash_aliases` defines only `agentstack() { bash "${AGENTSTACK_CLI}" "$@"; }` and `alias agent=agentstack`.
All logic stays in the repo. Never hand-edit the managed block.
