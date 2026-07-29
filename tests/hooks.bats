#!/usr/bin/env bats
# Regression test for the pre-commit shellcheck helper: it runs from a git hook
# outside the ass wrapper (no bash>=4.3 re-exec guard), so it must use no
# bash-4-only builtins (e.g. mapfile) or a macOS commit under the system bash
# (3.2) aborts with "command not found".
# ASCII-only.

load helpers/setup_common

setup() {
  common_setup
  SCRIPT="${REPO_ROOT}/scripts/shellcheck-staged.sh"
}

# Stub `shellcheck` that always passes and records the files it was asked to
# check (so we can prove the staged-file collection actually ran).
_stub_shellcheck() {
  local d; d="$(make_stub_dir)"
  cat > "${d}/shellcheck" <<EOF
#!/bin/sh
: > "${SC_SEEN}"
for a in "\$@"; do
  case "\$a" in -*) ;; *) printf '%s\n' "\$a" >> "${SC_SEEN}" ;; esac
done
exit 0
EOF
  chmod +x "${d}/shellcheck"
  printf '%s\n' "$d"
}

@test "shellcheck-staged.sh runs under bash 3.2 (no bash-4 builtins) and checks staged .sh files" {
  # Only meaningful where a real bash 3.2 exists; on bash>=4 the bash-4 builtin
  # would work anyway, so the 3.2-specific regression is not exercised.
  local sysbash=/bin/bash
  [ -x "$sysbash" ] || skip "no /bin/bash"
  "$sysbash" -c '[ "${BASH_VERSINFO[0]}" -lt 4 ]' || skip "/bin/bash is >= 4 (no 3.2 to exercise)"

  local repo="${SCRATCH}/repo"; mkdir -p "$repo"
  git -C "$repo" init -q
  printf '#!/bin/sh\ntrue\n' > "${repo}/foo.sh"
  git -C "$repo" add foo.sh

  SC_SEEN="${SCRATCH}/seen"; export SC_SEEN
  local stub; stub="$(_stub_shellcheck)"

  cd "$repo"
  PATH="${stub}:${PATH}" run "$sysbash" "$SCRIPT"
  [ "$status" -eq 0 ]
  [[ "$output" != *"command not found"* ]]
  # The staged .sh was collected and handed to shellcheck.
  run cat "$SC_SEEN"
  [[ "$output" == *"foo.sh"* ]]
}
