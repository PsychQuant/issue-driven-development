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

echo "── a run that started with the quota used up never merges by itself (#629)"
# spec-example: idd-pr-hitl-modes / a run that started with the Codex quota used up
printf '#!/usr/bin/env bash\necho %s >&2; exit 1\n' "'error: HTTP 429: {\"type\":\"usage_limit_reached\",\"resets_in_seconds\":60}'" > "$C/probe-call"
chmod +x "$C/probe-call"
init_with_probe() {
  rm -f "$ST"
  python3 "$CS" init --cwd "$C" --repo o/r --issue 7 --path PR --requested-path PR --interaction unattended --branch idd/7 \
    --default main --review no --in-chain no --stop none --merged-branch keep --rest-root none --rest-token none \
    --codex-call "$1" > "$C/init.out" 2>&1
}
init_with_probe "$C/probe-call"
assert_grep "init prints the probe's line" "the quota is used up" "$(cat "$C/init.out")"
assert_eq "… and writes it into the run state" "true" "$(jq -r .cross_model_quota "$ST")"
gate_of() { python3 - "$CS" "$ST" <<'PY'
import importlib.util, json, sys
s = importlib.util.spec_from_file_location("cs", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
st = json.load(open(sys.argv[2]))
rid, sha = 5, "a" * 40
st.update(rounds=[{"round": 1, "sha": sha, "report_id": rid, "status": "clean", "blocking": 0, "in_scope": 0, "low_in_scope": 0,
                   "coverage_complete": True, "reviewers_complete": True}], attempts=[{"sha": sha, "report_id": rid}],
          last_gate={"status": "clean", "report_id": rid, "sha": sha, "coverage_complete": True, "reviewers_complete": True})
gate = {"status": "clean", "comment_id": rid, "reports_since": [rid], "rejected": 0, "high_follow_up": 0, "process_gaps": False, "needs_decision": 0,
        "cross_model": "completed", "severity_checked": True, "coverage_complete": True, "reviewers_complete": True}
try:
    m.merge_gate(st, 0, gate, sha); out = "merges"
except m.Stop as exc:
    out = "stopped by the seat" if "cross-model seat" in str(exc) else f"stopped: {exc}"
print(f"{out}, next merge={m.decide(st)['merge']}")
PY
}
assert_eq "a later clean round with the seat: the close stage does not merge, next says no merge" "stopped by the seat, next merge=False" "$(gate_of)"
printf '#!/usr/bin/env bash\nwhile [ $# -gt 0 ]; do [ "$1" = --output ] && echo OK > "$2"; shift; done\n' > "$C/probe-ok"
chmod +x "$C/probe-ok"
init_with_probe "$C/probe-ok"
assert_eq "a run that started with the seat available merges as before" "merges, next merge=True" "$(gate_of)"

echo "── the start-up probe is not run in a sub-run of a chain (#633)"
mkdir -p "$C/pai/.claude-plugin" "$C/pai/bin"; printf '{"name":"parallel-ai-agents","version":"2.26.0"}' > "$C/pai/.claude-plugin/plugin.json"
awk '/# >>> start-probe/{f=1;next} /# <<< start-probe/{f=0} f' "$SKILL" > "$C/start-probe.sh"
probe_call() { IN_CHAIN_YN="$1" IDD_PLUGIN_DIRS="$C/pai" CLAUDE_PLUGIN_ROOT="$PLUGIN" bash -c '. "$1"; printf "%s" "$PROBE_CALL"' _ "$C/start-probe.sh"; }
# spec-example: idd-all-chain / a sub-run of a chain does not probe again
assert_eq "a run of its own probes" "$C/pai/bin/codex-call" "$(probe_call no)"
assert_eq "a sub-run of a chain does not" "" "$(probe_call yes)"

assert_eq "a cloud session does not either: there is no Codex there" "" "$(export CLAUDE_CODE_REMOTE=true; probe_call no)"

echo "── a used-up quota can stop an unattended run before verify (#882)"
# Step 0.2 from the line that looks for the config to the end of the part `on-quota`, with the abort of its block
{ grep -m1 '^abort() .*exit 64; }$' "$SKILL"; awk '/^CONFIG_PATH=\$\(bash/{f=1} f{print} /^# <<< on-quota$/{exit}' "$SKILL"; } > "$C/on-quota.sh"
awk '/^# >>> stop-before-verify$/{f=1;next} /^# <<< stop-before-verify$/{f=0} f' "$SKILL" > "$C/stop-block.sh"
# Phase 5's own lines, from the state the gate gives to the end of the body, as the skill has them
awk '/^  VERIFY_STATE=\$\(printf/{f=1} f{print} f && /^\)$/{exit}' "$SKILL" > "$C/pr-text.sh"
assert_true "the three blocks are in the skill" "[ -s '$C/on-quota.sh' ] && [ -s '$C/stop-block.sh' ] && grep -q 'PR_BODY=' '$C/pr-text.sh'"
git init -q "$C/conf"; mkdir -p "$C/conf/.claude"
on_quota() { # shell, the config (- for none), ACCEPT_NO_XM → the value; a warning is `warned `; a stop is the line of abort
  local path="$C/conf/.claude/issue-driven-dev.local.json"; rm -f "$path"; [ "$2" = - ] || printf '%s' "$2" > "$path"
  # shellcheck disable=SC2086
  CWD="$C/conf" STOP_FLAG="" KEEP_BRANCH="" ACCEPT_NO_XM="$3" CLAUDE_PLUGIN_ROOT="$PLUGIN" $1 -c '. "$1"; echo "=$ON_QUOTA"' _ "$C/on-quota.sh" 2>&1 \
    | awk '/⚠ cross_model_quota/{w="warned "} /^=/{print w substr($0, 2)} /^ABORT: The IDD configuration cannot be read/{print "stops"}'; }
for sh in "bash" "zsh -f"; do
  command -v ${sh% *} > /dev/null || continue
  # spectra-scenario: idd-pr-hitl-modes / An overnight run waits for the complete verify / what the field and the flag give
  while IFS='|' read -r cfg flag want; do
    assert_eq "$sh: config $cfg, --accept-no-cross-model '${flag}' → $want" "$want" "$(on_quota "$sh" "$cfg" "$flag")"
  done <<'ROWS'
-||continue
{"pr_policy":"always"}||continue
{"cross_model_quota":"continue"}||continue
{"cross_model_quota":"stop-before-verify"}||stop-before-verify
{"cross_model_quota":"stop-before-verify"}|1|continue
{"cross_model_quota":"stop"}||warned stop-before-verify
{"cross_model_quota":null}||warned stop-before-verify
{"cross_model_quota":"stop-before-verify"||stops
||stops
{} {}||stops
[]|1|stops
ROWS
done
stop_init() { # probe, interaction, --in-chain, --review, --on-quota (- leaves the option out)
  rm -f "$ST"; local path=PR oq=(--on-quota "$5"); [ "$2" = unattended ] && [ "$3" = no ] || path=direct-commit; [ "$5" != - ] || oq=()
  python3 "$CS" init --cwd "$C" --repo o/r --issue 7 --path "$path" --requested-path "$path" --interaction "$2" --branch idd/7 \
    --default main --review "$4" --in-chain "$3" --stop none --merged-branch keep --rest-root none --rest-token none \
    ${oq[@]+"${oq[@]}"} ${1:+--codex-call} ${1:+"$1"} > "$C/init.out" 2>&1
}
printf '#!/usr/bin/env bash\necho "error: HTTP 503: down" >&2; exit 1\n' > "$C/probe-down"; chmod +x "$C/probe-down"
# the block with the run_id filled in, as the skill has the model do; ID of its own: another value, or - for one left empty
phase4_block() { local id="${ID:-$(jq -r '.run_id // empty' "$ST" 2>/dev/null)}"; [ "$id" != - ] || id=""
  sed "s/^RUN_ID=\"\"/RUN_ID=\"$id\"/" "$C/stop-block.sh" > "$C/stop-filled.sh"; CWD="$C" N=7 bash "$C/stop-filled.sh" 2>&1; }
phase4() { phase4_block | head -1; }
S=stop-before-verify; USED="Stopped: before verify — the Codex quota was used up when this run started; it resets at "; ON="→ Phase 4: verify runs"
# spectra-scenario: idd-pr-hitl-modes / An overnight run waits for the complete verify / which run stops before verify
while IFS='|' read -r what probe inter chain review oq want; do
  stop_init "${probe:+$C/$probe}" "$inter" "$chain" "$review" "$oq"; assert_exit "$what: init" 0 $?
  got="$(phase4)"; case "$got" in "$USED"20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]\ [0-9][0-9]:[0-9][0-9][-+][0-9][0-9][0-9][0-9]) got=stops ;; "$ON") got="verify runs" ;; esac
  assert_eq "$what: $want" "$want" "$got"
