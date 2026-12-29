# Submodule Integration

How to wire `agentstack` into a host project (a `consumer_repo`).

## Layout after integration

```
<host-project>/
|--- .docs/             # git submodule (this repo)
|   `--- docs/          # generic guidance (this directory)
|--- docs/                         # project-specific agent docs
|--- .agentstack.env          # project identity for init scripts
|--- .agentstack-action-seen  # CONSUMER-ACTION watermark (tracked; see workflow.md)
|--- CLAUDE.md                     # combined index (generic + project)
|--- scripts/
|   |--- init_grok_session.sh      # thin wrapper -> .agentstack
|   |--- init_claude_session.sh
|   |--- install-githooks.sh
|   `--- shellcheck-staged.sh
`--- .githooks/pre-commit
```

**Rule -- project docs live in `docs/`, not `docs/`.** A host project's own project-specific agent documentation SHALL live in `docs/` at the repo root (i.e. `CANONICAL_LOCAL_REPO/docs`). Do **not** name it `docs/`: that name belongs to the template and the `.agentstack` submodule, and reusing it for project docs confuses contributors about what is generic vs project-specific. During initialization the init scripts resolve project guidance to `docs/` (falling back to a legacy `docs/` only until a consumer migrates).

## Add to an existing project

```bash
cd /path/to/<project>   # wherever you cloned it

# Add submodule (first time)
git submodule add git@github.com:farscapian/agentstack.git .agentstack

# Wire wrappers and stubs
./.docs/scripts/add-to-project.sh

# Customize
$EDITOR .agentstack.env
$EDITOR CLAUDE.md
$EDITOR docs/README.md

git add .agentstack CLAUDE.md docs scripts .githooks
git commit -m "Add agentstack submodule and AI guidance"
```

## `.agentstack.env`

**Gitignored -- never commit it.** It holds per-machine identity, most
notably `CANONICAL_LOCAL_REPO` (the absolute local checkout path), which is
only ever correct on the machine that wrote it. `add-to-project.sh` creates
it in the working tree for you; each contributor / agent worktree gets (or
regenerates) its own.

Required variables (created from template by `add-to-project.sh`):

| Variable | Example | Purpose |
|----------|---------|---------|
| `PROJECT_NAME` | `consumer_repo` | Repo directory name; used for `agentstack <name>` lookups and init messaging |
| `DISPLAY_NAME` | `consumer_repo` | Lowercase branding in init script tips |
| `CANONICAL_LOCAL_REPO` | (defaults to repo root) | Canonical local repo path; set only if the checkout lives elsewhere |
| `ORIGIN_URL` | `git@github.com:<owner>/consumer_repo.git` | For clone instructions in init output |
| `ACTIVE_GUARD_PGREP` | `'consumer_repo (build\|flash)'` | Optional regex; `agentstack sync` / `agentstack up trim` block while it matches, and agent tips show it |

**`origin` SHALL be SSH, and only SSH -- never HTTPS.** `agentstack up` and `agentstack
publish` push a consumer's canonical repo to its own `origin` non-interactively;
an HTTPS remote hangs on a `Username for 'https://...'` prompt (and GitHub no
longer accepts a plain password there anyway -- only a PAT), which blocks `agentstack
up` outright and, in `agentstack publish`'s per-consumer loop, stalls every consumer
queued behind it. `add-to-project.sh` refuses to wire up a host repo whose
`origin` isn't `git@...`/`ssh://...`, and `agentstack up` / `agentstack publish` refuse to
push over one -- fix with `git remote set-url origin
git@<host>:<owner>/<repo>.git`.

## CLAUDE.md pattern

Host `CLAUDE.md` should:
1. State project purpose in a short intro
2. Link generic workflow: `.docs/workflow.md`, `agentstack.md`
3. Index project-specific files under `docs/`
4. Repeat quick rules: session clones, never push origin, lowercase branding

See `templates/CLAUDE.md.project-stub` in this repo.

## Git receive configuration

On the canonical local repo (one-time per project):

```bash
cd /path/to/<project>   # wherever you cloned it
git config receive.denyCurrentBranch updateInstead
```

This lets `agentstack` local-sync from session clones directly into the canonical local repo working tree.

## Updating agentstack

```bash
cd /path/to/<project>   # wherever you cloned it
cd .agentstack && git pull origin main && cd ..
git add .agentstack
git commit -m "Bump agentstack submodule"
git push origin main
```

Re-run `./scripts/install-githooks.sh` in session clones after hook script changes.

## Migrating existing projects

If a consumer_repo has an inline `docs/` dir mixing generic + project content -- and that name now collides with the convention. Migration path:

1. Add `.agentstack` submodule
2. Run `add-to-project.sh` (creates wrappers and a `docs/` stub)
3. Move project-specific content from the old `docs/` into `docs/`, dropping duplicated generic sections (link to `.docs/` instead); then remove the old `docs/` dir
4. Update `CLAUDE.md` to index both trees (`.docs/` generic, `docs/` project)

Optional: keep project `scripts/init_*.sh` as one-line wrappers for backward compatibility.

## agentstack guard for new projects

Set `ACTIVE_GUARD_PGREP` in the consumer_repo's canonical `.agentstack.env` (documented in `agentstack.md`). No agentstack code change is needed.