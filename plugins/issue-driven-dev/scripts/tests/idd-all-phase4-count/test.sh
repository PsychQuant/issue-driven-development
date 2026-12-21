#!/usr/bin/env bash
# Test: the Phase 4 round count of /idd-all when next cannot decide, and the stop on a replaced run (#602 verify r1).
#
# WHY THIS EXISTS
#
# Phase 4's fix loop is prose that the model runs, so no suite exercised it. Round 1 of #602's verify found three
# defects in it that the close-stage suite could not see: when the first gate could not write the record, Phase 4
# counted that round itself, then took next's count back on the following round (next counts only recorded
# rounds). A write that kept failing looped without a limit; a write that failed once gave a third verify round
# that could merge. And a run whose state another /idd-all replaced took the same fallback and went on fixing.
#
# The two blocks of skills/idd-all/SKILL.md between `# >>> phase4-replaced` / `# <<< phase4-replaced` and
# `# >>> phase4-count` / `# <<< phase4-count` are run here as Python, round by round, with next's answers given.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"
SKILL="${PHASE4_SKILL:-$PLUGIN/skills/idd-all/SKILL.md}"   # override only to check the test against another text

run() { # scenario-name → prints one line per round: decision,round,merge — or ABORT
  python3 - "$SKILL" "$1" <<'PY'
import re, sys, textwrap
skill, name = sys.argv[1:]
text = open(skill, encoding="utf-8").read()
def block(tag):
    m = re.search(rf"^[ \t]*# >>> {tag}\n(.*?)^[ \t]*# <<< {tag}\n", text, re.S | re.M)
    if not m:
        sys.exit(f"no {tag} block")
    return textwrap.dedent(m.group(1))
replaced, count = block("phase4-replaced"), block("phase4-count")
undecided = {"decision": "stop", "merge": False, "round": 0, "limit": 2, "decided": False}
scenarios = {
    # the gate can never write the record: next stays at round 0, undecided
    "always-undecided": [(dict(undecided), {})] * 5,
    # round 1 unrecorded, rounds 2 and 3 recorded (3 would be clean)
    "once-undecided": [(dict(undecided), {}),
                       ({"decision": "fix", "merge": False, "round": 1, "limit": 2, "decided": True}, {}),
                       ({"decision": "stop", "merge": True, "round": 2, "limit": 2, "decided": True}, {})],
    # round 1 unrecorded, round 2 recorded and clean
    "once-undecided-then-clean": [(dict(undecided), {}),
                                  ({"decision": "stop", "merge": True, "round": 1, "limit": 2, "decided": True}, {})],
    # every round recorded: Phase 4 takes next's answer as it is
    "recorded": [({"decision": "fix", "merge": False, "round": 1, "limit": 2, "decided": True}, {}),
                 ({"decision": "stop", "merge": True, "round": 2, "limit": 2, "decided": True}, {})],
    # next could not record a fix answer at round 1 (undecided, round 1): its stop holds, no own count
    "unrecorded-fix-answer": [({"decision": "stop", "merge": False, "round": 1, "limit": 2, "decided": False}, {})],
    # the gate says the run state was replaced
    "replaced-gate": [(dict(undecided), {"replaced": True})],
    # next says the run state was replaced
    "replaced-next": [(dict(undecided, replaced=True), {})],
}
class Abort(Exception):
    pass
def stop_replaced(msg):
    raise Abort(msg)
env = {"ROUND": 0, "FALLBACK": False, "INTERACTION": "unattended", "stop_replaced": stop_replaced}
for nxt, gate in scenarios[name]:
    env["nxt"], env["gate"] = nxt, gate
    try:
        exec(replaced, env)
    except Abort:
        print("ABORT"); break
    exec(count, env)
    n = env["nxt"]
    print(f"{n['decision']},{n['round']}")
    if n["decision"] != "fix":
        break
PY
}