done <<ROWS
unattended, quota used up, set to stop|probe-call|unattended|no|no|$S|stops
the same with --review|probe-call|unattended|no|yes|$S|stops
the same, set to continue|probe-call|unattended|no|no|continue|verify runs
the same, a caller that gives no --on-quota|probe-call|unattended|no|no|-|verify runs
attended, quota used up, set to stop|probe-call|attended|no|no|$S|verify runs
a sub-run of a chain that was probed all the same|probe-call|unattended|yes|no|$S|verify runs
no probe (a cloud session, a sub-run of a chain)||unattended|no|no|$S|verify runs
the quota is there|probe-ok|unattended|no|no|$S|verify runs
the probe cannot tell|probe-down|unattended|no|no|$S|verify runs
ROWS
stop_init "$C/probe-call" unattended no no "$S"; assert_eq "init says both: the probe's line, and that this run stops before verify" "2" "$(grep -cE '^(cross-model probe: the quota is used up; it resets at |stop before verify: )' "$C/init.out")"
stop_init "$C/probe-call" unattended no no maybe; assert_exit "another value of --on-quota: usage" 64 $?
stop_init "$C/probe-call" unattended no no ""; assert_exit "a value lost on the way: usage, not a silent continue" 64 $?
printf '#!/usr/bin/env bash\necho %s >&2; exit 1\n' "'error: HTTP 429: {\"type\":\"usage_limit_reached\"}'" > "$C/probe-when"; chmod +x "$C/probe-when"
stop_init "$C/probe-when" unattended no no "$S"
assert_eq "no reset time in the answer: the line says so" "Stopped: before verify — the Codex quota was used up when this run started; the answer gives no reset time" "$(phase4)"
# another /idd-all in the same clone ran its init after this run's: its record decides nothing for this run (#602, #618)
stop_init "$C/probe-call" unattended no no "$S"; cp "$ST" "$C/other.json"
for how in "another run's, which stops before verify" "another run's, which does not" gone; do
  cp "$C/other.json" "$ST"
  case "$how" in *"does not") jq 'del(.stop_before_verify)' "$C/other.json" > "$ST" ;; gone) rm -f "$ST" ;; esac
  OUT=$(ID=0123456789abcdef phase4_block); assert_exit "the record is $how: this run stops" 3 $?
  assert_grep "… as a replaced run" "Stopped: another /idd-all replaced the run state of this run, or it is gone (run 0123456789abcdef)" "$OUT"
  assert_eq "… and neither verifies nor goes on to the push" 0 "$(printf '%s\n' "$OUT" | grep -cE 'Phase 4: verify runs|Go on with Phase 4.5')"
