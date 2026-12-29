# Development Workflow

Generic AI agent git workflow for projects. Host projects configure identity via `.agentstack.env` at the repo root (created by `scripts/add-to-project.sh`).

## HARD RULES

These rules are non-negotiable for humans and agents working with agentstack.

1. **Never hard-reset canonical toward a session clone.** Canonical is authoritative for
   published history. Session clones align *to* canonical via `init_*_session.sh`, not the
   reverse. If canonical and a session clone diverge, use `agentstack sync` handoff (session clone ->
   canonical), never `git reset --hard` on canonical to match a session clone.

2. **All session-clone work SHALL be committed automatically.** `init_*_session.sh` runs
   `auto-commit-session-work.sh` once, after align, so agent edits are never left only in
   the working tree at session start (where a mistaken hard-reset would destroy them). For
   Claude Code, a **Stop hook** (`claude-stop-autocommit.sh`, see "Automate continuous
   commits: the Stop hook" below) runs the same auto-commit after *every* agent turn, so
   work made mid-session is covered too, not just what exists at the one-time align.

3. **Session clones must not lag canonical.** `agentstack` auto-syncs any clone behind canonical
   before handoff (no prompt). Canonical must not lag `origin/main`; `agentstack` warns and prompts
   to ff-only merge `origin/main` if it does.

4. **Session clones SHALL only be removed after archive.** The only permitted way to delete
   a session-clone directory is via `agentstack drop` or `agentstack up trim`, which create a verified
   `.tar.gz` under `AGENTSTACK_CLONE_ARCHIVE_DIR` (or the default archive path) and
   remove the source only after `tar tzf` succeeds. **Never** `rm -rf` a session clone by
   hand, and never delete a clone directory to "sync" or "clean up" canonical. If a clone
   must go, archive it first through `agentstack drop`; if the archive step fails, leave the clone in
   place.

5. **Never silently drop the last agent session.** When `agentstack drop` would remove the
   **last remaining** session clone for a canonical repo, it MUST prompt and proceed only
   on an explicit `y` (even with `--force`). It also refuses to remove the primary clone
   (`#1`/`1*`) or the pwd clone without `--force`, since the active agent session is
   almost always one of those.

## Canonical paths

Substitute `<project>` = `PROJECT_NAME`, `<display>` = `DISPLAY_NAME`, and `<canonical>` = `CANONICAL_LOCAL_REPO` from `.agentstack.env`.

| Role | Path |
|------|------|
| Canonical local repo (CLI + daily use) | `<canonical>` on branch `main` (`CANONICAL_LOCAL_REPO`; defaults to the repo root) |
| Shared agent clone | `~/.agentstack/clones/<repo>` on branch `main` (created by `agentstack new`; nobody works in it directly) |
| Agent sessions (Grok + Claude) | `~/.agentstack/worktrees/<repo>/<branch>` (created by `agentstack new <branch>`) |
| Agent-created sessions | `~/.grok/worktrees/*`, `~/.claude/worktrees/*` (adopt with `agentstack adopt`) |
| Generic agent guidance | `<repo>/docs/` |
| Project agent guidance | `<repo>/docs/` |
| CONSUMER-ACTION watermark | `<repo>/.agentstack-action-seen` (tracked; consumer only) |
| Dropit ledger | `<repo>/.agentstack-dropits` (tracked; consumer only) |

**One clone, one branch per agent.** `agentstack new` creates a single shared clone of canonical per repo. `agentstack new <branch> --claude|--grok` gives an agent its own branch in its own worktree of that clone, so agents never share a working tree. When a task is finished, the agent rebases its branch and merges it into the shared clone's `main` with plain git (see [Finish a task](#finish-a-task-rebase-then-merge)). `agentstack sync` hands that `main` to canonical.

**`agentstack` commands are for the human only.** Agents use plain git.

**Tests** run in a separate worktree with a detached `HEAD`, which agentstack ignores. See [testing.md](testing.md).

**Agent-created sessions.** Grok and Claude Code can still create their own under `~/.grok/worktrees` and `~/.claude/worktrees`: a full clone or a linked worktree of canonical. Make one agentstack-aware with **`agentstack adopt <path>`**; list unrecognized ones with **`agentstack discover`**. Handoff is not supported for linked worktrees of canonical (land their branch into canonical `main` manually).

**Matching:** `agentstack` matches a worktree to its canonical repo by **git origin URL**, searching under `AGENT_SESSION_CLONE_PARENT` (default: the four directories above). The folder name carries no meaning -- no directory-naming scheme is assumed.

- **Before testing fixes on the canonical local repo:** `git pull origin main` -- stale trees produce confusing output
- **Handoff between trees:** `origin/main` -- humans push to origin; new sessions align from the canonical local repo

## Who edits where

| Role | Edit here | Why |
|------|-----------|-----|
| Grok/Cursor agent (active session) | `<AGENT_SESSION_CLONE_PARENT>/<session-id>/` | Isolated workspace; commits without touching daily tree |
| Claude Code agent (active session) | `<AGENT_SESSION_CLONE_PARENT>/<session-id>/` | Same isolation; absolute paths only; VS Code at canonical local repo is reference |
| Human (manual work) | `<canonical>` | Primary local repo; CLI runs from here |

**Rule of thumb:** agents write their session clone; humans write the canonical local repo. Do not edit an active session clone by hand.

**Claude Code:** NEVER edit files under `<canonical>` -- use absolute paths to the session clone only.

**Agent write access:** treat the open session clone as agent-owned for the session. Avoid parallel human edits in that directory.

### Generic vs project-specific: where a change originates

Before editing, decide whether a change is **project-specific** or **generic** (useful to every project that consumes this template -- shared tooling, agent guidance, conventions, git-workflow scripts, the sanitizer, hook installers, etc.).

**A consumer-side agent must not hand-edit a generic item into the host project.** Doing so forks it: the fix lives in one consumer, drifts from the template, and never reaches the others. Instead, **advise the human to make the change in the `agentstack` template repo**, where it becomes canonical and flows to every consumer via the next submodule bump (see [The .agentstack-bump watch file](#the-agentstack-bump-watch-file)).

When you spot a generic improvement while working in a consumer project:

1. Name it and state plainly that it is project-non-specific and should originate upstream in `agentstack`, not be patched locally.
2. Do **not** apply it in the consumer repo (a local doc symptom of the upstream gap can wait for the corrected tool to flow down and sweep it).
3. Let the human carry it upstream; it returns through the normal bump, and its commit message tells you what to run (see [Acting on the bump delta](#acting-on-the-bump-delta-mandatory)).

If you have actually produced the generic content (a file or doc), use **`agentstack drop <src> [<dest>]`** from this consumer clone to copy it into agentstack's latest session clone -- where it can be reviewed, committed, and flow upstream -- instead of forking it here. Upstream `agentstack drop` runs only from a consumer session clone and never edits the consumer or the agentstack clone's history (see [agentstack.md](agentstack.md)).

#### Dropit + GUID: traceable upstream handoff

Flagging a generic improvement can go further than a verbal note: a consumer-side agent may **drop** a written spec/proposal file into an upstream `agentstack` session clone for the agent of record to implement (a "dropit"). To make the round trip traceable, the dropit carries a correlation handle.

**When a dropit occurs, the consumer agent SHALL:**

1. **Do NOT generate a new GUID** (no `uuidgen`). Reference the agent's **own session ID** -- the `<session-id>` directory name under `AGENT_SESSION_CLONE_PARENT` (recommended: the unix timestamp from session creation). That id already uniquely identifies the originating agent session, and reusing it is what lets the *same* agent recognize its own dropit when the implementation returns. Stamp it on the dropped file as a header line:
   ```
   Dropit-Id: <session-guid>
   ```
   (`agentstack drop` stamps this automatically on single-file drops when missing.)
2. Record the same session GUID in a **tracked** consumer-side ledger at the consumer repo root -- `.agentstack-dropits` -- one line per outstanding dropit: `<session-guid>  <short description>`. This is the consumer agent's memory that an upstream request is in flight. (`agentstack drop` appends this line automatically.)

**When `agentstack` implements the functionality**, the producer commit that lands it SHALL reference the same GUID in its message:
```
Resolves-Dropit: <guid>
```
(one self-contained line per resolved dropit, on the commit that introduces the implementation -- same discipline as `CONSUMER-ACTION:`).

**On the consumer's next bump**, while walking the producer commits in the delta (see [Acting on the bump delta](#acting-on-the-bump-delta-mandatory)), the consumer agent matches any `Resolves-Dropit: <guid>` against its `.agentstack-dropits` ledger. A match means the requested work has **landed upstream**: the consumer agent SHALL then **reconcile** -- remove any local stopgap it was carrying, adopt the upstream implementation, and delete the satisfied line from `.agentstack-dropits`.

**`agentstack` is authoritative.** If the landed implementation diverges from the dropped spec, the upstream version wins; the consumer reconciles to it rather than re-litigating the spec. The dropit is a request and a trace handle, not a contract.

Rule of thumb: if the change would help the next project too, it belongs in the template. Flag it; do not fork it.

**Human manual edits:** use the canonical local repo. Edit, test with the project CLI, commit, `git push origin main`. Then align any active agent clone:

```bash
<canonical>/scripts/init_grok_session.sh <session-clone-path>
<canonical>/scripts/init_claude_session.sh <session-clone-path>
```

**Mid-session human intervention:** prefer telling the agent what to change. If you must edit git-tracked files yourself, edit the canonical local repo, push, then align the agent clone.

**Testing agent changes:** project CLI always runs from the canonical local repo. After `agentstack sync`, pull there if needed, then test.

## AI git workflow

Authorized workflow for agent sessions. Two steps: **session align** at start, **local-sync handoff** after commits.

### 1. Session align (start of session)

Align the session clone with the canonical local repo. Run once per session (or after the human edits the canonical local repo and pushes).

**Idempotency / re-running.** The init scripts are convergent -- re-running lands the clone in the same aligned state. When the clone is clean and does not diverge from canonical, align is a plain **fast-forward** (`git merge --ff-only local-sync/main`) that destroys nothing. It falls back to a **hard reset** (`git reset --hard local-sync/main` + `git clean -fd`) only when there is work to discard, and that reset **discards uncommitted work and untracked files** (gitignored files such as `.agentstack-bump` survive). It can also discard **committed-but-unlanded work** -- commits made in the clone that are ahead of `local-sync/main` but not yet landed on canonical -- because the reset moves HEAD back to canonical's tip (dropped commits are recoverable only via reflog). The scripts guard both hazards on re-run: they detect a dirty working tree **and** commits ahead of `local-sync/main`, and before discarding either they prompt interactively (showing the ahead commits) or, when non-interactive (`-y` / no tty, e.g. the SessionStart hook), **refuse and exit non-zero** rather than destroy work. A fresh first-run clone is clean and not ahead, so it fast-forwards silently. The safe ordering is therefore: **commit in the clone -> land it (`agentstack sync`) -> only then re-adopt/align.** To merely pick up a pending bump in an active session, do **not** re-run init -- apply the watch file directly (see [The .agentstack-bump watch file](#the-agentstack-bump-watch-file)).

**Grok/Cursor:** host `scripts/init_grok_session.sh` (wraps `docs/scripts/init_grok_session.sh`).

```bash
cd <AGENT_SESSION_CLONE_PARENT>/<session-id>
<canonical>/scripts/init_grok_session.sh
```

**Claude Code:** host `scripts/init_claude_session.sh`.

```bash
cd <AGENT_SESSION_CLONE_PARENT>/<session-id>
<canonical>/scripts/init_claude_session.sh
```

Manual equivalent:

```bash
cd <session-clone-path>

git remote add local-sync <canonical> 2>/dev/null \
  || git remote set-url local-sync <canonical>

git fetch local-sync main
git reset --hard local-sync/main
git clean -fd
git submodule update --init --recursive

# Harden origin to fetch-only -- agents hand off via local-sync and never push to
# origin. Disabling the push URL makes that structural; the fetch URL stays intact
# so agentstack still matches this clone to the canonical local repo by origin URL.
git remote set-url --push origin DISABLED
```

Session clones have a fetch-only `origin`: `git remote get-url origin` still returns the canonical origin URL (so `agentstack` can match the clone), but `git push origin ...` fails with `DISABLED`. Handoff is always local-sync (`agentstack sync`) from the clone; the push to `origin` happens only from the canonical local repo (`agentstack up`). The init scripts apply this automatically.

#### Re-align before committing (mandatory)

The align above runs at session start, but the canonical local repo can advance afterward (a human edit, another session's `agentstack sync`). Stacking new commits on a stale base is what turns a later `agentstack sync` into a rejected non-fast-forward. So **before you add any commit in the session clone, fast-forward it to canonical:**

```bash
# From the session clone, before you start committing:
git fetch local-sync main
git merge --ff-only local-sync/main   # fast-forward the clone up to canonical
```

If `--ff-only` fails, the clone and canonical have **diverged** (the clone holds commits canonical lacks, or both moved). STOP -- do not commit on top. Reconcile first (rebase your clone commits onto `local-sync/main`, or ask the human), then continue.

#### Never amend a commit already handed off (canonical wins)

**Canonical is authoritative for published history (HARD RULE 1).** Once a commit
has been landed to canonical via `agentstack sync`, do **not** `git commit --amend` / rebase /
reword it in the session clone -- that rewrites published history and makes the
clone a *sibling* of canonical, not a descendant.

- A pure reword (message-only amend, same tree) is harmless but pointless: `agentstack sync`
  rebases the clone onto canonical, sees the patch is already applied, and **drops
  the reworded commit** -- the clone realigns to canonical and canonical's original
  message stays. You cannot change a published commit's message via handoff.
- An amend that **adds/changes content** conflicts on rebase. `agentstack sync` aborts
  (leaving the clone clean, commits intact) because canonical wins. Re-apply only
  your **net-new** changes as a fresh commit on top of canonical:
  ```bash
  git reset --soft local-sync/main   # keep your tree, drop the rewritten sibling
  git commit                          # net delta as a new commit on top of canonical
  ```

If you need to change something already in canonical, make a **follow-up commit** --
never rewrite the synced one.

Exception: when the human asks for unpublished history to be rewritten (e.g. a
squash), do it in the session clone and have the human run
`agentstack sync --session-clone=<n>`, which makes the clone win (see [agentstack.md](agentstack.md)).
Plain `agentstack sync` would restore the old commits.

### 2. local-sync (when human asks)

Perform local-sync from the session clone to the canonical local repo. The human reviews and pushes to origin. **Agents never push to origin.**

**Human command:** `agentstack sync` (from the canonical local repo) -- see [agentstack.md](agentstack.md).

```bash
agentstack sync
```

The canonical local repo should have `receive.denyCurrentBranch = updateInstead` so local-sync updates its working tree.

**Human after local-sync:** review in the canonical local repo, then `git push origin main` (or `agentstack up`).

**Humans editing the canonical local repo directly:** `git push origin main` from there, then align any active agent clone.

### 3. Active CLI sessions (agents -- mandatory)

Do **not** disrupt long-running project CLI commands the human started on the canonical local repo (flash, build, provision, compile, etc.).

#### Before local-sync

Local-sync **if and only if** no blocking process is running. Each project may define `ACTIVE_GUARD_PGREP` in `.agentstack.env`:

```bash
# Example: consumer_repo
pgrep -af 'consumer_repo (build|flash)' || echo "safe to sync"
```

If anything matches: commit in the session clone, tell the human local-sync is pending, and wait.

#### Before hardware operations

Never compete with the human for the same hardware (USB serial, SD card, block device) while their CLI session is active. Check `ACTIVE_GUARD_PGREP` and project `docs/` for device-specific rules.

**When in doubt:** ask the human or wait for their running command to finish.

### 4. The `.agentstack-bump` watch file

When the human runs `agentstack publish` (see [agentstack.md](agentstack.md)) and a consumer has an in-flight session clone, `agentstack publish` cannot auto-commit the `.agentstack` submodule bump in that consumer's canonical repo -- doing so would turn the clone's next `agentstack sync` into a non-fast-forward. Instead it drops a watch file at the **root of every session clone** for that consumer:

```
.agentstack-bump
```

The file is gitignored via `.git/info/exclude`, so it never shows in `git status`, is never committed, and survives `reset --hard` + `git clean -fd`. Its presence means: *a newer agentstack is published; pull it into this clone.*

**Agent obligation:** a pending `.agentstack-bump` is a debt to settle *eventually*, not a gate on your own work -- it never blocks a commit, and you are free to keep committing your consumer changes with the flag still present. Settle it at the next convenient point (ideally before you wrap up the session). When you do, **do not just bump the pointer** -- read what changed in the producer and reconcile this consumer's own copy with it:

```bash
# 1. Record the SHA you are moving FROM, then advance the submodule.
OLD=$(git -C .agentstack rev-parse HEAD)
git submodule update --init --recursive --remote .agentstack
NEW=$(git -C .agentstack rev-parse HEAD)

# 2. READ the producer commits you are adopting -- messages and diffs.
git -C .agentstack log --oneline "$OLD..$NEW"
git -C .agentstack diff "$OLD..$NEW"
```

**3. Reconcile this consumer with those changes.** The submodule update only moves the producer content under `.docs/`. Anything in *this* repo that mirrors, wraps, or depends on the template can drift and must be brought into line with what you just read -- for example:

- thin wrapper scripts (`scripts/init_*.sh`, `scripts/install-githooks.sh`) if the template changed their contract;
- the host `.githooks/pre-commit` and hook wiring if hook behavior changed;
- the root `CLAUDE.md` / project guidance if topics, conventions, or file paths moved or were renamed;
- any host config or copied snippets the template now expects to differ.

If a producer commit only changes internal template files with no host-facing contract change, no host edits are needed -- but you still must read the commits to confirm that.

```bash
# 4. Record the CONSUMER-ACTION watermark when the delta had actions (see below).
# 5. Commit the bump together with any host reconciliation, then drop the flag.
.docs/scripts/record-consumer-action-seen.sh "$OLD" "$NEW"
git add .agentstack .agentstack-action-seen   # plus any host files you reconciled
git commit                          # or include in the commit you were making
rm .agentstack-bump
```

The bump (and your reconciliation) then reaches the canonical local repo through your normal `agentstack sync` -- a fast-forward, no divergence. Other clones of the same consumer find the canonical already current on their next session align and simply clear their own flag (the submodule update is a no-op). The init scripts also print a reminder at session align if the flag is present.

**Reminder (pre-commit hook), not a blocker.** The init scripts install a pre-commit hook in the session clone (under `.git/agentstack-hooks/`, with `core.hooksPath` pointed at it) that **prints a reminder while `.agentstack-bump` is present but never blocks the commit** -- a pending bump must not stand between a consumer and its own work. The bump is handled *eventually*: you reconcile it and drop the flag on this commit or a later one, whichever is convenient, and the reminder keeps surfacing until you do. The hook then chains to the repo's tracked `.githooks/pre-commit`, so shellcheck and any other checks still run. It lives under `.git/` so it survives `reset --hard` + `git clean -fd`.

The hook is installed by `scripts/install-precommit-guard.sh`, which **both** the init scripts **and** `install-githooks.sh` call. So running either installs the same hook -- they cannot diverge, and re-running `install-githooks.sh` re-asserts it rather than dropping it. Agents do not need to remember to re-run anything.

Do not edit the watch file or add it to a tracked `.gitignore`; it is managed by `agentstack publish` and removed by you when you apply the bump.

#### Acting on the bump delta (mandatory)

Step 2 of the obligation above has you read every producer commit in `$OLD..$NEW`. Beyond inferring host reconciliation, watch for **explicit** instructions: a producer commit may carry a `CONSUMER-ACTION:` line naming a required follow-up (re-run a tool, regenerate a file) that you must perform verbatim.

**The delta is usually more than one commit** -- the human may run `agentstack up` several times upstream before this consumer updates -- so walk the commits oldest-first and honor *each* one's `CONSUMER-ACTION`. An action published three `agentstack up`s ago still sits in its own older commit and is still your obligation; it is not always in the newest commit.

```bash
git -C .agentstack log --reverse --format='%H%n%B%n----' "$OLD..$NEW"  # full messages, oldest first
```

For each commit, in order: perform its `CONSUMER-ACTION` exactly if present; match any `Resolves-Dropit: <guid>` against `.agentstack-dropits` and reconcile satisfied dropits; otherwise the reconciliation in step 3 applies (or the commit needs nothing). Fold every follow-up into the same consumer commit as the bump.

#### CONSUMER-ACTION watermark (mandatory)

A consumer repo **SHALL** record the latest `agentstack` submodule commit it has **seen and acted on** whose message carries a `CONSUMER-ACTION:` line. Persist it as a **tracked** one-line file at the consumer repo root:

```
.agentstack-action-seen
```

The file holds a single full 40-character git SHA (no prefix). It is the watermark for which explicit producer actions are already done -- not the submodule pointer itself. A consumer can be current on `.agentstack` at `HEAD` and still owe actions if the watermark lags; conversely, an action-free bump does not advance the watermark.

**When to update (mandatory):** immediately after you perform every `CONSUMER-ACTION` in the delta you just reconciled (`$OLD..$NEW`), set the watermark to the **newest** producer commit in that delta that carries `CONSUMER-ACTION:` (not merely `$NEW` when the tip commit is action-free). Commit `.agentstack-action-seen` in the **same consumer commit** as the submodule bump and any host reconciliation.

```bash
# After steps 1-3 above and every CONSUMER-ACTION in the delta is done:
.docs/scripts/record-consumer-action-seen.sh "$OLD" "$NEW"
git add .agentstack-action-seen   # plus .agentstack and any host files
```

If `$OLD..$NEW` is action-free, leave the watermark unchanged (the script is a no-op). Do not hand-edit the SHA except during the one-time stale-consumer catch-up below.

**Init backstop.** `init_*_session.sh` calls `agentstack_pending_consumer_actions`: when the submodule pointer is already current but any `CONSUMER-ACTION` in `(watermark..HEAD]` remains unperformed, session align prints the pending range and **drops the `.agentstack-bump` watch file** so the pre-commit reminder keeps surfacing until the actions are performed and the watermark recorded. This catches consumers that advanced the pointer without reconciling (for example a pre-action-aware blind auto-bump) and keeps the obligation visible on every commit rather than letting it disappear silently. It does not block commits -- the consumer keeps working and reconciles the bump eventually.

**No watermark yet.** Pre-protocol consumers may lack the file. After you finish the [one-time stale catch-up](#remediating-a-stale-consumer-one-time), create `.agentstack-action-seen` at the latest historical `CONSUMER-ACTION` commit you applied (same commit command as above, using that catch-up delta's `$OLD`/`$NEW`).

#### Producer side: write the instructions into the commit (mandatory)

When you commit a change **to the template repo** that downstream consumers must act on after they pull it, say so in the commit message -- the commit is the only channel that travels with the bump. Add an explicit, imperative line so consumer agents do not have to reverse-engineer intent:

```
CONSUMER-ACTION: run scripts/ascii-only-sanitize.py from the repo root and
commit any resulting doc fixups alongside the submodule bump.
```

**Put the line in the same commit that introduces the change -- not in a later "summary" commit.** A consumer may not update its submodule until several `agentstack up`s later, and it reads every commit in the delta oldest-first; an action only reaches it if it rides the commit that actually made the change. One commit, one self-contained action. If a single commit needs multiple steps, list multiple `CONSUMER-ACTION:` lines in it.

Keep each line specific (exact command, exact follow-up). If a template change is self-contained and needs nothing downstream, no line is needed -- absence of a `CONSUMER-ACTION:` line means "bump and go" for that commit. Right before an `agentstack sync`/`agentstack up` that publishes such a change, confirm the action line rode the correct commit (the one carrying the change), since that is the commit consumers will read it from.

#### agentstack publish is action-aware; init backstops it

`agentstack publish` propagates a bump to each consumer by one of two paths, and **neither blind-bumps past a `CONSUMER-ACTION`**:

- **In-flight session clone** -> drops the `.agentstack-bump` watch file; the agent reads the delta and reconciles (per the obligation above).
- **No in-flight clone** -> `agentstack publish` reads the delta (`OLD..NEW`) it would adopt:
  - **action-free delta** -> safe to auto-commit the bump in the consumer canonical and push (the fast path).
  - **delta carries any `CONSUMER-ACTION:`** -> `agentstack publish` does **not** auto-commit. It restores the submodule to its committed SHA and reports the consumer under "need agent (actions)". The bump waits until an agent session reconciles it; auto-committing would silently skip the actions.

**Init backstop (surfaces action-bearing deferrals).** Independently of any watch file, `init_*_session.sh` checks at align time whether the `.agentstack` submodule is behind its remote (`agentstack_pending_reconcile`). If so it prints the pending `OLD..NEW` range and the read-and-reconcile commands. When that pending delta **carries a `CONSUMER-ACTION:`** (`agentstack_range_has_consumer_action`), the backstop **drops the `.agentstack-bump` watch file into this clone**, so the pre-commit reminder keeps resurfacing on every commit until the agent reconciles and removes it -- the same persistent flag an in-flight clone gets, now extended to the no-in-flight case where `agentstack publish` had no clone to flag at publish time. An action-free behind-remote delta stays a soft warning (no flag), since it needs no host action. The flag never blocks a commit; it keeps a deferred action-bearing bump from disappearing silently, so the consumer performs every `CONSUMER-ACTION` in the delta eventually rather than never.

#### Remediating a stale consumer (one-time)

A consumer bumped **before** the action-aware fix may have had `CONSUMER-ACTION`s silently skipped by the old blind auto-commit -- its submodule pointer advanced but its own copy/config never reconciled. Such a consumer is *not* "behind its remote", so the init backstop will not flag it. Remediate once, by hand:

1. List every action ever published up to the current pointer and apply any not yet done (they are written to be idempotent):
   ```bash
   git -C .agentstack log --reverse --format='%H %s%n%b' | grep -B1 '^[[:space:]]*CONSUMER-ACTION:'
   ```
2. In practice: re-run `.docs/scripts/ascii-only-sanitize.py` over the repo; re-run `.docs/scripts/install-shell-aliases.sh` then `source ~/.bashrc`; in `.agentstack.env` rename `SYNC_REPO`->`CANONICAL_LOCAL_REPO` and `CLAUDE_PARENT`/`GROK_PARENT`->`AGENT_SESSION_CLONE_PARENT` if set; migrate a project `docs/` docs dir to `docs/`.
3. Record the watermark for every historical action you just performed, then commit the reconciliation:
   ```bash
   OLD=$(git -C .agentstack rev-list --max-parents=0 HEAD)
   NEW=$(git -C .agentstack rev-parse HEAD)
   .docs/scripts/record-consumer-action-seen.sh "$OLD" "$NEW"
   git add .agentstack-action-seen   # plus any host files you reconciled
   git commit -m "Reconcile agentstack CONSUMER-ACTION backlog"
   ```

New bumps are protected by the action-aware path, the watermark, and the init backstops; this catch-up is only for the pre-fix gap.

## Watching live CLI runs (agents)

When the human runs the project CLI from the canonical local repo, **watch logs proactively** -- do not wait for them to paste output.

| Pattern | Where to configure |
|---------|-------------------|
| Session registry file (TSV) | Project `docs/workflow.md` or `cli.md` (e.g. `sessions.watch`) |
| Terminal milestones | Project `docs/` |
| `--create-log` session logs | Project `docs/cli.md` |

Generic rules:
- Tail registry or log files; report milestones and errors in chat
- Read-only inspection is safe while a run is active
- **Unsafe while active:** `git pull` on the canonical local repo, killing the human's process (unless asked), competing hardware access

## End-to-end (quick reference)

**Start any agent session (Grok or Claude) -- PROVISION FIRST**

The human (or the SessionStart hook) provisions the session. The agent works there from
its very first edit -- never in canonical:

```bash
# 1. Human, from <canonical>: create a branch and worktree in the shared clone:
agentstack new <branch> --claude       # or --grok

# 2. Work there with the agent. Never edit <canonical> or the shared clone.
cd ~/.agentstack/worktrees/<project>/<branch>

# 3. Re-align before your first commit if canonical has moved:
git fetch local-sync main && git merge --ff-only local-sync/main
```

For a session the agent created its own way, the human runs `agentstack adopt <path>` instead of
step 1 (see [Adopt an agent-created worktree](#adopt-an-agent-created-worktree)).

### Finish a task: rebase, then merge

When a task is finished and committed, the agent does this in its worktree:

```bash
git rebase main
git -C ~/.agentstack/clones/<project> merge --ff-only <branch>
```

`main` is checked out in the shared clone, so the merge runs there. If the rebase
conflicts, resolve it and `git rebase --continue`. If `--ff-only` is refused, another
agent merged first: repeat both commands. Never force it, and never merge unfinished work.
In a full clone with its own `main`, use `git rebase main && git switch main && git merge --ff-only <branch>`.

### Automate step 1: the SessionStart bootstrap hook (Claude Code)

Relying on an agent to *read* "run init" in `CLAUDE.md` is probabilistic -- a
model can weigh it against other rules and skip it. To make provisioning
**deterministic**, wire the harness to do it: a Claude Code **SessionStart hook**
runs [`scripts/claude-session-bootstrap.sh`](../scripts/claude-session-bootstrap.sh)
at every session start, before the agent acts.

The bootstrap is safe and idempotent:

- **Already inside a session clone** -> it just confirms the path; it never spawns
  another clone.
- **In the shared clone** -> it tells the agent to ask the human for a session
  (`agentstack new`).
- **In the canonical repo** -> it reuses the newest existing Claude session
  (fast-forward only -- never a hard reset, so unlanded commits and dirty work are
  never destroyed) or, if none exists, creates one with
  `agentstack new claude-<id> --claude`. Another agent's session is never reused.
- **Not a consumer / any error** -> it adds no context and never fails the session.

It then injects the clone path as session context, so the agent works in the clone
from its first message.

**Clone read access (`/add-dir`).** A Claude Code session started in canonical is
rooted there, so the clone lies outside its working directory and every read of
a clone file would otherwise need a permission prompt (or fail outright under
`permissions.blockReadsOutsideWorkingDirectories`). The bootstrap therefore adds
the clone's per-project parent (e.g. `~/.agentstack/worktrees/<project>`, absolute)
to `permissions.additionalDirectories` in canonical's
`.claude/settings.local.json` -- the persistent settings form of `/add-dir`.
Using the parent covers the current clone and every later one for the project.
`settings.local.json` is per-user and never committed; the bootstrap adds it to
`.git/info/exclude` if no ignore rule covers it. Idempotent (no duplicate
entries), best effort (skipped with a log line if `jq` is missing or the file is
not valid JSON). Settings are read at session start, so on the very first session
that creates a project's first clone, run `/add-dir <clone>` by hand if a read is
refused; every later session starts with access. Install it into a consumer's `.claude/settings.json` with
[`scripts/install-session-start-hook.sh`](../scripts/install-session-start-hook.sh)
(idempotent; merges, never clobbers existing settings; requires `jq`). Run it from
the consumer **session clone** so the committed `.claude/settings.json` flows to
canonical via `agentstack sync`. Review or disable the hook anytime from the `/hooks` menu.

The hook drives init non-interactively (`init_*_session.sh --non-interactive`),
which **refuses to run on canonical and refuses to discard a dirty clone** rather
than prompting -- a hook has no tty, and must never destroy work unattended.

**New consumers get this wired automatically**: `scripts/add-to-project.sh` calls
`install-session-start-hook.sh` as part of wiring agentstack into a host project,
so the hook is present from the first integration commit.

**Existing consumers (integrated before this):** relying on a human to remember
the manual install step is the same probabilistic problem the hook itself was
built to avoid, so `init_claude_session.sh` carries its own backstop
(`agentstack_missing_session_start_hook` in `lib/agentstack-config.sh`). Every
session align checks whether `.claude/settings.json` actually wires the hook and,
if not, prints a warning naming the exact install command to run -- the same
"surface it every time until fixed, never block" treatment already used for a
pending `.agentstack-bump` and unapplied `CONSUMER-ACTION`s. The check is a
live state check, not a one-time delta check, so it does not depend on any
particular bump landing or on a `CONSUMER-ACTION:` line -- it simply keeps
warning at every align until an agent runs the installer and commits the result.

### Automate continuous commits: the Stop hook (Claude Code)

Align-time auto-commit (HARD RULE 2 above) only runs once, as the last step of
`init_claude_session.sh`. Anything an agent edits *after* that -- which is most
of a session -- sits uncommitted in the working tree until the agent remembers
to commit it by hand. Relying on an agent to remember is the same probabilistic
problem the SessionStart hook above was built to avoid, so the same fix
applies: wire the harness to do it. A Claude Code **Stop hook** runs
[`scripts/claude-stop-autocommit.sh`](../scripts/claude-stop-autocommit.sh)
after every agent turn.

The hook is safe and idempotent:

- **Inside a session clone** -> commits any dirty work via
  `auto-commit-session-work.sh`, same commit-message convention as align-time
  auto-commit (`agentstack: auto-commit session work <timestamp>`).
- **In the canonical repo, or any repo outside a session clone** -> does
  nothing (`agent_session_under_clone_parent` in `lib/session-clones.sh` tells
  a session clone apart from canonical by path, the only thing that
  distinguishes them -- both are ordinary full clones structurally).
- **Any error** -> never blocks the session from stopping and never fails it;
  a hook hiccup degrades to "nothing committed", same failure mode as
  align-time auto-commit.

Install it into a consumer's `.claude/settings.json` with
[`scripts/install-stop-autocommit-hook.sh`](../scripts/install-stop-autocommit-hook.sh)
(idempotent; merges, never clobbers existing settings; requires `jq`). Run it
from the consumer **session clone** so the committed `.claude/settings.json`
flows to canonical via `agentstack sync`. Review or disable the hook anytime from the
`/hooks` menu.

**New consumers get this wired automatically**: `scripts/add-to-project.sh`
calls `install-stop-autocommit-hook.sh` alongside the SessionStart installer,
so both hooks are present from the first integration commit.

**Existing consumers (integrated before this):** `init_claude_session.sh`
carries the same backstop pattern as the SessionStart hook
(`agentstack_missing_stop_autocommit_hook` in `lib/agentstack-config.sh`).
Every session align checks whether `.claude/settings.json` actually wires the
Stop hook and, if not, prints a warning naming the exact install command --
live state check, keeps resurfacing until an agent runs the installer and
commits the result.

**Grok/Cursor:** no equivalent yet -- Claude Code hooks are a Claude
Code-specific harness feature. Grok/Cursor sessions still rely on
`auto-commit-session-work.sh` running once at align via `init_grok_session.sh`;
commit mid-session work by hand (or re-run align) until an equivalent exists.

**Grok/Cursor after align:** paste the suggested first message from `init_grok_session.sh` (task + 1-3 guidance files).

**Claude Code after align:** VS Code stays at `<canonical>` for the human's reference; Claude edits the session clone only (absolute paths).

**During any agent session**
- Agent edits and commits only in the session clone; never in the canonical local repo
- Load generic guidance from `docs/` and project guidance from `docs/`
- When the human runs CLI on the canonical local repo, watch logs per project docs

**After agent work**
- Human: `agentstack sync` (never `git push origin` from agents)
- Human reviews in the canonical local repo, then `git push origin main` or `agentstack up`

**Human-only work**
- Edit, commit, push from the canonical local repo only
- Next agent session picks up via init scripts

## Agent session clones

### Configuration

`AGENT_SESSION_CLONE_PARENT` is the colon-separated list of directories `agentstack` searches for session worktrees (by git origin URL). It is read from `.agentstack.env` by the init scripts and from the environment (after `source ~/.bashrc`) by `agentstack` / `agentstack up trim`. Default: `~/.agentstack/clones:~/.agentstack/worktrees:~/.claude/worktrees:~/.grok/worktrees`. The two `~/.agentstack` entries are always searched, even if a configured value omits them.

**Creating sessions:** use `agentstack new`. For worktrees Grok/Claude created under their own roots, `agentstack adopt <path>` writes `.agentstack.env` and aligns an agent-created worktree, and the init scripts do the alignment. `agentstack discover` lists agent worktrees for the repo and their adopt status.

### Removing session clones (archive first)

Session-clone directories are **archived, not deleted outright**. Use:

- `agentstack drop` -- archive every session clone except #1 (collapse into one; run from canonical)
- `agentstack drop <n>` -- archive one clone by index from `agentstack list`
- `agentstack up trim` -- batch consolidate + archive stale clones (typical; run from canonical)

Both call the same archive path: tarball under `AGENTSTACK_CLONE_ARCHIVE_DIR` (default
`~/.agentstack/archives/<project>/agent_clones/`), verify the archive, then remove the
source tree. For an `agentstack new` session the branch is deleted as well, and the shared clone is kept. There is **no** supported manual `rm -rf` of a session clone. (Test worktrees are not sessions: remove them with `git worktree remove`.) Aligning a clone
(`init_*_session.sh`) may `git clean -fd` *inside* an existing clone; that is not removal of
the clone directory itself.

**Never** delete a session-clone folder to fix canonical/session drift, and never remove a
clone while a Grok/Claude session is still open on that path -- restart or close the session
first, then `agentstack drop` or `agentstack up trim`.

### Listing clones

From the **canonical** repo:

```bash
agentstack list
```

`agentstack` discovers clones by origin URL, not folder name. For ahead/behind vs GitHub and
any other remote, use `agentstack list --remotes`.

Or list the agent worktree roots directly:

```bash
git -C ~/.agentstack/clones/<project> worktree list
ls -la "${HOME}/.claude/worktrees/" "${HOME}/.grok/worktrees/"
```

### Adopt an agent-created worktree

Prefer `agentstack new`. If the agent already created a worktree its own way, adopt it:

```bash
# 1. Create the worktree the agent's own way, e.g.:
grok --worktree            # -> ~/.grok/worktrees/<name>
# or use Claude Code's worktree feature -> ~/.claude/worktrees/<name>

# 2. From <canonical>, discover + adopt (writes .agentstack.env, runs init):
agentstack discover --adopt
#    or adopt a specific path (force the agent with --grok/--claude if needed):
agentstack adopt ~/.claude/worktrees/<name>

# 3. Work in that worktree with the agent (grok / claude).
```

Both worktree kinds are supported: an independent full clone (`.git` is a
directory) and a linked `git worktree` of canonical (`.git` is a gitfile). Note
that `agentstack sync` handoff currently automates only full-clone worktrees; a linked
worktree is discovered/adopted, but land its branch into canonical `main`
manually for now (it shares canonical's object store, so no push handoff applies).

## Git hooks (shellcheck)

Install once per clone (canonical local repo or session):

```bash
./scripts/install-githooks.sh
```

Pre-commit runs `shellcheck -x -S error` on staged `.sh` files. See [code-quality.md](code-quality.md).

## Git and commit policy

**Agent default:** commit when a task is complete. Human runs `agentstack sync` when ready; `agentstack sync` may refuse while CLI is running. Never push to origin.

**Correctness bar:** real hardware / integration testing remains the human's validation standard. Note untested areas in commit messages when relevant.

**Human override:** skip or defer commit when requested (WIP experiments).

### Commit workflow

**Agent (session clone)**
1. Make changes in session clone (never the canonical local repo)
2. `git add` and commit
3. Human: `agentstack sync`
4. Human reviews the canonical local repo, then `git push origin main` or `agentstack up`

**Human (canonical local repo)**
1. Edit there, commit, `git push origin main`
2. Align active agent clones before resuming agent work

## Research FIRST, then debug

**When encountering a persistent problem, do targeted internet research BEFORE systematic debugging.**

**When to research:**
- Problem seems common (baud rates, cloud-init, usbip, build failures)
- Infrastructure or embedded systems issue with known community solutions
- Multiple attempts failing with similar symptoms

**When systematic debugging is still appropriate:**
- Project-specific architecture edge cases
- After research has identified the likely cause (then test to confirm)