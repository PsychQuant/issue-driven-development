#!/usr/bin/env bash
# ci-preflight suite (#588) — idd-all learns whether the local CI gate can run before it implements and verifies,
# not only at Phase 4.5.
#
# An unattended run on a repository without ci.command did all the expensive work (implementation, two verify
# rounds) and then stopped at the gate. scripts/ci-preflight.sh asks the gate's `status` (which runs nothing) and
# prints one routing line; idd-all calls it at Step 0.65 (tell the user, or ask, at once) and at Phase 2.9 (stop
# code work before Phase 3). Real git, no network. Usage: bash test.sh
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
PLUGIN="$(cd "$HERE/../../.." && pwd)"
PRE="$PLUGIN/scripts/ci-preflight.sh"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
W=$(git_fixture_mktemp) || exit 1
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED
n=0
repo() { # [config JSON] → R, a clone with one commit
  n=$((n + 1)); R="$W/r$n"
  git_fixture_init "$R" -b main
  printf '.claude/.idd/\n' > "$R/.gitignore"
  git -C "$R" add -A; git -C "$R" -c user.name=t -c user.email=t@t commit -qm init
  if [ "$#" -gt 0 ]; then mkdir -p "$R/.claude/.idd"; printf '%s' "$1" > "$R/.claude/.idd/local.json"; fi
}
pre() { # stage interaction [env…] → OUT (stdout), ERR (stderr), RC
  local stage="$1" inter="$2"; shift 2
  OUT=$(env "$@" bash "$PRE" --stage "$stage" --interaction "$inter" --cwd "$R" 2>"$W/err"); RC=$?; ERR=$(cat "$W/err")
}
MARK="$W/mark"; export MARK
RAN='{"ci":{"command":"touch \"$MARK\""}}'

echo "ci-preflight: the start stage tells, and never stops the run"
# spec-example: local-ci-gate / idd-all checks the gate's configuration before it implements
repo "$RAN"; pre start unattended
assert_eq "start, configured: exit 0" 0 "$RC"
assert_grep_re "start, configured: go on" '^→ CI gate: configured — go on$' "$OUT"
assert_true "start: the command did not run" "[ ! -e '$MARK' ]"
repo '{"ci":{"mode":"remote"}}'; pre start unattended
assert_eq "start, remote: exit 0" 0 "$RC"
assert_grep_re "start, remote: remote CI decides" '^→ CI gate: remote mode — go on; remote CI decides$' "$OUT"
repo; pre start unattended
assert_eq "start, not configured, unattended: exit 0 (a notice, not a stop)" 0 "$RC"
assert_grep_re "start, not configured, unattended: says the run stops before Phase 3" 'unattended: tell the user now.*stop before Phase 3' "$OUT"
assert_grep "start, not configured: the gate's own message is passed on" 'set ci.command in .claude/.idd/local.json' "$ERR"
repo; pre start attended
assert_eq "start, not configured, attended: exit 0" 0 "$RC"
assert_grep "start, not configured, attended: ask now" 'attended: ask for the command now' "$OUT"
repo; pre start unattended CLAUDE_CODE_REMOTE=true
assert_grep "start, not configured, cloud session: go on" 'cloud session — go on; remote CI decides' "$OUT"
repo '{"ci":{"mode":"cloud"}}'; pre start unattended
assert_eq "start, gate error: exit 0 (a notice)" 0 "$RC"
assert_grep "start, gate error: says the gate cannot run here" 'cannot run here (exit 4)' "$OUT"
assert_grep "start, gate error: the gate's message is passed on" 'ci.mode must be local or remote' "$ERR"

echo "ci-preflight: the implement stage stops code work the gate could not pass"
repo "$RAN"; pre implement unattended
assert_eq "implement, configured: exit 0" 0 "$RC"
assert_grep_re "implement, configured: go on to Phase 3" 'configured — go on to Phase 3$' "$OUT"
assert_true "implement: the command did not run" "[ ! -e '$MARK' ]"
repo '{"ci":{"mode":"remote"}}'; pre implement unattended
assert_eq "implement, remote: exit 0" 0 "$RC"
repo; pre implement unattended
assert_eq "implement, not configured, unattended: exit 3" 3 "$RC"
assert_grep_re "implement, not configured, unattended: stop, Phase 6" 'unattended: stop.*go to Phase 6' "$OUT"
assert_grep "implement, not configured, unattended: nothing was implemented or verified" 'nothing was implemented or verified' "$OUT"
repo; pre implement attended
assert_eq "implement, not configured, attended: exit 3" 3 "$RC"
assert_grep_re "implement, not configured, attended: ask, then run the block again" 'attended: ask for the command.*run this block again' "$OUT"
repo; pre implement unattended CLAUDE_CODE_REMOTE=true
assert_eq "implement, not configured, cloud session: exit 0" 0 "$RC"
assert_grep "implement, cloud: go on" 'cloud session — go on to Phase 3; remote CI decides' "$OUT"
repo '{"ci":{"mode":"cloud"}}'; pre implement attended
assert_eq "implement, gate error: exit 4, attended too" 4 "$RC"
assert_grep_re "implement, gate error: stop" 'cannot run here \(exit 4\).*stop.*go to Phase 6' "$OUT"

echo "ci-preflight: a lost or wrong argument stops (it does not read as go on)"
repo "$RAN"; pre implement ''
assert_eq "empty interaction: exit 2" 2 "$RC"
pre implement sometimes
assert_eq "unknown interaction: exit 2" 2 "$RC"
pre later unattended
assert_eq "unknown stage: exit 2" 2 "$RC"
OUT=$(bash "$PRE" --stage implement --interaction unattended --cwd "" 2>/dev/null); RC=$?
assert_eq "empty --cwd: exit 2" 2 "$RC"
assert_eq "…and no routing line" "" "$OUT"
OUT=$(bash "$PRE" --stage implement --interaction unattended --cwd "$W/nowhere" 2>/dev/null); RC=$?
assert_eq "a directory that is not a repository: exit 4 (the gate's error)" 4 "$RC"

echo "ci-preflight: idd-all calls it at both places"
S065="$(sed -n '/^#### Step 0\.65: /,/^#### Step 0\.7: /p' "$ALL")"
P29="$(sed -n '/^### Phase 2\.9: /,/^### Phase 3a: /p' "$ALL")"
assert_true "Step 0.65 and Phase 2.9 are found, in that place" "[ -n \"\$S065\" ] && [ -n \"\$P29\" ]"
assert_grep "Step 0.65 runs the start stage" 'ci-preflight.sh" --stage start --interaction "${INTERACTION:-}" --cwd "${CWD:-}"' "$S065"
assert_grep "Phase 2.9 runs the implement stage" 'ci-preflight.sh" --stage implement --interaction "${INTERACTION:-}" --cwd "${CWD:-}"' "$P29"
assert_grep "Phase 2.9 is for code work only" 'meeting' "$P29"
assert_grep "Phase 2.9 says unattended stops without implementing" '不實作、不 verify' "$P29"
assert_grep "rest mode does Step 0.65 once" 'Step 0.65' "$(sed -n '/^## Rest mode/,/^## Configuration/p' "$ALL")"
assert_grep "the 24-hour rule is explained where the close stage is described" '#588' "$(sed -n '/^### Phase 5c: /,/^### Phase 6: /p' "$ALL")"

print_summary "ci-preflight"