done
cp "$C/other.json" "$ST"
OUT=$(ID=- phase4_block); assert_exit "the record says stop and RUN_ID was not filled in: not taken as this run's" 1 $?
assert_grep "… and the line names what is missing" "RUN_ID is empty" "$OUT"
rm -f "$ST"; assert_eq "no record and no run_id (init failed in Step 0.7): verify runs, as before" "$ON" "$(ID=- phase4)"
CWD="" N=7 bash "$C/stop-block.sh" > "$C/out" 2>&1; assert_exit "Phase 4 without CWD stops, and does not start a verify" 1 $?
assert_grep "… and names what is missing" "CWD is empty" "$(cat "$C/out")"

pr_text() { # the gate's answer, next's answer → the text of the pull request
  GATE_OUT="$1" NEXT="$2" CWD="$C" N=7 WHO_MERGES=rest NO_VERIFY="$(jq -r '.stop_before_verify // empty' "$ST")" GITHUB_REPO=o/r HEAD_SHA="$(printf 'a%.0s' {1..40})" RUN_REVIEW="${3:-no}" COMMIT_COUNT=1 CLAUDE_PLUGIN_ROOT="$C/stub" \
    bash -c 'python3() { printf "%s" "$NEXT"; }; idd_is_cloud_session() { return 1; }; . "$1"; printf "%s" "$PR_BODY"' _ "$C/pr-text.sh"; }
