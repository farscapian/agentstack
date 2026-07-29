#!/usr/bin/env bats
# Tests for the bash>=4.3 resolver/enforcer in scripts/lib/portable.sh.
# ASCII-only.

load helpers/setup_common

setup() {
  common_setup
  source "${LIB_DIR}/portable.sh"
}

# Write a fake `bash` executable that reports a chosen version via BASH_VERSINFO
# probing. $1 = dir, $2 = major, $3 = minor.
_make_fake_bash() {
  local dir="$1" major="$2" minor="$3"
  cat > "${dir}/bash" <<EOF
#!/bin/sh
# Fake bash that only answers the resolver's version probe.
if [ "\$1" = "-c" ]; then
  case "\$2" in
    *BASH_VERSINFO*) printf '%s.%s' "${major}" "${minor}"; exit 0 ;;
  esac
fi
exit 0
EOF
  chmod +x "${dir}/bash"
}

# --- _ass_bash_ok -----------------------------------------------------------

@test "_ass_bash_ok accepts bash 4.3" {
  local d; d="$(make_stub_dir)"; _make_fake_bash "$d" 4 3
  run _ass_bash_ok "${d}/bash"
  [ "$status" -eq 0 ]
}

@test "_ass_bash_ok accepts bash 5.x" {
  local d; d="$(make_stub_dir)"; _make_fake_bash "$d" 5 2
  run _ass_bash_ok "${d}/bash"
  [ "$status" -eq 0 ]
}

@test "_ass_bash_ok accepts bash 4.10 (double-digit minor)" {
  local d; d="$(make_stub_dir)"; _make_fake_bash "$d" 4 10
  run _ass_bash_ok "${d}/bash"
  [ "$status" -eq 0 ]
}

@test "_ass_bash_ok rejects bash 4.2" {
  local d; d="$(make_stub_dir)"; _make_fake_bash "$d" 4 2
  run _ass_bash_ok "${d}/bash"
  [ "$status" -ne 0 ]
}

@test "_ass_bash_ok rejects bash 3.2" {
  local d; d="$(make_stub_dir)"; _make_fake_bash "$d" 3 2
  run _ass_bash_ok "${d}/bash"
  [ "$status" -ne 0 ]
}

@test "_ass_bash_ok rejects a non-executable / missing path" {
  run _ass_bash_ok "${SCRATCH}/nope"
  [ "$status" -ne 0 ]
}

# --- _ass_resolve_bash ------------------------------------------------------

@test "_ass_resolve_bash honors AGENTSTARTSTACK_BASH when it is new enough" {
  local d; d="$(make_stub_dir)"; _make_fake_bash "$d" 5 2
  AGENTSTARTSTACK_BASH="${d}/bash" run _ass_resolve_bash
  [ "$status" -eq 0 ]
  [ "$output" = "${d}/bash" ]
}

@test "_ass_resolve_bash ignores AGENTSTARTSTACK_BASH that is too old and falls through" {
  local old; old="$(make_stub_dir)"; _make_fake_bash "$old" 3 2
  # A new bash on PATH should be picked instead.
  local newd; newd="$(make_stub_dir)"; _make_fake_bash "$newd" 5 1
  AGENTSTARTSTACK_BASH="${old}/bash" PATH="${newd}:${PATH}" run _ass_resolve_bash
  [ "$status" -eq 0 ]
  [ "$output" = "${newd}/bash" ]
}

@test "_ass_resolve_bash returns non-zero when no bash>=4.3 exists anywhere" {
  # PATH with only an old fake bash and no homebrew locations.
  local old; old="$(make_stub_dir)"; _make_fake_bash "$old" 3 2
  AGENTSTARTSTACK_BASH="" ASS_BASH_CANDIDATES="" PATH="${old}" run _ass_resolve_bash
  [ "$status" -ne 0 ]
}

# --- _ass_require_bash43 re-exec --------------------------------------------

@test "_ass_require_bash43 re-execs the resolved bash and forwards all args" {
  # The re-exec branch only fires under a real bash < 4.3. Where /bin/bash is
  # already new enough the guard returns without exec, so there is nothing to
  # exercise -- skip (this covers the macOS system-bash case specifically).
  local sysbash=/bin/bash
  [ -x "$sysbash" ] || skip "no /bin/bash"
  "$sysbash" -c '[ "${BASH_VERSINFO[0]}" -lt 4 ] || { [ "${BASH_VERSINFO[0]}" -eq 4 ] && [ "${BASH_VERSINFO[1]}" -lt 3 ]; }' \
    || skip "/bin/bash is >= 4.3 (re-exec branch not reachable)"

  local seen="${SCRATCH}/exec-args"; export ASS_REEXEC_SEEN="$seen"

  # Fake bash>=4.3: answers the resolver's version probe, and when exec'd as the
  # interpreter records the args it received after the script path.
  local d; d="$(make_stub_dir)"
  cat > "${d}/bash" <<'EOF'
#!/bin/sh
if [ "$1" = "-c" ]; then
  case "$2" in *BASH_VERSINFO*) printf '5.2'; exit 0 ;; esac
  exit 0
fi
shift   # drop the re-exec'd script path ($0); the rest are the forwarded args
: > "$ASS_REEXEC_SEEN"
for a in "$@"; do printf '%s\n' "$a" >> "$ASS_REEXEC_SEEN"; done
exit 0
EOF
  chmod +x "${d}/bash"

  # Harness: source portable.sh then hand off to the guard, exactly as a real
  # entry point does. Reaching the echo means the guard wrongly did NOT re-exec.
  local harness="${SCRATCH}/harness.sh"
  cat > "$harness" <<EOF
. "${LIB_DIR}/portable.sh"
_ass_require_bash43 "\$0" "\$@"
echo "NO-REEXEC" >&2
EOF

  export AGENTSTARTSTACK_BASH="${d}/bash"
  run "$sysbash" "$harness" alpha "beta gamma"
  [ "$status" -eq 0 ]
  run cat "$seen"
  [ "${lines[0]}" = "alpha" ]
  [ "${lines[1]}" = "beta gamma" ]
}
