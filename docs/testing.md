# Testing

Generic pre-handoff checklist. Host projects extend this in their own `docs/testing.md` with hardware-specific steps.

## Before human approval or sync

### Shell script validation

```bash
# Syntax check (adjust script list per project)
bash -n script1.sh script2.sh

# ShellCheck (see code-quality.md)
find . -name "*.sh" -type f ! -path "./.git/*" ! -path "./docs/*" -print0 | xargs -0 shellcheck -x
```

### Git hygiene

- [ ] No `.env` files staged in `git status`
- [ ] No backup archives or secrets in staged files
- [ ] No generated output with credentials committed

### Automated tests: use a separate worktree

Run test suites in a throwaway worktree with a detached `HEAD`, so test output and
leftover files never mix with your edits or another agent's. agentstack ignores
detached worktrees of the shared clone: they are not listed, synced, or auto-committed.

```bash
# From your session worktree; commit first, only committed work is tested
t=~/.agentstack/worktrees/<project>/test-$$
git worktree add --detach "$t" HEAD
(cd "$t" && ./run-tests.sh)
git worktree remove --force "$t"
```

### Integration testing

Run against real hardware or infrastructure when the change affects:
- Device flash / serial / OTA
- Network provisioning / cloud-init
- Build pipelines that produce firmware images
- Long-running CLI workflows

**Safe without hardware:** `bash -n`, shellcheck, unit checks, compile-only paths, reading log files, editing templates in the session clone.

## Agent handoff notes

When committing before full integration test, note in the commit message:
- What was tested (unit / compile / hardware / none)
- Which paths are untested (e.g. TLS, nightly reprovision, edge-case devices)
- Any dependency on human running CLI from the canonical local repo