NOREPORT='{"status":"unparseable","reason":"no report","comment_id":null}'; NONE='{"mode":null,"limit":2,"merge":false,"rounds":[]}'
CLEAN='{"status":"clean","settled":true,"comment_id":5}'; GO='{"mode":null,"limit":2,"merge":true,"rounds":[]}'
# spectra-scenario: idd-pr-hitl-modes / An overnight run waits for the complete verify / what the pull request says
stop_init "$C/probe-call" unattended no no "$S"
EARLY='{"mode":"early","limit":5,"merge":false,"rounds":[]}'; UNREAD='{"mode":null,"merge":false,"rounds":[]}'
cp "$ST" "$C/quota.json"; jq '.verify_stop = "early"' "$C/quota.json" > "$ST"
assert_eq "next says the stop mode of a run that has no verify round: the text goes by it" "early false 0" \
  "$(python3 "$CS" next --cwd "$C" --repo o/r --issue 7 --read-only yes | jq -r '"\(.mode) \(.merge) \(.rounds | length)"')"
cp "$C/quota.json" "$ST"
assert_eq "… and only for a record it could read does it give a limit" "true false" \
  "$(python3 "$CS" next --cwd "$C" --repo o/r --issue 7 --read-only yes | jq 'has("limit")') $(python3 "$CS" next --cwd "$C" --repo o/r --issue 8 --read-only yes | jq 'has("limit")')"