# spec-example: idd-pr-hitl-modes / rounds after an undecided next
echo "── an undecided next: Phase 4 keeps its own count"
assert_eq "a write that keeps failing stops at round 2" "$(printf 'fix,1\nstop,2')" "$(run always-undecided)"
assert_eq "one unrecorded round: round 2 is the last" "$(printf 'fix,1\nstop,2')" "$(run once-undecided)"
assert_eq "one unrecorded round, round 2 clean: the loop stops at round 2" "$(printf 'fix,1\nstop,2')" "$(run once-undecided-then-clean)"
echo "── every round recorded: next's answer as it is"
assert_eq "recorded rounds follow next" "$(printf 'fix,1\nstop,2')" "$(run recorded)"
assert_eq "next could not record a fix answer at round 1: its stop holds" "stop,1" "$(run unrecorded-fix-answer)"
refute_grep "the block decides no merge" "merge=" "$(sed -n '/# >>> phase4-count/,/# <<< phase4-count/p' "$SKILL")"
echo "── a replaced run stops"
assert_eq "gate replaced → stop_replaced" "ABORT" "$(run replaced-gate)"
assert_eq "next replaced → stop_replaced" "ABORT" "$(run replaced-next)"
refute_grep "a replaced run does not go through abort_with_message (its cleanup is the other run's)" "abort_with_message" "$(sed -n '/# >>> phase4-replaced/,/# <<< phase4-replaced/p' "$SKILL")"

echo "── rounds that go round in circles: one fix that writes the spec first, then a stop (#782)"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup
CS="$PLUGIN/scripts/close-stage.py"; C="$(git_fixture_mktemp)" || exit 1; git_fixture_init "$C"; git -C "$C" commit -q --allow-empty -m x
mkdir -p "$C/.claude/.idd/state"; ST="$C/.claude/.idd/state/idd-all-run-7.json"
state() { # stop mode, interaction, earlier fix answers (JSON), then one `blocking loop` per round
  python3 - "$ST" "$@" <<'PY'
import json, sys
path, mode, inter, fixes, *rounds = sys.argv[1:]
rs = []
for k, r in enumerate(rounds, 1):
    n, _, loop = r.partition(" ")
    rs.append({"round": k, "sha": f"{k:040x}", "report_id": k, "status": "not_clean", "blocking": int(n), "in_scope": 0, "low_in_scope": 0,
               "high_in_scope": 0, "rejected": 0, "coverage_complete": True, "reviewers_complete": True, "loop": loop})
last = rs[-1]
json.dump({"repo": "o/r", "issue": 7, "verify_stop": None if mode == "none" else mode, "interaction": inter, "review": False, "in_chain": False,
           "created_at": "2026-01-01T00:00:00Z", "run_id": "0123456789abcdef", "rounds": rs, "fix_answers": json.loads(fixes),
           "attempts": [{"sha": r["sha"], "report_id": r["report_id"]} for r in rs],
           "last_gate": {k: last[k] for k in ("sha", "report_id", "status", "coverage_complete", "reviewers_complete", "rejected")}}, open(path, "w"))
PY
}
next() { python3 "$CS" next --cwd "$C" --repo o/r --issue 7 | jq -r '"\(.decision) merge=\(.merge) spec_first=\(.spec_first // false)"'; }
DONE='[{"sha":"x","report_id":1,"spec_first":true}]'
# spec-example: idd-pr-hitl-modes / next when the rounds go round in circles
state exhaustive-all unattended '[]' "2 " "2 " "2 quoting in ./a.sh"; assert_eq "a loop: the next fix writes the spec first" "fix merge=false spec_first=true" "$(next)"
assert_eq "… which is recorded with the answer" "true" "$(jq -r '.fix_answers[-1].spec_first' "$ST")"
state exhaustive-all unattended "$DONE" "2 " "2 " "2 " "2 quoting in ./a.sh"; assert_eq "still a loop after such a fix: stop" "stop merge=false spec_first=false" "$(next)"
state exhaustive-all unattended "$DONE" "2 " "2 " "2 " "2 "; assert_eq "no loop after such a fix: an ordinary fix" "fix merge=false spec_first=false" "$(next)"
state exhaustive-all unattended '[]' "2 " "2 " "2 "; assert_eq "no loop: an ordinary fix" "fix merge=false spec_first=false" "$(next)"
state none unattended '[]' "1 quoting in ./a.sh"; assert_eq "no stop mode, round 1 of a new run on an issue that goes round" "fix merge=false spec_first=true" "$(next)"
state none unattended '[]' "1 " "1 quoting in ./a.sh"; assert_eq "no stop mode at its limit: the limit stops it" "stop merge=false spec_first=false" "$(next)"
state exhaustive-blocking unattended '[]' "1 " "0 quoting in ./a.sh"; assert_eq "a stop that merges stays one: the line decides no merge" "stop merge=true spec_first=false" "$(next)"

