# agentstack -- AI Development Notes (index)

Shared agent guidance template. **Load topic files from `docs/` instead of reading this index repeatedly.**

Host projects that include this repo as a submodule should use their own root `CLAUDE.md` as the primary index (generic + project-specific topics). This file documents the template repo itself.

**Template repo sessions:** canonical has no `.agentstack.env` (host projects only). agentstack does not create worktrees -- grok/claude create their own under `~/.grok/worktrees` / `~/.claude/worktrees`. Make one agentstack-aware with `agentstack adopt <path>` (writes `.agentstack.env`, runs init); `agentstack discover` lists agent worktrees not yet adopted. Do not run `init_*_session.sh` on canonical directly.

## Quick rules

- **FIRST, before any edit:** an agent's first order of business after reading this index is to set up its own session worktree and work there -- never edit canonical. agentstack does not create worktrees; grok/claude create their own under `~/.grok/worktrees` / `~/.claude/worktrees`, then `agentstack adopt <path>` (or `agentstack discover --adopt`) makes it agentstack-aware and aligns it. Confirm you are in that worktree before your first edit. (See `docs/workflow.md`.)
- Branding: always lowercase `agentstack`, except when naming the command-line utility itself, styled `aGENTsTACk`
- Text: ASCII-only in docs, logs, help, and code comments
- Agents work in session clones, NOT in the canonical local repo (see `docs/workflow.md`)
- New Grok session: run host project's `scripts/init_grok_session.sh` (wraps `agentstack/scripts/`)
- New Claude Code session: run host project's `scripts/init_claude_session.sh`
- After changes: commit in session clone; human runs `agentstack sync` then `git push origin main` (or combine: `agentstack up --sync`). NEVER `git push origin` from agents (see `docs/agentstack.md`)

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