for how in "no|$NONE" "yes|$NONE" "no|$EARLY" "no|$UNREAD"; do
  review="${how%%|*}"; BODY="$(pr_text "$NOREPORT" "${how#*|}" "$review")"
  assert_grep "review $review, next ${how#*|}: the text says that nothing was verified" "**These commits are not verified**: the Codex quota was used up when this run started; it resets at 20" "$BODY"
  if [ "$how" = "no|$NONE" ]; then
    assert_grep "… that a later rest run may go on with it, in the words that rule knows (#940)" "This run did not merge this PR; a later /idd-all rest run may verify them on this branch and merge it." "$BODY"
    refute_grep "… and not that a person decides" "a person decides" "$BODY"
    assert_grep "… how to go on at once" "after the reset, run /idd-all #7." "$BODY"
  else
    assert_grep "… that a person decides, in the words that hold a later rest run back (#940)" "will not merge this PR; a person decides" "$BODY"
    refute_grep "… and not that a rest run may" "rest run may" "$BODY"
    assert_grep "… how to go on, with what was asked of this run" "after the reset, run /idd-all #7 again with the same flags" "$BODY"
  fi
  refute_grep "… it does not send to a verify whose report no run merges over" "/idd-verify" "$BODY"
  assert_grep "… and the box is not ticked" "- [ ] Verify — not run" "$BODY"
  refute_grep "… and it points to no report" "latest verify report" "$BODY"
  refute_grep "… and does not read as ready" "ready to merge" "$BODY"
done
assert_grep "a clean report that turned up does not make the text promise a merge" "**These commits are not verified**" "$(pr_text "$CLEAN" "$GO")"
stop_init "$C/probe-call" unattended no no continue
assert_grep "set to continue: the text is that of the gate, as before" "Verify gate: unparseable (see the latest verify report on issue #7)" "$(pr_text "$NOREPORT" "$NONE")"
stop_init "$C/probe-ok" unattended no no "$S"
assert_grep "the run after the reset: the text is that of the gate" "Verify gate clean — see the verify report on issue #7. /idd-all merges this PR next" "$(pr_text "$CLEAN" "$GO")"

echo "── Step 0.7 refuses a lost ON_QUOTA, and the texts a person goes on by (#882)"
awk '/^#### Step 0.7:/{f=1} f&&/^```bash/{g=1; next} g&&/^```/{exit} g' "$SKILL" > "$C/step07.sh"
rm -f "$ST"
for v in "" maybe; do
  OUT=$(N=7 CWD="$C" ON_QUOTA="$v" CLAUDE_PLUGIN_ROOT="$C/none" bash "$C/step07.sh" 2>&1); assert_exit "ON_QUOTA '$v': Step 0.7 stops" 1 $?
  assert_grep_re "… names ON_QUOTA and where its value is" "FATAL: Step 0.7: ON_QUOTA is '$v'.*→ Codex quota used up:" "$OUT"
  refute_grep "… and does not say that the run goes on" "the run continues" "$OUT"
done
para() { awk -v h="$1" 'index($0, h) == 1 {f=1} f && /^(\*\*|#|這行|PR 沒有)/ && index($0, h) != 1 {exit} f' "$SKILL"; }
P6="$(para '**停在 verify 之前的 run（#882）**')"
assert_grep "Phase 6: Stopped: is the line of Phase 4" '`Stopped:` 照抄 Phase 4 印的 `before verify — …`' "$P6"
assert_grep "… Done: does not call the pull request verified" 'opened PR #${PR} (not verified)' "$P6"
# spectra-scenario: idd-pr-hitl-modes / An overnight run waits for the complete verify / the ways to go on
NEXT="$(printf '%s\n' "$P6" | grep '^- ')"
assert_eq "… Next: has three ways, in this order: the run again, a rest run, a verify for a person who merges" '/idd-all #${N}|/idd-all rest|/idd-verify #${N} --pr ${PR}' \
  "$(printf '%s\n' "$NEXT" | grep -oE '/idd-all rest|/idd-(all|verify) #[$][{]N[}]( --pr [$][{]PR[}])?' | awk '!seen[$0]++' | head -3 | paste -sd '|' -)"
assert_grep "… the run again takes the Diagnosis as it is and does only what is left (#350)" "Diagnosis 還成立就直接沿用，實作只做剩下的部分" "$(printf '%s\n' "$NEXT" | sed -n 1p)"
assert_grep "… with the flags of the run that stopped" "同樣的旗標" "$(printf '%s\n' "$NEXT" | sed -n 1p)"
assert_grep_re "… a rest run only when the directory of the issue is gone and its branch is checked out nowhere" 'worktrees/rest-[$][{]N[}].*刪掉.*checkout' "$(printf '%s\n' "$NEXT" | sed -n 2p)"
assert_grep_re "… after the verify a person merges: its report is a comment on the pull request" '留言.*由人合併' "$(printf '%s\n' "$NEXT" | sed -n 3p)"
assert_grep_re "… a fix is pushed before it is verified again: /idd-implement does not push while the pull request is open" \
  '/idd-implement #[$][{]N[}].*git -C [$][{]CWD[}] push origin [$][{]BRANCH[}].*再驗' "$P6"
GO_ON="$(grep -F '**Going on.**' "$PLUGIN/references/config-protocol.md" | grep -F '/idd-all rest')"
assert_eq "config-protocol.md names the same three, in the same order" '/idd-all #N|/idd-all rest|/idd-verify #N --pr <P>' \
  "$(printf '%s\n' "$GO_ON" | grep -oE '/idd-all rest|/idd-(all|verify) #N( --pr <P>)?' | awk '!seen[$0]++' | head -3 | paste -sd '|' -)"
assert_grep "… a rest run waits for a clone of the issue as well" '.claude/worktrees/clone-${N}' "$(printf '%s\n' "$NEXT" | sed -n 2p)"
assert_grep "… and config-protocol.md says so too" '.claude/worktrees/clone-<N>' "$GO_ON"
assert_grep "… a push that an earlier verify held back: the commits are in this clone, and the run again verifies them" '先前的 Verify 擋下 push 時，`Next:` 寫明 commit 只在這個 clone' "$(grep '^PR 沒有開成時' "$SKILL")"
assert_grep_re "config-protocol.md: a pushed branch can run with the secrets of a private repository" 'private one too: .*`[.]github/`' "$(grep -F '**Trade-off note.**' "$PLUGIN/references/config-protocol.md")"
assert_grep_re "rest mode: a value lost in Step 0.7 is filled in and the block run again, it does not end the issue" '以 1 結束而印的是 `FATAL: Step 0.7: …` 時是值遺失.*再跑一次.*其餘以 0 以外、10 以外結束時這一張不往下跑' "$(cat "$SKILL")"
assert_grep_re "close-stage-rerun.md: a run that stopped before verify runs the gate before --accept-report" '#882；.*close-stage[.]py" gate .*--sha .*--accept-report' "$(grep '^1[.] ' "$PLUGIN/references/close-stage-rerun.md" | head -1)"
refute_grep_re "… and no longer says that the diagnosis or the implementation runs again" 'through Phase 2 and Phase 3 again|照 Phase 2 與 Phase 3 走過' "$GO_ON$P6"
REST_SAY="$(grep -F '停在 verify 之前的那一張（#882）' "$SKILL" | grep -o '`; PR #<P> [^`]*`' | tr -d '`')"
assert_eq "a rest run: the reason it records also has the pull request and the command" \
  "; PR #<P> is open and not verified: after the reset run /idd-all #<N>" "$REST_SAY"
assert_grep "… with --review when the run has it, or that command would merge" '這個 run 帶 `--review` 時，結尾再加 ` --review`' "$(grep -F '停在 verify 之前的那一張（#882）' "$SKILL")"
stop_init "$C/probe-call" unattended no no "$S"; LINE="$(phase4)$REST_SAY"
assert_eq "… and the whole of it fits in the total report" "$LINE" \
  "$(python3 -c 'import importlib.util as u,sys; s=u.spec_from_file_location("rq", sys.argv[1]); m=u.module_from_spec(s); s.loader.exec_module(m); print(m.one_line(sys.argv[2], m.REASON_MAX))' "$PLUGIN/scripts/rest-queue.py" "$LINE")"
T66="$(awk '/^#### Step 0.66:/{f=1;next} /^#### /{f=0} f' "$SKILL")"
refute_grep "Step 0.66: no row of the table leans on the row above it" "同上" "$T66"
assert_grep_re "… the unattended run that goes on is the one for which init printed no stop" '^[|] unattended，`init` 沒有印 `stop before verify: …` [|].*照跑' "$T66"
assert_grep_re "… and an attended run with the flag goes on with verify" '^[|] attended，帶了 `--accept-no-cross-model` [|].*照跑' "$T66"
assert_grep_re "verify-round.md: an unattended run that stops before verify passes no flag, for it calls no verify" "stop-before-verify.*#882" "$(grep -F '在無人值守時自己帶這個旗標' "$PLUGIN/references/verify-round.md")"

echo "── the clean-up removes the marker only with the record of this run (#634)"
state none attended '[]' "1 "; echo '{"by":"other"}' > "$C/.claude/.idd/state/unattended.json"
python3 "$CS" reset --cwd "$C" --issue 7 --run-id fedcba9876543210 --finish yes 2>/dev/null; assert_exit "another run's record: exit 4" 4 $?
assert_true "… its marker stays" "[ -f '$C/.claude/.idd/state/unattended.json' ]"
# another run takes the issue over after the first look: the look under the lock sees it
state none attended '[]' "1 "; P="$C/pause"; rm -f "$P".*
IDD_CLOSE_STAGE_TEST=1 IDD_RESET_PAUSE="$P" python3 "$CS" reset --cwd "$C" --issue 7 --run-id 0123456789abcdef --finish yes 2>/dev/null &
RP=$!
for _ in $(seq 1 200); do [ -e "$P.checked" ] && break; sleep 0.05; done
jq '.run_id = "fedcba9876543210"' "$ST" > "$ST.new" && mv "$ST.new" "$ST"; echo '{"by":"other"}' > "$C/.claude/.idd/state/unattended.json"
touch "$P.go"; wait "$RP"; RC=$?
assert_exit "a take-over between the two looks: exit 4" 4 "$RC"
assert_true "… the new run's record and marker stay" "[ -f '$ST' ] && [ -f '$C/.claude/.idd/state/unattended.json' ]"

echo "── which findings a run fixes: the loop and next follow the same rule (#886)"
scope() { python3 - "$SKILL" "$PLUGIN/scripts/lib" <<'PY'
import itertools, re, sys, textwrap
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[2])
import stopmode
m = re.search(r"^[ \t]*# >>> phase4-scope\n(.*?)^[ \t]*# <<< phase4-scope\n", open(sys.argv[1], encoding="utf-8").read(), re.S | re.M)
if not m:
    sys.exit("no phase4-scope block")
for mode, review, chain in itertools.product(("none",) + stopmode.MODES, (False, True), (False, True)):
    env = {"STOP_MODE_LINE": mode, "REVIEW_FLAG": "--review" if review else "", "IN_CHAIN": "1" if chain else ""}
    exec(textwrap.dedent(m.group(1)), env)
    # next's side of it: does an In-scope fix finding count as one to fix?
    counted = stopmode.to_fix({"blocking": 0, "in_scope": 1, "coverage_complete": True},
                              stopmode.fixes_blocking_only({"verify_stop": env["STOP_MODE"], "review": review, "in_chain": chain})) == 1
    print(f"{mode} review={review} chain={chain}: loop={bool(env['FIX_IN_SCOPE'])} next={counted}")
PY
}
OUT="$(scope 2>&1)"
assert_eq "every mode, with and without --review and --in-chain" 16 "$(printf '%s\n' "$OUT" | grep -c 'loop=')"
assert_eq "… the loop fixes In-scope fix findings exactly when next counts them" "" "$(printf '%s\n' "$OUT" | grep -v -e 'loop=True next=True$' -e 'loop=False next=False$')"
assert_grep "--review with a stop mode fixes them" "exhaustive-all review=True chain=False: loop=True" "$OUT"
assert_grep "--review without one does not" "none review=True chain=False: loop=False" "$OUT"
assert_grep "a sub-run of a chain does not" "exhaustive-all review=False chain=True: loop=False" "$OUT"

