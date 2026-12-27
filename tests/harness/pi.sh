#!/bin/sh
# throughline: Pi harness leg (issue #242).
#
# Drives a real Pi through its real install path with a scripted model, so the
# leg needs no API key and spends no tokens. tests/harness/pi-stub-provider.ts
# registers a provider built on pi-ai's faux provider; its two queued replies run
# `echo throughline-probe` through Pi's bash tool and then end the turn.
#
# Everything lives in one temp root: HOME, the Pi agent dir (PI_CODING_AGENT_DIR)
# and two fixture git repos. The checkout under test is installed by local path,
# so the leg exercises this tree, not the published one. Steps:
#   1. `pi install <checkout>` records the package in the agent dir.
#   2. --doctor run against that agent dir reports a Pi install.
#   3. One `pi -p` session in a fixture repo writes a buffer with the prompt
#      line, the bash line and a session-ended stamp.
#   4. `pi remove <checkout>` drops the package; a second session in a fresh
#      repo writes no throughline data.
#
# Usage: sh tests/harness/pi.sh. Without `pi` on PATH it prints SKIP and exits 0,
# unless THROUGHLINE_PI_LEG_REQUIRED=1 (CI sets it), when a missing `pi` fails.
# Exits non-zero on any FAIL.

ROOT=$(unset CDPATH; cd -P -- "$(dirname -- "$0")/../.." && pwd -P)
STUB="$ROOT/tests/harness/pi-stub-provider.ts"
PASS=0 FAIL=0

ok()   { PASS=$((PASS + 1)); echo "  ok   $1"; }
bad()  { FAIL=$((FAIL + 1)); echo "  FAIL $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/       /'; }
has()  { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1" "missing: $3
got: $2" ;; esac; }
eq()   { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "expected: $3
got: $2"; fi; }
lacks() { case "$2" in *"$3"*) bad "$1" "unexpected: $3
got: $2" ;; *) ok "$1" ;; esac; }

if ! command -v pi >/dev/null 2>&1; then
  if [ "${THROUGHLINE_PI_LEG_REQUIRED:-}" = "1" ]; then
    echo "FAIL: pi is not on PATH and THROUGHLINE_PI_LEG_REQUIRED=1" >&2
    exit 1
  fi
  echo "SKIP: pi is not on PATH"
  exit 0
fi
command -v jq >/dev/null 2>&1 || { echo "FAIL: jq is required" >&2; exit 1; }
command -v git >/dev/null 2>&1 || { echo "FAIL: git is required" >&2; exit 1; }

T=$(mktemp -d 2>/dev/null || mktemp -d -t tl-pi-leg)
# An empty T would make `cd -P -- ""` succeed under dash and point every path,
# and the cleanup trap, at the current directory.
[ -n "$T" ] && [ -d "$T" ] || { echo "FAIL: mktemp -d failed" >&2; exit 1; }
T=$(cd -P -- "$T" && pwd)
[ -n "$T" ] && [ -d "$T" ] || { echo "FAIL: could not resolve the temp root" >&2; exit 1; }
trap 'rm -rf "$T"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Nothing from the calling session may leak in: the shim passes the whole
# environment to the hook scripts, and this leg can itself run inside a
# throughline-enabled session.
for _v in $(env | sed -n 's/^\(THROUGHLINE_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$_v"; done
unset PI_CODING_AGENT_SESSION_DIR CLAUDE_PROJECT_DIR CLAUDE_PLUGIN_ROOT CLAUDE_CONFIG_DIR \
  CODEX_HOME HERMES_HOME XDG_CACHE_HOME XDG_CONFIG_HOME
export HOME="$T/home" PI_CODING_AGENT_DIR="$T/agent" PI_OFFLINE=1
export GIT_AUTHOR_NAME=leg GIT_AUTHOR_EMAIL=leg@example.invalid
export GIT_COMMITTER_NAME=leg GIT_COMMITTER_EMAIL=leg@example.invalid
mkdir -p "$HOME" "$PI_CODING_AGENT_DIR"

fixture() {
  mkdir -p "$1" && (cd "$1" && git init -q && git commit -q --allow-empty -m init)
}

# pi_session DIR: one scripted print-mode session in DIR; output to DIR.out.
pi_session() {
  (cd "$1" && pi -e "$STUB" --provider throughline-stub --model stub \
    -p "run echo throughline-probe and stop" </dev/null >"$1.out" 2>&1)
}

echo "pi $(pi --version 2>/dev/null) (temp root $T)"

# 1. Install the checkout under test.
pi install "$ROOT" >"$T/install.out" 2>&1
INST=$?
if [ "$INST" -eq 0 ]; then ok "pi install <checkout> exits 0"; else bad "pi install <checkout> exits 0" "$(cat "$T/install.out")"; fi
PKGS=$(jq -r '.packages // [] | length' "$PI_CODING_AGENT_DIR/settings.json" 2>/dev/null)
eq "the agent dir's settings.json lists one package" "packages=$PKGS" "packages=1"

# 2. --doctor reads Pi's real on-disk record.
fixture "$T/repo"
DOC=$(cd "$T/repo" && sh "$ROOT/hooks/session-onboard.sh" --doctor 2>&1)
has "--doctor reports the Pi install" "$(printf '%s\n' "$DOC" | grep '  pi:')" "(local -> $ROOT)"

# 3. A scripted session captures the prompt, the bash call and an end stamp.
if pi_session "$T/repo"; then ok "scripted pi session exits 0"; else
  bad "scripted pi session exits 0 (if the faux import failed, pi-ai changed its faux exports)" "$(cat "$T/repo.out")"
fi
BUF=$(cat "$T/repo/.claude/throughline/buffer"/session-*.md 2>/dev/null)
has "buffer has the prompt line" "$BUF" "**prompt** run echo throughline-probe and stop"
has "buffer has the bash line" "$(printf '%s\n' "$BUF" | grep '\*\*bash\*\*')" "echo throughline-probe"
has "buffer ends with a session-ended stamp" "$(printf '%s\n' "$BUF" | tail -n 1)" "<!-- session-ended "
NBASH=$(printf '%s\n' "$BUF" | grep -c '\*\*bash\*\*')
eq "the bash call is captured once (the shim loaded once)" "count=$NBASH" "count=1"

# 4. Remove, then confirm a new session captures nothing.
pi remove "$ROOT" >"$T/remove.out" 2>&1
RM=$?
if [ "$RM" -eq 0 ]; then ok "pi remove <checkout> exits 0"; else bad "pi remove <checkout> exits 0" "$(cat "$T/remove.out")"; fi
PKGS=$(jq -r '.packages // [] | length' "$PI_CODING_AGENT_DIR/settings.json" 2>/dev/null)
has "settings.json lists no package after remove" "packages=$PKGS" "packages=0"
DOC=$(cd "$T/repo" && sh "$ROOT/hooks/session-onboard.sh" --doctor 2>&1)
lacks "--doctor reports no Pi install after remove" "$DOC" "  pi:"
fixture "$T/repo2"
if pi_session "$T/repo2"; then ok "scripted pi session after remove exits 0"; else
  bad "scripted pi session after remove exits 0" "$(cat "$T/repo2.out")"
fi
if [ -e "$T/repo2/.claude/throughline" ]; then
  bad "a session after remove writes no throughline data" "$(ls -R "$T/repo2/.claude")"
else
  ok "a session after remove writes no throughline data"
fi

echo
echo "passed: $PASS   failed: $FAIL"
[ "$FAIL" -eq 0 ]