echo "── the clean-up after a stop removes this run's record only (#634)"
# spec-example: idd-pr-hitl-modes / who may remove the run state
state none attended '[]' "1 "
python3 "$CS" reset --cwd "$C" --issue 7 --run-id fedcba9876543210 2>/dev/null; assert_exit "the record of another run: exit 4" 4 $?
assert_true "… and it stays" "[ -f '$ST' ]"
python3 "$CS" reset --cwd "$C" --issue 7 --run-id 0123456789abcdef; assert_exit "the record of this run" 0 $?
assert_true "… is gone" "[ ! -e '$ST' ]"
python3 "$CS" reset --cwd "$C" --issue 7 --run-id 0123456789abcdef; assert_exit "nothing to remove: exit 0" 0 $?

echo "── the cross-model seat (#629): who passes the flag, and what a stopped verify does"
awk '/# >>> verify-accept/{f=1;next} /# <<< verify-accept/{f=0} f' "$SKILL" > "$C/accept.sh"
accept() { INTERACTION="$1" ACCEPT_NO_XM="$2" VERIFY_ARGS="#7 --cwd /x" "${@:3}" -c '. "$1"; printf "%s" "$VERIFY_ARGS"' _ "$C/accept.sh"; }
for sh in "bash" "zsh -f"; do
  command -v ${sh% *} > /dev/null || continue
  # spec-example: idd-pr-hitl-modes / a run whose Codex quota is used up
  # shellcheck disable=SC2086
  assert_eq "$sh: an unattended run goes on without the seat" "--accept-no-cross-model #7 --cwd /x" "$(accept unattended "" $sh)"
  # shellcheck disable=SC2086
  assert_eq "$sh: an attended run is asked" "#7 --cwd /x" "$(accept attended "" $sh)"
  # shellcheck disable=SC2086
  assert_eq "$sh: … unless the person gave the flag" "--accept-no-cross-model #7 --cwd /x" "$(accept attended 1 $sh)"
done
stopped() { python3 - "$SKILL" "$1" <<'PY'
import re, sys, textwrap
m = re.search(r"^[ \t]*# >>> phase4-probe-stop\n(.*?)^[ \t]*# <<< phase4-probe-stop\n", open(sys.argv[1], encoding="utf-8").read(), re.S | re.M)
class Stopped(Exception): pass
def stop_unverified(line): raise Stopped(line)
try:
    exec(textwrap.dedent(m.group(1)), {"verify_last_line": lambda: sys.argv[2], "stop_unverified": stop_unverified}); print("goes on")
except Stopped as exc:
    print("stopped")
PY
}
assert_eq "verify ended at the probe: no gate, no fix" "stopped" "$(stopped "Verify stopped: cross-model probe — the quota is used up")"
assert_eq "verify posted its report: the loop goes on" "goes on" "$(stopped "→ idd-update #7")"
LOOP="$(sed -n '/^### Phase 4: Verify Loop/,/^\*\*輪數由/p' "$SKILL")"
# spec-example: idd-pr-hitl-modes / what becomes of a run at its limit
refute_grep "Blocking findings at the limit no longer end the run without a pull request" 'abort_with_message(f"verify still has' "$LOOP"
assert_grep "… a security vulnerability still does" "a Blocking finding is a security vulnerability" "$LOOP"

print_summary "idd-all-phase4-count"