# a finding left when the mode stops: the check the merge had now also covers the run whose pull request a person merges
# spectra-scenario: idd-pr-hitl-modes / A stop mode decides how deep a --review run fixes / a security finding left when the mode stops
left() { python3 - "$SKILL" "$@" <<'PY'
import re, sys, textwrap, types
path, merge, review, chain, action = sys.argv[1:]
m = re.search(r"^[ \t]*# >>> phase4-left-security\n(.*?)^[ \t]*# <<< phase4-left-security\n", open(path, encoding="utf-8").read(), re.S | re.M)
if not m:
    sys.exit("no phase4-left-security block")
class Abort(Exception):
    pass
def abort_with_message(msg):
    raise Abort(msg)
rows = [{"action": action, "security": True}, {"action": "In-scope fix", "security": False}]
env = {"nxt": types.SimpleNamespace(merge=merge == "yes"), "REVIEW_FLAG": "--review" if review == "yes" else "", "IN_CHAIN": "1" if chain == "yes" else "",
       "report_rows": lambda action: [r for r in rows if r["action"] == action], "is_security_vulnerability": lambda r: r["security"],
       "abort_with_message": abort_with_message}
try:
    exec(textwrap.dedent(m.group(1)), env)
    print("goes on")
except Abort:
    print("no push")
PY
}
while IFS='|' read -r merge review chain action want; do
  assert_eq "the mode stops (merge $merge, --review $review, --in-chain $chain), a security finding left as $action: $want" "$want" "$(left "$merge" "$review" "$chain" "$action" 2>&1)"
