# Testing

Generic pre-handoff checklist. Host projects extend this in their own `docs/testing.md` with hardware-specific steps.

## Before human approval or ass

### Shell script validation

```bash
# Syntax check (adjust script list per project)
bash -n script1.sh script2.sh

# ShellCheck (see code-quality.md)
find . -name "*.sh" -type f ! -path "./.git/*" ! -path "./docs/*" -print0 | xargs -0 shellcheck -x
```

### Unit tests (bats-core)

The template repo's helper library is covered by a [bats-core](https://github.com/bats-core/bats-core#installation) suite under `tests/`. Install it (macOS: `brew install bats-core`; Debian/Ubuntu: `apt-get install bats`; any platform: `npm install -g bats`, or from source per the link) and run:

```bash
bats tests/
```

Pure, cross-platform helpers (`portable.sh`: mtime/pid-cwd/epoch/sed, the bash>=4.3 resolver, rc-target selection, owner/repo + env-value parsing) and the config-driven guard are unit-tested here. Add a test alongside any new helper.

### Git hygiene

- [ ] No `.env` files staged in `git status`
- [ ] No backup archives or secrets in staged files
- [ ] No generated output with credentials committed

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