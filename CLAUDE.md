# agentstack -- AI Development Notes (index)

Shared agent guidance template. **Load topic files from `docs/` instead of reading this index repeatedly.**

Host projects that include this repo as a submodule should use their own root `CLAUDE.md` as the primary index (generic + project-specific topics). This file documents the template repo itself.

**Template repo sessions:** canonical has no `.agentstack.env` (host projects only). Create sessions with `agentstack new <branch>`: one shared clone per repo under `~/.agentstack/clones`, one worktree per branch under `~/.agentstack/worktrees`. Worktrees an agent made itself under `~/.grok/worktrees` / `~/.claude/worktrees` need `agentstack adopt <path>` (writes `.agentstack.env`, runs init); `agentstack discover` lists those not yet adopted. Do not run `init_*_session.sh` on canonical directly.

## Quick rules

- **FIRST, before any edit:** an agent's first order of business after reading this index is to move to the session worktree provisioned for it and work there -- never edit canonical. If there is none, ask the human to run `agentstack new <branch>`. Never run `agentstack` commands yourself: they are for the human. Run automated tests in a separate detached worktree (`docs/testing.md`). Confirm you are in that worktree before your first edit. (See `docs/workflow.md`.)
- Branding: always lowercase `agentstack`, except when naming the command-line utility itself, styled `aGENTsTACk`
- Text: ASCII-only in docs, logs, help, and code comments
- Agents work in session clones, NOT in the canonical local repo (see `docs/workflow.md`)
- New Grok session: run host project's `scripts/init_grok_session.sh` (wraps `agentstack/scripts/`)
- New Claude Code session: run host project's `scripts/init_claude_session.sh`
- After changes: commit in session clone, then rebase and merge your branch into the clone's `main` with plain git (`git rebase main`, then `git -C ~/.agentstack/clones/agentstack merge --ff-only <branch>`); human runs `agentstack sync` then `git push origin main` (or combine: `agentstack up --sync`). NEVER `git push origin` from agents (see `docs/agentstack.md`)

## Topic index

| File | Load when |
|------|-----------|
| [docs/submodule-integration.md](docs/submodule-integration.md) | Wiring this repo into a host project |
| [docs/workflow.md](docs/workflow.md) | Repos, agent session clones, git sync, commit policy |
| [docs/agentstack.md](docs/agentstack.md) | `agentstack` / `agentstack up` -- aGENTsTACk handoff CLI |
| [docs/cli-help.md](docs/cli-help.md) | `agentstack` help menu files (`docs/help/*.txt`) |
| [docs/cli-conventions.md](docs/cli-conventions.md) | Requirements for a host project that ships its own CLI |
| [docs/cli-preamble.md](docs/cli-preamble.md) | Per-invocation CLI preamble: dirty-tree auto-commit for reproducible HEAD (canonical only) |
| [docs/conventions.md](docs/conventions.md) | Naming, ASCII-only text, script output tags |
| [docs/terminal.md](docs/terminal.md) | Copy/paste in Cursor/Codium integrated terminal |
| [docs/security.md](docs/security.md) | Never print secrets; env file hygiene |
| [docs/code-quality.md](docs/code-quality.md) | shellcheck rules and git hooks |
| [docs/implementation.md](docs/implementation.md) | Common shell patterns (prompts, traps, env loading) |
| [docs/testing.md](docs/testing.md) | Pre-handoff validation checklist (generic) |

Full catalog: [docs/README.md](docs/README.md).