done <<'ROWS'
no|yes|no|In-scope fix|no push
no|yes|no|Blocking|no push
yes|no|no|In-scope fix|no push
no|yes|no|Follow-up|goes on
no|no|yes|In-scope fix|goes on
no|yes|yes|In-scope fix|goes on
ROWS

# what Phase 5 writes for a clean gate: a mode that ends in a merge by a person is a --review run (or a cloud run) first
# spectra-scenario: idd-pr-hitl-modes / A stop mode decides how deep a --review run fixes / the pull request text of a clean run that does not merge
LINE_SH="$(awk '/^  if \[ "\$STOP_MODE_RUN" != none \] && \[ "\$STOP_MERGE" = yes \]/{f=1} f{print} f && /^  fi$/{exit}' "$SKILL")"
line_of() { # cloud review mode → "<box> <line>"
  bash -c 'cloud=$1; RUN_REVIEW=$2; STOP_MODE_RUN=$3; STOP_MERGE=no; VERIFY_STATE=clean; GATE_OUT="{}"; NEXT_OUT="{\"reason\":\"a reason\"}"; N=5
    idd_is_cloud_session() { [ "$cloud" = yes ]; }; eval "$4"; printf "%s %s" "$VERIFY_BOX" "$VERIFY_LINE"' _ "$1" "$2" "$3" "$LINE_SH"; }
assert_grep "Phase 5 has the lines" "VERIFY_LINE=" "$LINE_SH"
while IFS='|' read -r cloud review mode want; do
  assert_grep "clean, no merge (cloud $cloud, --review $review, $mode)" "$want" "$(line_of "$cloud" "$review" "$mode")"
done <<'ROWS'
no|yes|none|[x] Verify gate clean — ready to merge → after merge, run /idd-close to finalize this issue (this run carries --review: no automatic merge).
no|yes|early|[x] Verify gate clean — ready to merge → after merge, run /idd-close to finalize this issue (this run carries --review: no automatic merge).
no|yes|exhaustive-blocking|[x] Verify gate clean — ready to merge → after merge, run /idd-close to finalize this issue (this run carries --review: no automatic merge).
no|yes|exhaustive-all|[x] Verify gate clean — ready to merge → after merge, run /idd-close to finalize this issue (this run carries --review: no automatic merge).
yes|yes|none|it never merges or closes, and its verify is Claude-only
yes|yes|exhaustive-all|[x] Verify gate clean — ready to merge → after merge, run /idd-close to finalize this issue. This run was made in a Claude Code cloud session
yes|yes|exhaustive-all|it never merges or closes, and its verify is Claude-only
no|no|early|[ ] Verify gate: clean, but stop mode early stops without a merge: a reason
ROWS

# the report: rows a mode leaves behind in a --review run are listed (nothing files them, and Phase 5c does not run)
REVIEW_REPORT="$(awk '/^#### .--review. report/{f=1; next} f && /^#### /{exit} f' "$SKILL")"
assert_grep "the --review report names the In-scope findings left" 'left open: ${F} in-scope finding(s) not fixed (stop mode) — listed in the verify report ${VERIFY_URL}' "$REVIEW_REPORT"
assert_grep "/idd-all's argument hint names --stop" '[--stop <mode>]' "$(awk '/^---$/ { n++; next } n == 1 && /^argument-hint:/' "$SKILL")"

print_summary "idd-all-phase4-count"
