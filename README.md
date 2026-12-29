# agentstack

Shared AI agent guidance and workflow tooling for projects. Add this repo as a **git submodule** at `.agentstack/` so every new project starts with the same agent workflows, conventions, and session scripts.

## What you get

| Path (in this repo) | Purpose |
|---------------------|---------|
| `docs/` | Generic agent docs: workflow, agentstack, conventions, security, terminal tips, etc. |
| `agentstack.sh` | CLI entrypoint: parses global flags and dispatches subcommands |
| `setup.sh` | One-time setup: installs the shell wrapper and git receive config (no CLI logic) |
| `scripts/` | CLI implementation (`lib/agentstack-aliases.sh`), `init_grok_session.sh`, `init_claude_session.sh`, git hooks |
| `templates/` | Stubs for wiring a new project (`.agentstack.env`, `CLAUDE.md`, project `docs/`) |

When mounted as a submodule in a host project:

| Host path | Purpose |
|-----------|---------|
| `.agentstack/` | This repo (submodule) |
| `.agentstack/docs/` | Generic guidance |
| `docs/` | Project-specific guidance |

## Quick start (new project)

From an existing project repo (e.g. `consumer_repo`):

```bash
# 1. Add submodule
git submodule add git@github.com:farscapian/agentstack.git .agentstack

# 2. Run the wiring script (creates .agentstack.env, wrapper scripts, stubs)
./.agentstack/scripts/add-to-project.sh

# 3. Edit .agentstack.env and CLAUDE.md for your project
# 4. Commit submodule + new files
git add .agentstack .agentstack.env CLAUDE.md docs scripts .githooks
git commit -m "Add agentstack submodule and AI guidance"
```

Or clone with submodules:

```bash
git clone --recurse-submodules git@github.com:farscapian/<your-project>.git
```

## Agent session workflow (summary)

1. **New session** -- grok/claude create a worktree under their own root (`~/.grok/worktrees`, `~/.claude/worktrees`); make it agentstack-aware with `agentstack adopt <path>` (or `agentstack discover --adopt`)
2. **Work** -- agent edits only its session worktree, never the canonical local repo
3. **Handoff** -- human runs `agentstack sync` (or `agentstack up`) from `~/.bash_aliases`; agents never `git push origin`

Full details: [`docs/workflow.md`](docs/workflow.md) and [`docs/agentstack.md`](docs/agentstack.md).

## `agentstack` CLI (human-side handoff)

Entry point: [`agentstack.sh`](agentstack.sh). After [`scripts/install-shell-aliases.sh`](scripts/install-shell-aliases.sh), your shell defines a thin `agentstack()` wrapper and an `agent` alias for it. **Pwd-oriented:** `cd` to the canonical repo or a session clone, then run a command.

### Handoff

| Command | Description |
|---------|-------------|
| `agentstack` / `agentstack help` | Show main help menu |
| `agentstack sync` | Local-sync session clone -> canonical (pick farthest ahead; auto-sync behind clones) |
| `agentstack sync -f` | Same, but ignore session clones initialized before the last `agentstack sync` |
| `agentstack sync --stashes` | Opt in: prompt to move canonical stashes into the session clone |
| `agentstack sync all` | Align every session clone behind canonical (`--dry-run` to preview) |
| `agentstack up` | `agentstack sync`, then `git push origin main` |
| `agentstack up -f` | `agentstack sync -f`, then push |
| `agentstack up --stashes` | `agentstack sync --stashes`, then push |

### Session clones

| Command | Description |
|---------|-------------|
| `agentstack adopt [PATH]` | Make an agent-created worktree agentstack-aware (write env + align); `--grok`/`--claude` force the agent |
| `agentstack discover [--adopt]` | List agent worktrees for this repo + adopt status; `--adopt` provisions unadopted ones |
| `agentstack list` | List session worktrees for this project (by origin URL) |
| `agentstack status` | Ahead/behind `origin/main` for canonical and each session clone |
| `agentstack info <n>` | Plain-language summary for session #n (from `agentstack status`; includes dirty-work analysis) |

| `agentstack drop` | Archive all session clones except #1 (collapse into one) |
| `agentstack drop <n>` | Archive and remove session clone #n (index from `agentstack list`) |
| `agentstack drop <src> [dest]` | From a consumer session clone: copy generic work into agentstack |

### Trim and publish

| Command | Description |
|---------|-------------|
| `agentstack up trim` | Roll dirty work into kept clones, archive stale session clones |
| `agentstack up trim --dry-run` | Print keep/prune/rollover plan only |
| `agentstack up trim --yes` | Skip confirmation prompt |
| `agentstack up trim --keep-latest N` | Keep N most-recently-modified clones (default 1) |
| `agentstack up trim --no-rollover` | Keep dirty older clones instead of rolling work over |
| `agentstack publish` | `agentstack up` agentstack, then bump `.agentstack` in consumers (never reads their `.agentstack.env`) |

### Help

Main menu (`agentstack` / `agentstack help`) lists **direct subcommands only**. Detailed help
for each command (and nested topics like `sync all`, `up trim`) lives in
`docs/help/*.txt`. See [docs/cli-help.md](docs/cli-help.md).

```bash
agentstack help
agentstack help sync
agentstack sync help
agentstack up trim help
agentstack help publish
```

See [`docs/agentstack.md`](docs/agentstack.md) for guards, trim/archive rules, and the `agentstack publish` bump protocol.

### Starting a session (template or host project)

Let the agent create its worktree in its own default location, then adopt it:

```bash
# 1. Create a worktree the agent's way (under ~/.grok/worktrees or ~/.claude/worktrees)
grok --worktree          # or Claude Code's worktree feature

# 2. From the canonical repo, make it agentstack-aware:
cd ~/Sync/mini_projects/agentstack   # or your host project canonical
agentstack discover --adopt     # or: agentstack adopt ~/.claude/worktrees/<name>
```

`agentstack adopt` writes `.agentstack.env` (derived from canonical), aligns the
worktree to canonical `main`, and readies it for agent work. Works for the
agentstack template repo itself (no `.agentstack.env` at canonical).

## Branding

Always lowercase **agentstack** in docs and messages (never Agent Start Stack / AgentStack) -- except when naming the command-line utility itself, styled **aGENTsTACk** (e.g. "the aGENTsTACk handoff CLI").

## Maintenance

- CLI changes: edit `scripts/lib/agentstack-aliases.sh`, then re-run `scripts/install-shell-aliases.sh` and `source ~/.bashrc`
- Generic workflow changes belong here; bump the submodule in host projects when updated
- Project-specific gotchas, CLI, architecture stay in each host project's `docs/`