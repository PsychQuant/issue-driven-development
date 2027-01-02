#!/usr/bin/env bash
# Test: stop-mode-log.py records how a /idd-all verify loop with a stop mode ended (#603).
#
# WHY THIS EXISTS
#
# #595 added three stop modes, but a finished run left nothing to measure: the per-round counts live only in the
# run state (local, read for 24 hours, deleted by the next reset of the same issue) and the run report's
# `stop mode:` line is printed to the conversation only. This suite pins the record that makes the modes
# measurable: what `append` writes and when, what `summary` counts, and that the Phase 4 `next` block of
# skills/idd-all/SKILL.md calls it without letting a failed append change the run. And that every run counts from its
# start (#622): the record held only the runs that reached a stop, so a mode whose runs are often broken off looked good.
set -u
# in a cloud session init records --review and says so (#416): the runs here are judged as on any machine
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

CS="$PLUGIN/scripts/close-stage.py"
LOG="$PLUGIN/scripts/stop-mode-log.py"
SKILL="$PLUGIN/skills/idd-all/SKILL.md"
REPO=octo/demo
T=$(mktemp -d "${TMPDIR:-/tmp}/stop-mode-log.XXXXXX")
trap 'rm -rf "$T"' EXIT
export IDD_STOP_LOG="$T/starts.jsonl"   # #622: init records the start of a run; not in the record of who runs this suite

# A run state written by the real init, then given the rounds the gate would have recorded.
# usage: run_state <dir> <issue> <stop mode or none> <rounds as "status:blocking:in_scope,..."> [review]
run_state() {
  local dir=$1 n=$2 mode=$3 rounds=$4 review=${5:-no}
  mkdir -p "$dir"
  python3 "$CS" init --cwd "$dir" --repo $REPO --issue "$n" --path PR --requested-path PR --interaction unattended \
    --branch "idd/$n-x" --default main --review "$review" --in-chain no --stop "$mode" --merged-branch delete --rest-root none --rest-token none >/dev/null || return 1
  python3 - "$dir/.claude/.idd/state/idd-all-run-$n.json" "$rounds" <<'PY'
import json, sys
p, spec = sys.argv[1], sys.argv[2]
st = json.load(open(p))
for i, r in enumerate([x for x in spec.split(",") if x], 1):
    status, blocking, in_scope = r.split(":")
    st["rounds"].append({"round": i, "sha": f"{i:040x}", "status": status, "blocking": int(blocking),
                         "in_scope": int(in_scope), "report_id": 1000 + i, "at": st["created_at"],
                         "coverage_complete": True, "reviewers_complete": True})   # as the gate records them (#607)
json.dump(st, open(p, "w"))
PY
}
lines() { [ -f "$1" ] && wc -l < "$1" | tr -d ' ' || echo 0; }
append() { # <dir> <issue> <answer json> ; record file in $REC
  IDD_STOP_LOG="$REC" python3 "$LOG" append --cwd "$1" --repo $REPO --issue "$2" --answer "$3"
}

echo "── append: what is written and when"
# spec-example: idd-pr-hitl-modes / what append writes
REC="$T/rec-a.jsonl"
run_state "$T/a1" 11 early "clean:0:0"
append "$T/a1" 11 '{"decision": "stop", "merge": true, "mode": "early", "reason": "clean", "decided": true}'
assert_eq "stop mode early, one round, stop with merge → 1 line" 1 "$(lines "$REC")"
run_state "$T/a2" 12 exhaustive-blocking "not_clean:2:3,not_clean:1:1"
append "$T/a2" 12 '{"decision": "stop", "merge": false, "mode": "exhaustive-blocking", "reason": "no progress", "decided": true}'
assert_eq "exhaustive-blocking, two rounds, stop without merge → 1 more line" 2 "$(lines "$REC")"
run_state "$T/a3" 13 exhaustive-blocking "not_clean:2:0"
append "$T/a3" 13 '{"decision": "fix", "merge": false, "mode": "exhaustive-blocking", "reason": "2 to fix", "decided": true}'
assert_eq "exhaustive-blocking, fix → nothing" 2 "$(lines "$REC")"
# #886: a --review run with a stop mode counts its In-scope fix findings, as next does
REC="$T/rec-review.jsonl"
run_state "$T/a6" 16 exhaustive-all "not_clean:1:2,clean:0:0" yes
append "$T/a6" 16 '{"decision": "stop", "merge": false, "mode": "exhaustive-all", "reason": "round 2 leaves no finding", "decided": true}'
assert_eq "--review with a stop mode: the to-fix counts of the record" "3 0 true" "$(jq -r '"\(.rounds[0].to_fix) \(.rounds[1].to_fix) \(.review)"' "$REC")"
REC="$T/rec-a.jsonl"
run_state "$T/a4" 14 none "clean:0:0"
append "$T/a4" 14 '{"decision": "stop", "merge": true, "mode": null, "reason": "clean", "decided": true}'
assert_eq "no stop mode, stop → nothing" 2 "$(lines "$REC")"
mkdir -p "$T/a5"
append "$T/a5" 15 '{"decision": "stop", "merge": false, "mode": null, "rounds": [], "decided": false}'; RC=$?
assert_eq "no run state, stop undecided → nothing" 2 "$(lines "$REC")"
assert_exit "no run state is not an error of append" 0 "$RC"

# #603 r1: a run another /idd-all replaced (#602) no longer owns the run state; nothing is written for it
run_state "$T/a6" 16 early "clean:0:0"
append "$T/a6" 16 '{"decision": "stop", "merge": false, "mode": "exhaustive-blocking", "reason": "x", "decided": false, "replaced": true}'; RC=$?
assert_eq "a replaced next answer → nothing" 2 "$(lines "$REC")"
assert_exit "… and it is not an error" 0 "$RC"
IDD_STOP_LOG="$REC" python3 "$LOG" append --cwd "$T/a6" --repo $REPO --issue 16 \
  --answer '{"decision": "stop", "merge": false, "mode": "early", "reason": "no round yet", "decided": false}' \
  --gate '{"status": "unparseable", "replaced": true}'; RC=$?
assert_eq "a replaced gate → nothing, even when next's answer has no flag" 2 "$(lines "$REC")"
assert_exit "… and it is not an error" 0 "$RC"
# #603 r2: an empty --gate means the gate's answer was lost (another Bash call); it fails closed
ERR=$(IDD_STOP_LOG="$REC" python3 "$LOG" append --cwd "$T/a6" --repo $REPO --issue 16 \
  --answer '{"decision": "stop", "merge": false, "mode": "early", "reason": "no round yet", "decided": false}' --gate '' 2>&1); RC=$?
assert_eq "an empty --gate → nothing" 2 "$(lines "$REC")"
assert_exit "… exit 0" 0 "$RC"
assert_grep "… and says why" "gate's answer" "$ERR"
# #603 r3: a gate answer that is not a JSON object, or is from another round, fails closed the same way
for G in 'garbage' '"replaced"' '[{"replaced": true}]' '{"status": "unparseable", "replaced": true' 'null'; do
  ERR=$(IDD_STOP_LOG="$REC" python3 "$LOG" append --cwd "$T/a6" --repo $REPO --issue 16 \
    --answer '{"decision": "stop", "merge": false, "mode": "early", "reason": "x", "decided": false}' --gate "$G" 2>&1)
  assert_eq "a gate answer that is not an object ($G) → nothing" 2 "$(lines "$REC")"
  assert_grep "… and says why ($G)" "gate's answer" "$ERR"
done
ERR=$(IDD_STOP_LOG="$REC" python3 "$LOG" append --cwd "$T/a6" --repo $REPO --issue 16 \
  --answer '{"decision": "stop", "merge": true, "mode": "early", "reason": "clean", "decided": true, "round": 2}' \
  --gate '{"status": "clean", "round": 1}' 2>&1)
assert_eq "a gate answer from another round → nothing" 2 "$(lines "$REC")"
assert_grep "… and says why" "round" "$ERR"
# spectra-scenario: idd-pr-hitl-modes / what a gate answer holds does not reach the terminal as it is / a round that does not match, and a stored reason
ERR=$(IDD_STOP_LOG="$REC" python3 "$LOG" append --cwd "$T/a6" --repo $REPO --issue 16 \
  --answer '{"decision": "stop", "merge": false, "mode": "early", "reason": "x", "decided": false}' \
  --gate '{"status": "clean", "round": 1}' 2>&1)
assert_eq "a gate answer with a round, next's without one → nothing (#639)" 2 "$(lines "$REC")"
assert_grep "… and says that next names no round" "from round 1, next's names no round" "$ERR"
ERR=$(IDD_STOP_LOG="$REC" python3 "$LOG" append --cwd "$T/a6" --repo $REPO --issue 16 \
  --answer '{"decision": "stop", "merge": false, "mode": "early", "reason": "x", "decided": false, "round": 2}' \
  --gate '{"status": "clean", "round": "1\u001b[2J\u009b\u202e\nstop-mode-log: written"}' 2>&1)
assert_eq "a round that is text with control characters → nothing" 2 "$(lines "$REC")"
assert_eq "… and the message is one line of ASCII without control characters (#639)" "1 0" \
  "$(printf '%s\n' "$ERR" | wc -l | tr -d ' ') $(printf '%s' "$ERR" | LC_ALL=C tr -d ' -~' | wc -c | tr -d ' ')"
# … but only where a line would have been written: a fix answer or a run with no stop mode says nothing
ERR=$(IDD_STOP_LOG="$REC" python3 "$LOG" append --cwd "$T/a3" --repo $REPO --issue 13 \
  --answer '{"decision": "fix", "merge": false, "mode": "exhaustive-blocking", "reason": "2 to fix", "decided": true}' --gate '' 2>&1)
assert_eq "a fix answer with an empty gate prints nothing" "" "$ERR"
ERR=$(IDD_STOP_LOG="$REC" python3 "$LOG" append --cwd "$T/a4" --repo $REPO --issue 14 \
  --answer '{"decision": "stop", "merge": true, "mode": null, "reason": "clean", "decided": true}' --gate '' 2>&1)
assert_eq "a run with no stop mode and an empty gate prints nothing" "" "$ERR"

L2=$(sed -n 2p "$REC" 2>/dev/null)
assert_grep "the line names the repo" '"repo": "octo/demo"' "$L2"
assert_grep "… the issue" '"issue": 12' "$L2"
assert_grep "… the mode" '"mode": "exhaustive-blocking"' "$L2"
assert_grep "… the decision" '"decision": "stop"' "$L2"
assert_grep "… next's merge answer" '"next_merge": false' "$L2"
assert_grep "… decided" '"decided": true' "$L2"
assert_grep "… the reason" '"reason": "no progress"' "$L2"
assert_grep "… each round's report id" '"report_id": 1002' "$L2"
assert_grep "… each round's Blocking count" '"blocking": 1' "$L2"
assert_grep "… the run's created_at" '"created_at": "' "$L2"

# an undecided stop of a run whose state is readable is recorded with decided false
run_state "$T/a7" 17 early "unparseable:0:0"
REC="$T/rec-und.jsonl" append "$T/a7" 17 '{"decision": "stop", "merge": false, "mode": "early", "reason": "gate unparseable", "decided": false}'
assert_grep "an undecided stop is recorded with decided false" '"decided": false' "$(cat "$T/rec-und.jsonl" 2>/dev/null)"

echo "── summary: the last line per run"
# A run asked twice is one run
append "$T/a2" 12 '{"decision": "stop", "merge": false, "mode": "exhaustive-blocking", "reason": "no progress", "decided": true}'
assert_eq "the same run appended again → 3 lines" 3 "$(lines "$REC")"
SUM=$(IDD_STOP_LOG="$REC" python3 "$LOG" summary --json); RC=$?
assert_exit "summary exits 0" 0 "$RC"
assert_eq "summary: exhaustive-blocking has one run" 1 "$(printf '%s' "$SUM" | jq -r '.modes["exhaustive-blocking"].runs')"
assert_eq "summary: … with to-fix 5 → 2" "5 → 2" "$(printf '%s' "$SUM" | jq -r '.modes["exhaustive-blocking"].to_fix[0]')"
assert_eq "summary: … and no merge answer" 0 "$(printf '%s' "$SUM" | jq -r '.modes["exhaustive-blocking"].next_merge')"
assert_eq "summary: early has one merge answer" 1 "$(printf '%s' "$SUM" | jq -r '.modes.early.next_merge')"
assert_eq "summary: the JSON has no merged count" null "$(printf '%s' "$SUM" | jq -r '.modes.early.merged')"
TXT=$(IDD_STOP_LOG="$REC" python3 "$LOG" summary)
assert_grep "summary text names each mode" "exhaustive-blocking" "$TXT"
assert_grep "summary text says next answered merge" "next answered merge in 1" "$TXT"
refute_grep "summary text does not claim a merge" " merged" "$TXT"
EMPTY=$(IDD_STOP_LOG="$T/none.jsonl" python3 "$LOG" summary --json); RC=$?
assert_exit "summary of a missing record exits 0" 0 "$RC"
assert_eq "… and counts no run" 0 "$(printf '%s' "$EMPTY" | jq -r '[.modes[].runs] | add // 0')"

echo "── the record file and odd lines"
# #603 r1: the record is the user's own: 0600, and a symbolic link at its path is not followed
REC="$T/rec-m.jsonl"
run_state "$T/m1" 31 early "clean:0:0"
append "$T/m1" 31 '{"decision": "stop", "merge": true, "mode": "early", "reason": "clean", "decided": true}'
# python reads the mode the same on GNU and BSD (`stat -f` means something else on GNU, #603 r2)
assert_eq "a new record file is 0600" 600 "$(python3 -c 'import os,sys; print(format(os.stat(sys.argv[1]).st_mode & 0o777, "o"))' "$REC")"
echo target > "$T/target.txt"; ln -s "$T/target.txt" "$T/rec-link.jsonl"
REC="$T/rec-link.jsonl" append "$T/m1" 31 '{"decision": "stop", "merge": true, "mode": "early", "reason": "clean", "decided": true}' 2>/dev/null; RC=$?
assert_exit "a symbolic link at the record path is refused" 1 "$RC"
assert_eq "… and its target is untouched" target "$(cat "$T/target.txt")"
# lines that parse as JSON but have the wrong shape are counted as unreadable, not a crash
REC="$T/rec-odd.jsonl"
cp "$T/rec-m.jsonl" "$REC"
printf '%s\n' '{"repo": "x", "issue": 1, "created_at": "t"}' '{"repo": "x", "issue": 2, "created_at": "t", "mode": "early", "rounds": {"a": 1}}' \
  '{"repo": ["x"], "issue": 3, "created_at": "t", "mode": "early", "rounds": []}' \
  '{"repo": "x", "issue": 4, "created_at": "t", "mode": "early", "rounds": [], "reason": {"a": 1}}' \
  '{"repo": "x", "issue": 6, "created_at": "t", "mode": "early", "rounds": [1, "x"]}' >> "$REC"
printf '\377\376 not utf-8\n' >> "$REC"
SUM=$(IDD_STOP_LOG="$REC" python3 "$LOG" summary --json); RC=$?
assert_exit "summary --json survives odd lines" 0 "$RC"
assert_eq "… and counts them as unreadable (wrong shape, rounds of non-objects, not UTF-8)" 6 "$(printf '%s' "$SUM" | jq -r '.unreadable_lines')"
IDD_STOP_LOG="$REC" python3 "$LOG" summary >/dev/null; RC=$?
assert_exit "summary text survives odd lines" 0 "$RC"
# a reason with a terminal control sequence is printed escaped
REC="$T/rec-esc.jsonl"
printf '%s\n' '{"repo": "x", "issue": 5, "created_at": "t", "mode": "early\u001b[31m", "rounds": [{"to_fix": "\u001b]0;t\u0007"}], "reason": "a\u001b[2Jb\u009bc"}' > "$REC"
TXT=$(IDD_STOP_LOG="$REC" python3 "$LOG" summary)
assert_eq "no ESC byte reaches the terminal (reason, mode, to-fix)" 0 "$(printf '%s' "$TXT" | LC_ALL=C grep -c $'\x1b')"
assert_eq "… nor a C1 control (U+009B)" 0 "$(printf '%s' "$TXT" | LC_ALL=C grep -c $'\xc2\x9b')"
assert_grep "the mode is printed, escaped" 'early\x1b[31m' "$TXT"
assert_grep "the to-fix sequence is printed, escaped" 'to-fix \x1b]0;t\x07' "$TXT"
assert_grep "the reason is printed, escaped" 'a\x1b[2Jb\x9bc' "$TXT"
# #639: --json escapes what json.dumps leaves as it is (C1, DEL, bidi controls); a printable character stays readable
REC="$T/rec-esc-json.jsonl"
printf '%s\n' '{"repo": "x", "issue": 5, "created_at": "t", "mode": "early", "rounds": [{"to_fix": "1\u009b"}], "reason": "\u7d50\u8ad6 a\u001b[2J\u009b\u007f\u202eb\u2066c\udb40\udc01"}' > "$REC"
SUM=$(IDD_STOP_LOG="$REC" python3 "$LOG" summary --json)
assert_eq "--json: nothing that is not printable is in the output" "[]" \
  "$(printf '%s' "$SUM" | python3 -c 'import sys; print([hex(ord(c)) for c in sys.stdin.buffer.read().decode("utf-8") if not c.isprintable()])')"
assert_grep "--json: a printable character is not escaped" "$(printf '\347\265\220\350\253\226')" "$SUM"
assert_eq "--json: and it reads back as the stored text" True \
  "$(printf '%s' "$SUM" | python3 -c 'import json,sys; d=json.loads(sys.stdin.buffer.read().decode("utf-8")); m=d["modes"]["early"]; print(list(m["reasons"]) == [json.loads(open(sys.argv[1]).read())["reason"]] and m["to_fix"] == ["1\x9b"])' "$REC")"
# a last line without its newline does not swallow the next line appended
REC="$T/rec-nl.jsonl"
printf '%s' '{"repo": "x", "issue": 7, "created_at": "t", "mode": "early", "rounds": []}' > "$REC"
append "$T/m1" 31 '{"decision": "stop", "merge": true, "mode": "early", "reason": "clean", "decided": true}'
SUM=$(IDD_STOP_LOG="$REC" python3 "$LOG" summary --json)
assert_eq "both lines are read" "0 2" "$(printf '%s' "$SUM" | jq -r '"\(.unreadable_lines) \(.modes.early.runs)"')"
# the default record path, when IDD_STOP_LOG is not set
DH="$T/home"; mkdir -p "$DH"
env -u IDD_STOP_LOG HOME="$DH" python3 "$LOG" append --cwd "$T/m1" --repo $REPO --issue 31 \
  --answer '{"decision": "stop", "merge": true, "mode": "early", "reason": "clean", "decided": true}' --gate '{"status": "clean"}'
assert_eq "without IDD_STOP_LOG the record is ~/.claude/.idd/stop-mode-runs.jsonl" 1 "$(lines "$DH/.claude/.idd/stop-mode-runs.jsonl")"
# append writes no bytecode into the plugin directory
NB="$T/nobyte"; mkdir -p "$NB/scripts"; cp "$LOG" "$CS" "$NB/scripts/"; cp -R "$PLUGIN/scripts/lib" "$NB/scripts/lib"
find "$NB" -name __pycache__ -prune -exec rm -rf {} +
IDD_STOP_LOG="$T/rec-nb.jsonl" python3 "$NB/scripts/stop-mode-log.py" append --cwd "$T/m1" --repo $REPO --issue 31 \
  --answer '{"decision": "stop", "merge": true, "mode": "early", "reason": "clean", "decided": true}'
assert_eq "append leaves no __pycache__" 0 "$(find "$NB" -name __pycache__ | wc -l | tr -d ' ')"

echo "── every run counts from its start (#622)"
record() { REC="$T/$1.jsonl"; export IDD_STOP_LOG="$REC"; }     # the record that init, append and summary use from here on
rid() { jq -r .run_id "$1/.claude/.idd/state/idd-all-run-$2.json"; }     # of the run that is recorded at <dir> for <issue>
ask() { python3 "$CS" next --cwd "$1" --repo $REPO --issue "$2" --run-id "$3"; }     # <dir> <issue> <run_id>
own() { # <dir> <issue> <run_id> <answer json> : append as the block of Phase 4 calls it, with the run's own id
  python3 "$LOG" append --cwd "$1" --repo $REPO --issue "$2" --answer "$4" --run-id "$3" \
    --gate-file "$1/.claude/.idd/state/idd-all-gate-$2.json"
}
counts() { # <mode> [summary arguments] : starts clean other_end no_end replaced clean_at_most
  local mode=$1; shift
  python3 "$LOG" summary --json ${1+"$@"} | jq -r --arg m "$mode" '.modes[$m] | "\(.starts) \(.clean) \(.other_end) \(.no_end) \(.replaced) \(.clean_at_most)"'
}
gate_read() { # <dir> <issue> <more fields of the newest round> <other fields of the latest gate read>, as the gate records them
  python3 - "$1/.claude/.idd/state/idd-all-run-$2.json" "$3" "$4" <<'PY'
import json, sys
p, more, last = sys.argv[1], json.loads(sys.argv[2]), json.loads(sys.argv[3])
st = json.load(open(p))
cur = st["rounds"][-1]
cur.update(more)
same = ("status", "report_id", "sha", "rejected", "coverage_complete", "reviewers_complete")
st["last_gate"] = dict({k: cur.get(k) for k in same}, **last)
json.dump(st, open(p, "w"))
PY
}
# spectra-scenario: idd-pr-hitl-modes / a run is recorded from its start, under its own id / what init and append write under a run's id
init_s() { # <dir> <stop mode> : init for issue 51 as Step 0.7 calls it
  mkdir -p "$1"
  python3 "$CS" init --cwd "$1" --repo $REPO --issue 51 --path PR --requested-path PR --interaction unattended \
    --branch idd/51-x --default main --review no --in-chain no --stop "$2" --merged-branch delete --rest-root none --rest-token none
}
record s-init
OUT=$(init_s "$T/s1" early); RC=$?
assert_exit "init of a run with a stop mode" 0 "$RC"
assert_eq "… records one start, under the run_id it printed" "1 start $(printf '%s\n' "$OUT" | sed -n 's/^run_id: //p')" \
  "$(lines "$REC") $(jq -r '"\(.event) \(.run_id)"' "$REC" 2>/dev/null)"
assert_eq "… with the repository, the issue, the start time and the flags of the run" "octo/demo 51 early unattended false false true" \
  "$(jq -r --arg at "$(jq -r .created_at "$T/s1/.claude/.idd/state/idd-all-run-51.json")" \
    '"\(.repo) \(.issue) \(.mode) \(.interaction) \(.review) \(.in_chain) \(.created_at == $at)"' "$REC" 2>/dev/null)"
init_s "$T/s1" none > /dev/null
assert_eq "init of a run without a stop mode records no start" 1 "$(lines "$REC")"
echo target > "$T/s-target.txt"; ln -s "$T/s-target.txt" "$T/s-link.jsonl"     # refused for every account, root included
OUT=$(IDD_STOP_LOG="$T/s-link.jsonl" init_s "$T/s1" early 2>"$T/s-err"); RC=$?
assert_exit "a start that cannot be recorded: init ends with 0" 0 "$RC"
assert_eq "… prints the run state and the run_id as ever" "$T/s1/.claude/.idd/state/idd-all-run-51.json run_id: $(rid "$T/s1" 51)" \
  "$(printf '%s' "$OUT" | sed "s|^.*$T/s1/|$T/s1/|" | tr '\n' ' ')"
assert_eq "… and says so in one line on stderr" "1 1" \
  "$(wc -l < "$T/s-err" | tr -d ' ') $(grep -c "the start of this run is not in the stop-mode record" "$T/s-err")"
assert_grep "… that the run goes on without it" "and the run goes on without it" "$(cat "$T/s-err")"
assert_eq "… with nothing written through the link" target "$(cat "$T/s-target.txt")"

# a fix answer of next: the run is not over, and what it has cost so far is kept
record s-fix
run_state "$T/s2" 52 exhaustive-blocking "not_clean:2:0"; gate_read "$T/s2" 52 '{}' '{}'; A=$(rid "$T/s2" 52)
ANS=$(ask "$T/s2" 52 "$A")
assert_eq "next answers fix" fix "$(printf '%s' "$ANS" | jq -r .decision)"
own "$T/s2" 52 "$A" "$ANS"
assert_eq "a fix answer with the run's id → one line fix, with its rounds" "start fix 2" \
  "$(jq -rs '"\(.[0].event) \(.[1].event) \(.[1].rounds | map(.to_fix) | join(","))"' "$REC")"
assert_eq "… and the run counts as one without a recorded ending" "1 0 0 1 0 1" "$(counts exhaustive-blocking)"
assert_eq "… with its to-fix sequence so far" "0 2" \
  "$(python3 "$LOG" summary --json | jq -r '.modes["exhaustive-blocking"] | "\(.runs) \(.no_end_to_fix | join(","))"')"
python3 - "$T/s2/.claude/.idd/state/idd-all-run-52.json" <<'PY'
import json, sys
st = json.load(open(sys.argv[1]))
st["rounds"].append(dict(st["rounds"][0], round=2, sha="f" * 40, status="clean", blocking=0, report_id=1002))
json.dump(st, open(sys.argv[1], "w"))
PY
gate_read "$T/s2" 52 '{}' '{}'
ANS=$(ask "$T/s2" 52 "$A"); own "$T/s2" 52 "$A" "$ANS"
assert_eq "the same run stops after the fix: one start, one clean ending" "1 1 0 0 0 1" "$(counts exhaustive-blocking)"
assert_eq "… and one run with an ending, to-fix 2 → 0" "1 2 → 0" \
  "$(python3 "$LOG" summary --json | jq -r '.modes["exhaustive-blocking"] | "\(.runs) \(.to_fix | join(","))"')"

# another /idd-all begins after next answered and before append: its init has removed the gate's answer (#639)
record s-window
run_state "$T/s3" 53 exhaustive-blocking "not_clean:1:0,clean:0:0"; gate_read "$T/s3" 53 '{}' '{}'; A=$(rid "$T/s3" 53)
GF="$T/s3/.claude/.idd/state/idd-all-gate-53.json"; printf '%s\n' '{"status": "clean", "round": 2}' > "$GF"
ANS=$(ask "$T/s3" 53 "$A")
run_state "$T/s3" 53 early "not_clean:9:9"; B=$(rid "$T/s3" 53)
assert_file_absent "the init of the other run removed the gate's answer" "$GF"
ERR=$(own "$T/s3" 53 "$A" "$ANS" 2>&1); RC=$?
assert_eq "append with the run's id says nothing and ends with 0" "0 " "$RC $ERR"
assert_eq "… the ending is there under the run's own id, mode and rounds" "end $A exhaustive-blocking 1,0 true" \
  "$(tail -1 "$REC" | jq -r '"\(.event) \(.run_id) \(.mode) \(.rounds | map(.to_fix) | join(",")) \(.clean)"')"
assert_eq "… at the start time of the run's own start line" "start $A true" \
  "$(jq -rs '"\(.[0].event) \(.[0].run_id) \(.[0].created_at == .[-1].created_at)"' "$REC")"
assert_eq "… and the other run has its start and nothing else" start "$(jq -r --arg b "$B" 'select(.run_id == $b) | .event' "$REC")"

# the other run was there before next answered: next says replaced
record s-replaced
run_state "$T/s4" 54 exhaustive-all ""; A=$(rid "$T/s4" 54)
run_state "$T/s4" 54 early ""; B=$(rid "$T/s4" 54)
ANS=$(ask "$T/s4" 54 "$A"); own "$T/s4" 54 "$A" "$ANS"
assert_eq "next answered replaced, append with the run's id → one line replaced, under that id" "replaced $A exhaustive-all" \
  "$(tail -1 "$REC" | jq -r '"\(.event) \(.run_id) \(.mode)"')"
assert_eq "… the run counts as one without an ending that was replaced, so it cannot end clean any more" "1 0 0 1 1 0" "$(counts exhaustive-all)"
append "$T/s4" 54 "$ANS"
assert_eq "… without the run's id the same answer writes nothing" 3 "$(lines "$REC")"
run_state "$T/s6" 55 early "clean:0:0"; A=$(rid "$T/s6" 55)
echo broken > "$T/s6/.claude/.idd/state/idd-all-run-55.json"
ANS=$(ask "$T/s6" 55 "$A"); own "$T/s6" 55 "$A" "$ANS"
assert_eq "a run state that cannot be read: the ending is recorded from the run's start line" "end $A early false 0" \
  "$(tail -1 "$REC" | jq -r '"\(.event) \(.run_id) \(.mode) \(.decided) \(.rounds | length)"')"
ERR=$(own "$T/s4" 54 "00000000000000aa" '{"decision": "stop", "merge": false, "mode": null, "decided": true, "rounds": []}' 2>&1); RC=$?
assert_eq "a run that has neither the state on disk nor a start in the record: nothing, without a message" "0 5 " "$RC $(lines "$REC") $ERR"
ERR=$(own "$T/s4" 54 "not-an-id" "$ANS" 2>&1); RC=$?
assert_eq "a run id that is none is a usage error, and nothing is written" "64 5" "$RC $(lines "$REC")"
# the run state is only gone (a reset by hand): next answers as for a replaced run
record s-gone
run_state "$T/s10" 56 early "not_clean:1:0"; A=$(rid "$T/s10" 56)
python3 "$CS" reset --cwd "$T/s10" --issue 56 > /dev/null
ANS=$(ask "$T/s10" 56 "$A"); own "$T/s10" 56 "$A" "$ANS"
assert_eq "the run state is gone: one line replaced, under the run's id" "replaced $A early" \
  "$(tail -1 "$REC" | jq -r '"\(.event) \(.run_id) \(.mode)"')"
assert_grep "… and the summary does not say that another run took over" \
  "1 without a recorded ending (1 of them replaced by another run, or its run state gone)" "$(python3 "$LOG" summary)"
# the id of a run of another issue, copied into the block: next says replaced, and that run's line is not written
record s-wrong
run_state "$T/s7" 57 early ""; A=$(rid "$T/s7" 57); run_state "$T/s8" 58 early ""
ANS=$(ask "$T/s8" 58 "$A"); ERR=$(own "$T/s8" 58 "$A" "$ANS" 2>&1); RC=$?
assert_eq "the id of a run of issue 57 given for issue 58: nothing is written" "0 2 start,start" \
  "$RC $(lines "$REC") $(jq -rs 'map(.event) | join(",")' "$REC")"
assert_grep "… and append says whose id it is" "run $A is of issue 57 of \"octo/demo\" in the record, not of issue 58" "$ERR"
# what is at the path of the record is read as it is written: a regular file, no link followed, nothing waited for
record s-unread
run_state "$T/s9" 59 early ""; A=$(rid "$T/s9" 59); run_state "$T/s9" 59 early ""; ANS=$(ask "$T/s9" 59 "$A")
mkdir "$T/s-dir.jsonl"; mkfifo "$T/s-fifo.jsonl"; ln -s "$REC" "$T/s-read-link.jsonl"
within() { # <command...> : run under a time limit, so that one that waits on a FIFO fails and does not hang
  python3 -c 'import subprocess, sys
try: r = subprocess.run(sys.argv[1:], capture_output=True, text=True, timeout=20); print("rc", r.returncode, r.stderr)
except subprocess.TimeoutExpired: print("timed out")' "$@"
}
for K in dir fifo read-link; do
  OUT=$(IDD_STOP_LOG="$T/s-$K.jsonl" within python3 "$LOG" append --cwd "$T/s9" --repo $REPO --issue 59 --answer "$ANS" --run-id "$A")
  assert_grep "a record that is a $K: append ends with 1 and says that it could not read it" "rc 1 stop-mode-log: could not read" "$OUT"
  OUT=$(IDD_STOP_LOG="$T/s-$K.jsonl" within python3 "$LOG" summary)
  assert_grep "… and so does summary" "rc 1 stop-mode-log: could not read" "$OUT"
done
assert_eq "… and nothing was written through the link" 2 "$(lines "$REC")"
python3 -c 'print("[" * 200000)' >> "$REC"
own "$T/s9" 59 "$A" "$ANS" 2>/dev/null; RC=$?
assert_eq "a line nested too deeply to be read does not lose the line of this run" "0 replaced $A" \
  "$RC $(tail -1 "$REC" | jq -r '"\(.event) \(.run_id)"' 2>/dev/null)"
assert_eq "… and summary counts it as unreadable" 1 "$(python3 "$LOG" summary --json 2>/dev/null | jq -r .unreadable_lines)"

# spectra-scenario: idd-pr-hitl-modes / the share of clean endings is given of all runs that started / when an ending is clean
record s-clean
run_state "$T/c1" 61 exhaustive-all "clean:0:0"; gate_read "$T/c1" 61 '{}' '{}'
run_state "$T/c2" 62 exhaustive-all "clean:0:1"; gate_read "$T/c2" 62 '{"low_in_scope": 1}' '{"status": "unparseable", "reason": "x"}'
run_state "$T/c3" 63 exhaustive-all "clean:0:1"; gate_read "$T/c3" 63 '{"low_in_scope": 1}' '{}'
run_state "$T/c4" 64 exhaustive-all "clean:0:0"; gate_read "$T/c4" 64 '{"rejected": 1}' '{}'
run_state "$T/c5" 65 exhaustive-all "not_clean:0:1"; gate_read "$T/c5" 65 '{}' '{}'
S5="$T/c5/.claude/.idd/state/idd-all-run-65.json"; jq '.in_chain = true' "$S5" > "$T/s5" && cp "$T/s5" "$S5"     # a sub-run of a chain
run_state "$T/c6" 66 exhaustive-all "clean:0:0"; gate_read "$T/c6" 66 '{"reviewers_complete": false}' '{}'     # a degraded verify
run_state "$T/c7" 67 early "clean:0:1"; gate_read "$T/c7" 67 '{"low_in_scope": 1}' '{}'
run_state "$T/c8" 68 exhaustive-blocking "clean:0:1"; gate_read "$T/c8" 68 '{"low_in_scope": 1}' '{}'
for k in 6 7 8 1 2 3 4 5; do
  A=$(rid "$T/c$k" 6$k); ANS=$(ask "$T/c$k" 6$k "$A"); own "$T/c$k" 6$k "$A" "$ANS"
  [ "$k" != 3 ] || { ANS=$(ask "$T/c3" 63 "$A"); own "$T/c3" 63 "$A" "$ANS"; }     # asked again with no new report: a stop
done
assert_eq "next left nothing to fix for the sub-run of a chain, which does not fix its In-scope fix finding" "stop 0" \
  "$(printf '%s' "$ANS" | jq -r '"\(.decision) \(.to_fix)"')"
assert_eq "… while clean says nothing about a missing reviewer, nor about a LOW finding the mode does not count" \
  "66 clean true false,67 clean true true,68 clean true true" \
  "$(jq -rs '[.[] | select(.event == "end" and .issue > 65) | "\(.issue) \(.rounds[-1].status) \(.clean) \(.next_merge)"] | join(",")' "$REC")"
assert_eq "of the others only the run that left nothing ended clean: not an unreadable gate result after a clean round, a LOW finding left without a new report, a Rejected row, or the sub-run" \
  "61 clean true,62 clean false,63 clean false,64 clean false,65 not_clean false" \
  "$(jq -rs '[.[] | select(.event == "end" and .issue < 66) | "\(.issue) \(.rounds[-1].status) \(.clean)"] | join(",")' "$REC")"
assert_eq "… which the summary counts" "6 2 4 0 0 2" "$(counts exhaustive-all)"

# spectra-scenario: idd-pr-hitl-modes / the share of clean endings is given of all runs that started / ten starts of each mode
# The numbers of the issue: of the endings alone A has 3 of 5 and B 5 of 10, of the starts A has 3 of 10 and B 5 of 10.
record s-ten
python3 - "$LOG" "$T/ten" <<'PY'
import contextlib, importlib.util, io, json, os, sys
log, top = sys.argv[1:]
spec = importlib.util.spec_from_file_location("sml", log); sml = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sml)
cs = sml.close_stage()
sml.close_stage = lambda: cs        # one import of it for all the calls
def init(n, mode):
    here = os.path.join(top, str(n)); os.makedirs(here)
    with contextlib.redirect_stdout(io.StringIO()) as out:
        rc = cs.main(["init", "--cwd", here, "--repo", "octo/demo", "--issue", str(n), "--path", "PR", "--requested-path", "PR",
                      "--interaction", "unattended", "--branch", f"idd/{n}-x", "--default", "main", "--review", "no", "--in-chain", "no",
                      "--stop", mode, "--merged-branch", "delete", "--rest-root", "none", "--rest-token", "none"])
    assert rc == 0
    return here, out.getvalue().split("run_id: ")[1].strip()
def end(n, here, rid, left):
    path = os.path.join(here, ".claude", ".idd", "state", f"idd-all-run-{n}.json")
    st = json.load(open(path))
    st["rounds"] = [{"round": 1, "sha": "a" * 40, "status": "not_clean" if left else "clean", "blocking": left, "in_scope": 0,
                     "report_id": 1, "coverage_complete": True}]
    json.dump(st, open(path, "w"))
    answer = {"decision": "stop", "merge": not left, "decided": True, "reason": "x", "round": 1, "to_fix": left}
    assert sml.main(["append", "--cwd", here, "--repo", "octo/demo", "--issue", str(n), "--run-id", rid, "--answer", json.dumps(answer)]) == 0
for first, mode, ends in ((100, "exhaustive-all", [0, 0, 0, 2, 2]), (200, "exhaustive-blocking", [0] * 5 + [2] * 5)):
    for k in range(10):
        here, rid = init(first + k, mode)
        if k < len(ends):
            end(first + k, here, rid, ends[k])
PY
assert_eq "A: 10 starts, 3 ended clean, 2 otherwise, 5 without an ending, so 8 at most" "10 3 2 5 0 8" "$(counts exhaustive-all)"
assert_eq "B: 10 starts, 5 ended clean, 5 otherwise" "10 5 5 0 0 5" "$(counts exhaustive-blocking)"
TXT=$(python3 "$LOG" summary)
assert_grep "the text gives A of all its starts, with what is still open" "ended clean: 3 of 10 known, at most 8 of 10" "$TXT"
assert_grep "… and B, where nothing is open" "ended clean: 5 of 10" "$TXT"
refute_grep "… with no upper bound for B" "5 of 10 known" "$TXT"
refute_grep "… and no percentage" "%" "$TXT"
A=$(rid "$T/ten/109" 109); run_state "$T/ten/109" 109 early ""
ANS=$(ask "$T/ten/109" 109 "$A"); own "$T/ten/109" 109 "$A" "$ANS"
assert_eq "one of A's open runs was replaced: 7 at most" "10 3 2 5 1 7" "$(counts exhaustive-all)"
TXT=$(python3 "$LOG" summary)
assert_grep "… in the text too" "ended clean: 3 of 10 known, at most 7 of 10" "$TXT"
assert_grep "… which names it" "5 without a recorded ending (1 of them replaced by another run, or its run state gone)" "$TXT"

# spectra-scenario: idd-pr-hitl-modes / the share of clean endings is given of all runs that started / runs compared over the same time
record s-hours
python3 - "$REC" <<'PY'
import datetime, json, sys
now = datetime.datetime.now(datetime.timezone.utc)
def at(hours):
    return (now + datetime.timedelta(hours=hours)).strftime("%Y-%m-%dT%H:%M:%SZ")
def line(event, run, start, written=None, **more):
    rec = {"event": event, "run_id": run * 16, "repo": "octo/demo", "issue": 1, "created_at": at(start), "mode": "early"}
    print(json.dumps(dict(rec, **more) if written is None else dict(rec, written_at=at(written), **more)), file=fh)
with open(sys.argv[1], "w") as fh:
    line("start", "a", -1); line("end", "a", -1, -0.5, clean=True, rounds=[])
    line("start", "b", -50); line("end", "b", -50, -40, clean=True, rounds=[])
    line("start", "c", -50); line("end", "c", -50, -20, clean=True, rounds=[])
    line("start", "d", -50); line("fix", "d", -50, -48, rounds=[{"to_fix": 4}]); line("replaced", "d", -50, -20)
    line("start", "e", -50); line("end", "e", -50, -40, clean=True, rounds=[]); line("fix", "e", -50, -38, rounds=[{"to_fix": 3}])
    line("start", "f", -50); line("end", "f", -50, -40, clean=True, rounds=[]); line("replaced", "f", -50, -38)
    line("end", "9", -50, -40, clean=True, rounds=[])      # no start
PY
assert_eq "without --hours every run and every line counts; the last fix or end line decides, and a run with an ending is not a replaced one" \
  "6 4 0 2 1 5" "$(counts early)"
assert_eq "--hours 24: not the run of an hour ago, nor what was written 30 hours after its start" "5 2 0 3 0 5" "$(counts early --hours 24)"
assert_eq "… nor the ending without a start, which is listed apart without --hours" "1 5, 0 2" \
  "$(python3 "$LOG" summary --json | jq -r '.modes.early | "\(.without_start) \(.runs)"'), $(python3 "$LOG" summary --hours 24 --json | jq -r '.modes.early | "\(.without_start) \(.runs)"')"
assert_eq "… the output says how many starts are left out" "24 1" "$(python3 "$LOG" summary --hours 24 --json | jq -r '"\(.hours) \(.too_recent)"')"
assert_grep "… the text too" "1 more recent start(s) left out" "$(python3 "$LOG" summary --hours 24)"
for BAD in "--hours" "--hours 0" "--hours x" "--hours 24 --hours 24" "--json --json"; do
  python3 "$LOG" summary $BAD > /dev/null 2>&1; RC=$?
  assert_exit "summary $BAD is a usage error" 64 "$RC"
done
# spectra-scenario: idd-pr-hitl-modes / the share of clean endings is given of all runs that started / a line from before and two starts in one second
record s-old
printf '%s\n' '{"event": "start", "run_id": "aaaaaaaaaaaaaaaa", "repo": "x", "issue": 1, "created_at": "2026-12-01T00:00:00Z", "mode": "early"}' \
  '{"event": "start", "run_id": "bbbbbbbbbbbbbbbb", "repo": "x", "issue": 1, "created_at": "2026-12-01T00:00:00Z", "mode": "early"}' > "$REC"
assert_eq "two starts of one issue in the same second are two runs" "2 0 0 2 0 2" "$(counts early)"
printf '%s\n' '{"repo": "x", "issue": 2, "created_at": "2026-11-25T00:00:00Z", "mode": "early", "rounds": [], "next_merge": true, "reason": "clean"}' \
  '{"event": "later", "run_id": "cccccccccccccccc", "repo": "x", "issue": 3, "created_at": "2026-12-01T00:00:00Z", "mode": "early"}' \
  '{"event": "start", "run_id": 7, "repo": "x", "issue": 3, "created_at": "2026-12-01T00:00:00Z", "mode": "early"}' \
  '{"event": "start", "run_id": "dddddddddddddddd", "repo": "x", "issue": 3, "created_at": "soon", "mode": "early"}' >> "$REC"
assert_eq "a line from before, with no event and no run_id, is an ending without a start: in no ratio, and still one of the endings" "2 0 0 2 0 2 1 1" \
  "$(counts early) $(python3 "$LOG" summary --json | jq -r '.modes.early | "\(.without_start) \(.runs)"')"
assert_eq "an event, a run id or a start time init and append do not write is an unreadable line" 3 \
  "$(python3 "$LOG" summary --json | jq -r .unreadable_lines)"
assert_grep "the text lists it apart" "1 run(s) without a recorded start, in none of the numbers above" "$(python3 "$LOG" summary)"
printf '%s\n' '{"event": "fix", "run_id": "eeeeeeeeeeeeeeee", "repo": "x", "issue": 4, "created_at": "2026-12-01T00:00:00Z", "mode": "early", "rounds": [{"to_fix": 4}], "clean": false}' >> "$REC"
assert_eq "a fix line of a run without a start: in none of the starts either, and no ending" "2 0 0 2 0 2 2 1" \
  "$(counts early) $(python3 "$LOG" summary --json | jq -r '.modes.early | "\(.without_start) \(.runs)"')"
TXT=$(python3 "$LOG" summary)
assert_grep "… and its to-fix count so far is shown" "without an ending, to-fix so far 4" "$TXT"
assert_eq "… below the line that says what is in none of the numbers above it" "2 run(s) without a recorded start, in none of the numbers above" \
  "$(printf '%s\n' "$TXT" | grep -B 9 'to-fix so far 4' | grep -o '[0-9]* run(s) without a recorded start.*')"
export IDD_STOP_LOG="$T/starts.jsonl"

echo "── the Phase 4 next block of idd-all"
# The fenced bash block that runs `next` (not the --read-only one of Phase 5c).
BLOCK="$T/next-block.sh"
awk '/^```bash$/{inb=1; buf=""; next} /^```$/ && inb {inb=0; if (buf ~ /NEXT_JSON=\$\(python3/) {printf "%s", buf; exit} next} inb {buf = buf $0 "\n"}' \
  "$SKILL" > "$BLOCK"
assert_grep "the next block was found" 'close-stage.py" next' "$(cat "$BLOCK")"
assert_grep "the next block calls stop-mode-log append" 'stop-mode-log.py" append' "$(cat "$BLOCK")"
assert_grep "… and says not to run it again for a record that was not written, whatever the reason (#639)" \
  "Whatever the reason, do not run this block again for a record that was not written" "$(grep '^#' "$BLOCK")"
assert_grep "… and why: asking next twice after a fix answer is a stop" "asking next twice after a fix answer turns it into a stop" "$(cat "$BLOCK")"
assert_grep "… with the gate file" '--gate-file "$CWD/.claude/.idd/state/idd-all-gate-$N.json"' "$(cat "$BLOCK")"
# #603 r3: the gate block keeps its answer in a file, which survives the Bash call (a variable does not)
# #623 r13: the block is chosen, and checked, by its command lines alone: a call left in a comment is no call
GBLOCK=$(python3 - "$SKILL" <<'EOF'
import re, sys
text = open(sys.argv[1]).read()
for block in re.findall(r"^```bash\n(.*?)^```$", text, re.S | re.M):
    code = "\n".join(l for l in block.splitlines() if not l.lstrip().startswith("#"))
    if re.search(r"GATE_JSON=\$\(python3", code):
        print(code)
        break
EOF
)
# #623 r14: the GATE_JSON command itself, its continued lines joined and what follows a ` #` (a comment) cut off, so
# a flag left in a comment does not count for the call
GCALL=$(printf '%s\n' "$GBLOCK" | python3 -c '
import re, sys
lines = sys.stdin.read().splitlines()
for k, l in enumerate(lines):
    if re.search(r"GATE_JSON=\$\(python3", l):
        cmd = l
        while cmd.endswith("\\") and k + 1 < len(lines):
            k += 1
            cmd = cmd[:-1] + " " + lines[k]
        print(cmd.split(" #")[0])
        break')
# spec-example: idd-pr-hitl-modes / the gate block has the gate write its answer
# #623: the gate writes the file itself, through close-stage's guards; the block has no shell redirect to it
# #623 r16: read as shell words, so `yes` is a word of its own and nothing is added to the call
assert_eq "the gate block asks the gate to write its answer" ok "$(printf '%s' "$GCALL" | python3 -c '
import shlex, sys
cmd = sys.stdin.read().strip()
pre = "GATE_JSON=$("
# r17: the quotes are kept (posix=False), so "$CWD" is told from $CWD and from a literal $CWD in single quotes
words = shlex.split(cmd[len(pre):-1], posix=False) if cmd.startswith(pre) and cmd.endswith(")") else []
want = ["python3", "\"${CLAUDE_PLUGIN_ROOT}/scripts/close-stage.py\"", "gate", "--cwd", "\"$CWD\"", "--repo",
        "\"$GITHUB_REPO\"", "--issue", "\"$N\"", "--sha", "\"$HEAD_SHA\"", "\"${GATE_BASE[@]}\"",
        "${RUN_ID:+--run-id}", "${RUN_ID:+\"$RUN_ID\"}", "--write-answer",   # #618: the run_id init printed
        "yes", "\"${REST_TOKEN_ARG[@]}\""]   # #478: the token of a rest run, an empty array otherwise
print("ok" if words == want else words or cmd)')"
assert_eq "… and does not redirect into the gate file" 0 "$(printf '%s' "$GBLOCK" | grep -c '> *"$CWD/.claude/.idd/state/idd-all-gate')"
# #623 r12: any spelling — no command of the block names the gate file, and nothing in it writes to a file (a redirect
# goes only to a descriptor or /dev/null, and there is no tee); comment lines are left out
assert_eq "… nor writes it any other way" ok "$(printf '%s' "$GBLOCK" | python3 -c '
import re, sys
code = [l for l in sys.stdin.read().splitlines() if not l.lstrip().startswith("#")]
named = [l for l in code if "idd-all-gate" in l]
written = [m.group(0) for l in code for m in re.finditer(r"[0-9]*>>?[|]?[ \t]*([^ \t;|)]*)", l)
           if not re.fullmatch(r"&([0-9]+|-)", m.group(1)) and m.group(1) != "/dev/null"]   # r14: >&word writes a file
import os, shlex
def words(l):     # r16: shell words, quotes taken off and | ; & ( ) split, so a quoted path to tee is found too
    try:
        lex = shlex.shlex(l, posix=True, punctuation_chars=True)
        lex.whitespace_split = True
        return list(lex)
    except ValueError:
        return l.split()
teed = [l for l in code if re.search(r"(^|[|;&( \t])(\S*/)?tee([ \t]|$)", l)   # r15: by a path too
        or any(os.path.basename(w) == "tee" for w in words(l))]
print("ok" if not (named or written or teed) else [named, written, teed])')"
# #623 r18: the block run with stand-ins for the only commands it may call (gh, git, jq, python3), each recording its
# arguments: any other command is not found, and the block leaves no file in its directory or home
RB="$T/run-gate-block"; mkdir -p "$RB/bin" "$RB/cwd/.claude/.idd/state" "$RB/home"
cat > "$RB/bin/stub" <<'EOF'
#!/bin/sh
{ printf '%s' "${0##*/}"; for a in "$@"; do printf ' [%s]' "$a"; done; printf '\n'; } >> "$CALLS"
case "${0##*/}" in
  gh) echo main ;;
  git) echo 0123456789abcdef0123456789abcdef01234567 ;;
  jq) echo yes ;;
  python3) echo '{"status": "clean"}' ;;
esac
EOF
chmod +x "$RB/bin/stub"
for c in gh git jq python3; do ln -s stub "$RB/bin/$c"; done
# r19: bash's DEBUG trap, inherited by command substitutions (set -T), records every command the block runs, by
# any path; the directory and home are listed before and after, every kind of entry
cat > "$RB/runner.sh" <<'EOF'
set -T
trap 'printf "%s\n" "$BASH_COMMAND" >> "$TRACE"' DEBUG
EOF
printf '%s\n' "$GBLOCK" >> "$RB/runner.sh"
RBBEFORE=$(cd "$RB" && find cwd home | LC_ALL=C sort)
(cd "$RB/cwd" && env -i PATH="$RB/bin" HOME="$RB/home" CALLS="$RB/calls" TRACE="$RB/trace" CWD="$RB/cwd" N=41 \
  GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT=/plugin /bin/bash "$RB/runner.sh") >"$RB/out" 2>"$RB/err"; RBRC=$?
assert_eq "the gate block run with stand-ins: exit 0, and no command it calls is missing" "0 0" "$RBRC $(grep -c 'not found' "$RB/err")"
assert_eq "… it calls gh, git three times, jq and python3, and nothing else" "gh git git git jq python3" \
  "$(awk '{printf "%s%s", (NR > 1 ? " " : ""), $1}' "$RB/calls" 2>/dev/null)"
RBSUB=$(python3 - "$RB/calls" <<'EOF'
import re, sys
out = []
for line in open(sys.argv[1]):
    name, args = line.split(" ", 1)[0].strip(), re.findall(r"\[([^]]*)\]", line)
    if name == "gh":
        out.append(" ".join(args[:2]))
    elif name == "git":
        rest = args[2:] if args[:1] == ["-C"] else args
        out.append(rest[0] if rest else "?")
    elif name == "python3":
        out.append(args[1] if len(args) > 1 and args[0] == "/plugin/scripts/close-stage.py" else "?")
print(", ".join(out))
EOF
)
assert_eq "… gh reads the repository, git fetches, reads the head and the merge base, python3 runs the gate" \
  "api repos/o/r, fetch, rev-parse, merge-base, gate" "$RBSUB"
RBCMDS=$(python3 - "$RB/trace" <<'EOF'
import re, sys
def command_word(line):     # the first word once leading assignments (NAME=value, the value balanced) are taken off
    s = line.strip()
    while re.match(r"[A-Za-z_][A-Za-z0-9_]*=", s):
        i, depth, quote = s.index("=") + 1, 0, None
        while i < len(s):
            c = s[i]
            if quote:
                if c == quote:
                    quote = None
                elif c == "\\" and quote == '"':
                    i += 1
            elif c in "'\"":
                quote = c
            elif c == "\\":
                i += 1
            elif c == "(":
                depth += 1
            elif c == ")":
                depth -= 1
            elif c.isspace() and depth == 0:
                break
            i += 1
        s = s[i:].lstrip()
    return s.split()[0] if s else ""
allowed = {"", "case", "[", "echo", "exit", "gh", "git", "jq", "python3"}
print(" ".join(sorted({w for w in map(command_word, open(sys.argv[1])) if w not in allowed})) or "ok")
EOF
)
assert_eq "… every command it runs, by name or by path (bash's DEBUG trace), is one of these or case, [, echo, exit" ok "$RBCMDS"
assert_eq "… and the block leaves no entry of any kind in its directory or home" "$RBBEFORE" \
  "$(cd "$RB" && find cwd home | LC_ALL=C sort)"

# spec-example: idd-pr-hitl-modes / append reads only this issue's gate file and never through a symbolic link
run_state "$T/g1" 41 exhaustive-blocking "not_clean:0:1"
GA='{"decision": "stop", "merge": false, "mode": "exhaustive-blocking", "reason": "x", "decided": true}'
GD="$T/g1/.claude/.idd/state"
printf '%s\n' '{"status": "not_clean", "blocking": 0}' > "$T/planted.json"
ln -sf "$T/planted.json" "$GD/idd-all-gate-41.json"
OUT=$(IDD_STOP_LOG="$T/rec-g1.jsonl" python3 "$LOG" append --cwd "$T/g1" --repo $REPO --issue 41 --answer "$GA" \
  --gate-file "$GD/idd-all-gate-41.json" 2>&1)
assert_eq "a gate file that is a symbolic link: no record" 0 "$(lines "$T/rec-g1.jsonl")"
assert_grep "… and append says it cannot be read" "cannot be read" "$OUT"
rm -f "$GD/idd-all-gate-41.json"
mkdir -p "$T/elsewhere"; cp "$T/planted.json" "$T/elsewhere/idd-all-gate-41.json"     # #623 r1: the same name
OUT=$(IDD_STOP_LOG="$T/rec-g1.jsonl" python3 "$LOG" append --cwd "$T/g1" --repo $REPO --issue 41 --answer "$GA" \
  --gate-file "$T/elsewhere/idd-all-gate-41.json" 2>&1)
assert_eq "this issue's file name outside the state directory: no record" 0 "$(lines "$T/rec-g1.jsonl")"
assert_grep "… and append says it is not this issue's gate file" "is not this issue's gate file" "$OUT"
mkdir -p "$T/far/inner"; cp "$T/planted.json" "$T/far/idd-all-gate-41.json"; ln -s "$T/far/inner" "$GD/hop"
cp "$T/planted.json" "$GD/idd-all-gate-41.json"     # #623 r3: even with a valid answer in the state directory
OUT=$(IDD_STOP_LOG="$T/rec-g1.jsonl" python3 "$LOG" append --cwd "$T/g1" --repo $REPO --issue 41 --answer "$GA" \
  --gate-file "$GD/hop/../idd-all-gate-41.json" 2>&1)
assert_eq "a path whose .. after a link leads out of the state directory: no record" 0 "$(lines "$T/rec-g1.jsonl")"
assert_grep "… append says it is not this issue's gate file" "is not this issue's gate file" "$OUT"
rm -f "$GD/hop"
# #623 r4: a directory part the system cannot resolve (`missing/..`), with the valid answer still there
OUT=$(IDD_STOP_LOG="$T/rec-g1.jsonl" python3 "$LOG" append --cwd "$T/g1" --repo $REPO --issue 41 --answer "$GA" \
  --gate-file "$GD/missing/../idd-all-gate-41.json" 2>&1)
assert_eq "a path through a missing directory: no record" 0 "$(lines "$T/rec-g1.jsonl")"
assert_grep "… and append says it cannot be read" "cannot be read" "$OUT"
# #623 r6: what the path leads to is decided by one resolution and the guarded directory's identity, not by a second
# lookup: a realpath that answers "the state directory" for a directory elsewhere must not let the record through
OUT=$(IDD_STOP_LOG="$T/rec-g1.jsonl" python3 - "$LOG" "$T/g1" "$REPO" "$GA" "$T/elsewhere" "$GD" <<'EOF' 2>&1
import importlib.util, os, sys
log, cwd, repo, answer, elsewhere, state = sys.argv[1:]
spec = importlib.util.spec_from_file_location("sml", log); sml = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sml)
real = os.path.realpath
os.path.realpath = lambda p, *a, **k: real(state) if real(str(p)) == real(elsewhere) else real(p, *a, **k)
sys.exit(sml.main(["append", "--cwd", cwd, "--repo", repo, "--issue", "41", "--answer", answer,
                   "--gate-file", os.path.join(elsewhere, "idd-all-gate-41.json")]))
EOF
)
assert_eq "a second lookup that disagrees with the first: no record" 0 "$(lines "$T/rec-g1.jsonl")"
assert_grep "… and append says it is not this issue's gate file" "is not this issue's gate file" "$OUT"
# #623 r14: the directory part is looked up once: a later stat of it would answer another directory, and is not made
OUT=$(IDD_STOP_LOG="$T/rec-once.jsonl" python3 - "$LOG" "$T/g1" "$REPO" "$GA" "$GD" <<'EOF' 2>&1
import importlib.util, os, sys
log, cwd, repo, answer, state = sys.argv[1:]
spec = importlib.util.spec_from_file_location("sml", log); sml = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sml)
real_stat, calls = os.stat, []
def counted(p, *a, **k):
    if k.get("dir_fd") is None and isinstance(p, str) and p == state:
        calls.append(p)
        if len(calls) > 1:
            return real_stat("/")
    return real_stat(p, *a, **k)
os.stat = counted
rc = sml.main(["append", "--cwd", cwd, "--repo", repo, "--issue", "41", "--answer", answer,
               "--gate-file", os.path.join(state, "idd-all-gate-41.json")])
os.stat = real_stat
print("RC", rc, "LOOKUPS", len(calls))
EOF
)
assert_grep "the directory part of the gate file is looked up once" "LOOKUPS 1" "$OUT"
assert_eq "… and the record is written" 1 "$(lines "$T/rec-once.jsonl")"
rm -f "$GD/idd-all-gate-41.json"
printf '%s\n' '{"status": "not_clean", "blocking": 0}' > "$GD/idd-all-gate-42.json"
OUT=$(IDD_STOP_LOG="$T/rec-g1.jsonl" python3 "$LOG" append --cwd "$T/g1" --repo $REPO --issue 41 --answer "$GA" \
  --gate-file "$GD/idd-all-gate-42.json" 2>&1)
assert_eq "another issue's gate file: no record" 0 "$(lines "$T/rec-g1.jsonl")"
assert_grep "… and append says it is not this issue's gate file" "is not this issue's gate file" "$OUT"
mkdir "$GD/idd-all-gate-41.json"
OUT=$(IDD_STOP_LOG="$T/rec-g1.jsonl" python3 "$LOG" append --cwd "$T/g1" --repo $REPO --issue 41 --answer "$GA" \
  --gate-file "$GD/idd-all-gate-41.json" 2>&1)
assert_eq "a directory at the gate file: no record" 0 "$(lines "$T/rec-g1.jsonl")"
assert_grep "… and append says it is not a regular file" "is not a regular file" "$OUT"
rmdir "$GD/idd-all-gate-41.json"
mkfifo "$GD/idd-all-gate-41.json"
# #623 r1: a FIFO with no writer must not hold the open; run under a time limit so a regression fails, not hangs
OUT=$(IDD_STOP_LOG="$T/rec-g1.jsonl" python3 - "$LOG" "$T/g1" "$REPO" "$GA" "$GD/idd-all-gate-41.json" <<'EOF'
import subprocess, sys
log, cwd, repo, answer, path = sys.argv[1:]
try:
    r = subprocess.run([sys.executable, log, "append", "--cwd", cwd, "--repo", repo, "--issue", "41", "--answer",
                        answer, "--gate-file", path], capture_output=True, text=True, timeout=20)
    print(f"rc={r.returncode} {r.stderr}")
except subprocess.TimeoutExpired:
    print("timed out")
EOF
)
assert_eq "a FIFO at the gate file: no record" 0 "$(lines "$T/rec-g1.jsonl")"
assert_grep "… append does not wait on it and says it is not a regular file" "is not a regular file" "$OUT"
rm -f "$GD/idd-all-gate-41.json"
printf '%s\n' '{"status": "not_clean", "blocking": 0}' > "$GD/idd-all-gate-41.json"
# #623 r7: the read itself goes through the guarded directory: the gate file is opened by its fixed name relative to
# a directory descriptor, never by the path given
OUT=$(IDD_STOP_LOG="$T/rec-open.jsonl" python3 - "$LOG" "$T/g1" "$REPO" "$GA" "$GD/idd-all-gate-41.json" <<'EOF' 2>&1
import importlib.util, os, sys
log, cwd, repo, answer, path = sys.argv[1:]
spec = importlib.util.spec_from_file_location("sml", log); sml = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sml)
seen, guarded, real_open = [], [], os.open
def watched(p, flags, *a, **k):
    if os.path.basename(str(p)) == "idd-all-gate-41.json":
        seen.append((str(p), k.get("dir_fd")))
    return real_open(p, flags, *a, **k)
os.open = watched
load = sml.close_stage
def recording():           # #623 r8: the descriptor open_state_dir returns is the one the read goes through
    cs = load()
    real_osd = cs.open_state_dir
    def osd(c):
        fd = real_osd(c)
        guarded.append(fd)
        return fd
    cs.open_state_dir = osd
    return cs
sml.close_stage = recording
rc = sml.main(["append", "--cwd", cwd, "--repo", repo, "--issue", "41", "--answer", answer, "--gate-file", path])
print("OPENS", seen, "GUARDED", guarded)
assert rc == 0 and seen and all(p == "idd-all-gate-41.json" and fd in guarded for p, fd in seen), (seen, guarded)
print("BOUND")
EOF
)
assert_grep "the gate file is opened by its fixed name relative to the guarded directory" "BOUND" "$OUT"
assert_eq "… and the record is written" 1 "$(lines "$T/rec-open.jsonl")"
rm -f "$T/rec-open.jsonl"
# spec-example: idd-pr-hitl-modes / a state directory that changes after the check is not used
# #623 r9: the state directory is opened one component at a time, each relative to the one before and without
# following a link; and a component swapped for a link after the check stops the open (append: cannot be used)
OUT=$(python3 - "$LOG" "$T/g1" "$REPO" "$GA" "$GD/idd-all-gate-41.json" "$T" <<'EOF' 2>&1
import importlib.util, os, sys
log, cwd, repo, answer, path, tmp = sys.argv[1:]
spec = importlib.util.spec_from_file_location("sml", log); sml = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sml)
cs = sml.close_stage()
calls, real_open = [], os.open
def watched(p, flags, *a, **k):
    fd = real_open(p, flags, *a, **k)
    calls.append((str(p), flags, k.get("dir_fd"), fd))
    return fd
os.open = watched
fd = cs.open_state_dir(cwd)
os.open = real_open
os.close(fd)
parts = [x for x in cs.state_dir(cwd).split(os.sep) if x]
nofollow = getattr(os, "O_NOFOLLOW", 0)
assert calls[0][0] == os.sep and [c[0] for c in calls[1:]] == parts, calls
assert all(c[2] == prev[3] and c[1] & nofollow for prev, c in zip(calls, calls[1:])), calls
print("LAYERED")
# a component swapped for a link after the check: open_state_dir must not follow it
real, moved = os.path.join(cwd, ".claude", ".idd"), os.path.join(tmp, "idd-moved")
os.rename(real, moved); os.symlink(moved, real)
cs.state_dir = lambda c: os.path.join(os.path.realpath(c), ".claude", ".idd", "state")   # the check already passed
try:
    cs.open_state_dir(cwd)
    print("FOLLOWED")
except OSError:
    print("REFUSED")
sml.close_stage = lambda: cs
os.environ["IDD_STOP_LOG"] = os.path.join(tmp, "rec-swap.jsonl")
rc = sml.main(["append", "--cwd", cwd, "--repo", repo, "--issue", "41", "--answer", answer, "--gate-file", path])
os.remove(real); os.rename(moved, real)
print("RC", rc)
EOF
)
assert_grep "the state directory is opened one component at a time without following a link" "LAYERED" "$OUT"
assert_grep "… a component swapped for a link after the check is not followed" "REFUSED" "$OUT"
assert_grep "… and append says the state directory cannot be used instead of failing" "cannot be used" "$OUT"
assert_grep "… and ends with status 0" "RC 0" "$OUT"          # #623 r10
assert_eq "… and writes no record" 0 "$(lines "$T/rec-swap.jsonl")"
# #623 r9: the state directory's check passes, then the one inside open_state_dir raises a Stop
OUT=$(python3 - "$LOG" "$T/g1" "$REPO" "$GA" "$GD/idd-all-gate-41.json" "$T" <<'EOF' 2>&1
import importlib.util, os, sys
log, cwd, repo, answer, path, tmp = sys.argv[1:]
spec = importlib.util.spec_from_file_location("sml", log); sml = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sml)
cs = sml.close_stage()
def changed(c):            # the check inside open_state_dir fails after the first one passed
    raise cs.Stop("the state directory changed")
cs.open_state_dir = changed
sml.close_stage = lambda: cs
os.environ["IDD_STOP_LOG"] = os.path.join(tmp, "rec-stop.jsonl")
print("RC", sml.main(["append", "--cwd", cwd, "--repo", repo, "--issue", "41", "--answer", answer, "--gate-file", path]))
EOF
)
assert_grep "a Stop from the second check: append says the state directory cannot be used" "cannot be used" "$OUT"
assert_grep "… and ends normally" "RC 0" "$OUT"
assert_eq "… with no record" 0 "$(lines "$T/rec-stop.jsonl")"
# #623 r22: a platform without O_NOFOLLOW or O_NONBLOCK cannot refuse a link or a FIFO at the name: the state
# directory is not used there, and no record is written; r23: nor without O_DIRECTORY, nor where the steps cannot be
# done relative to an open directory (dir_fd)
for FLAG in O_NOFOLLOW O_NONBLOCK O_DIRECTORY dir_fd; do
OUT=$(python3 - "$LOG" "$T/g1" "$REPO" "$GA" "$GD/idd-all-gate-41.json" "$T" "$FLAG" <<'EOF' 2>&1
import importlib.util, os, sys
log, cwd, repo, answer, path, tmp, flag = sys.argv[1:]
spec = importlib.util.spec_from_file_location("sml", log); sml = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sml)
if flag == "dir_fd":
    os.supports_dir_fd = set()
else:
    delattr(os, flag)
os.environ["IDD_STOP_LOG"] = os.path.join(tmp, f"rec-{flag}.jsonl")
print("RC", sml.main(["append", "--cwd", cwd, "--repo", repo, "--issue", "41", "--answer", answer, "--gate-file", path]))
EOF
)
assert_grep "a platform without $FLAG: append says the state directory cannot be used" "cannot be used" "$OUT"
assert_grep "… and ends normally" "RC 0" "$OUT"
assert_eq "… with no record" 0 "$(lines "$T/rec-$FLAG.jsonl")"
done
# spec-example: idd-pr-hitl-modes / a gate file whose type cannot be read is not kept open
# #623 r10: fstat of the opened gate file fails: its descriptor is closed, and append says the file cannot be read
OUT=$(python3 - "$LOG" "$T/g1" "$REPO" "$GA" "$GD/idd-all-gate-41.json" "$T" <<'EOF' 2>&1
import importlib.util, os, sys
log, cwd, repo, answer, path, tmp = sys.argv[1:]
spec = importlib.util.spec_from_file_location("sml", log); sml = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sml)
# opens and closes in order: a descriptor number is reused, so the close must come after the gate file's open
events, gate_fds = [], set()
real_open, real_fstat, real_close = os.open, os.fstat, os.close
def watched_open(p, flags, *a, **k):
    fd = real_open(p, flags, *a, **k)
    gate = os.path.basename(str(p)) == "idd-all-gate-41.json"
    events.append(("gate-open" if gate else "open", fd))
    if gate:
        gate_fds.add(fd)
    return fd
def failing_fstat(fd):
    if fd in gate_fds:
        raise OSError(5, "input/output error")
    return real_fstat(fd)
def watched_close(fd):
    events.append(("close", fd))
    gate_fds.discard(fd)
    return real_close(fd)
os.open, os.fstat, os.close = watched_open, failing_fstat, watched_close
os.environ["IDD_STOP_LOG"] = os.path.join(tmp, "rec-fstat.jsonl")
rc = sml.main(["append", "--cwd", cwd, "--repo", repo, "--issue", "41", "--answer", answer, "--gate-file", path])
os.open, os.fstat, os.close = real_open, real_fstat, real_close
opens = [i for i, e in enumerate(events) if e[0] == "gate-open"]
after = all(("close", events[i][1]) in events[i + 1:] for i in opens)
print("RC", rc, "OPENED", len(opens), "CLOSED", after)
EOF
)
assert_grep "fstat of the gate file fails: append says it cannot be read" "cannot be read" "$OUT"
assert_grep "… the descriptor it opened is closed" "OPENED 1 CLOSED True" "$OUT"
assert_grep "… append ends with status 0" "RC 0" "$OUT"
assert_eq "… and writes no record" 0 "$(lines "$T/rec-fstat.jsonl")"
# spectra-scenario: idd-pr-hitl-modes / one look at the answer file fails / a descriptor that does not close
# #639: the state directory's descriptor fails to close after the gate file was opened: the answer is read all the same
OUT=$(python3 - "$LOG" "$T/g1" "$REPO" "$GA" "$GD/idd-all-gate-41.json" "$T" <<'EOF' 2>&1
import importlib.util, os, sys
log, cwd, repo, answer, path, tmp = sys.argv[1:]
spec = importlib.util.spec_from_file_location("sml", log); sml = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sml)
load, real_open, real_close, state_fds, still_open = sml.close_stage, os.open, os.close, [], set()
def noted():
    cs = load(); opened = cs.open_state_dir
    def open_dir(c):
        fd = opened(c); state_fds.append(fd); return fd
    cs.open_state_dir = open_dir
    return cs
sml.close_stage = noted
def watched_open(p, flags, *a, **k):
    fd = real_open(p, flags, *a, **k)
    if os.path.basename(str(p)) == "idd-all-gate-41.json":
        still_open.add(fd)
    return fd
def close_reporting(fd):
    real_close(fd)
    if fd in state_fds:
        state_fds.remove(fd)
        raise OSError(5, "Input/output error")
os.open, os.close = watched_open, close_reporting
os.environ["IDD_STOP_LOG"] = os.path.join(tmp, "rec-close.jsonl")
rc = sml.main(["append", "--cwd", cwd, "--repo", repo, "--issue", "41", "--answer", answer, "--gate-file", path])
def is_open(fd):   # os.fdopen closes the answer file below os.close, so the descriptor itself is asked
    try:
        os.fstat(fd); return True
    except OSError:
        return False
print("RC", rc, "OPENED", len(still_open), "LEFT", sum(is_open(fd) for fd in still_open))
EOF
)
assert_grep "the state directory's descriptor does not close: append ends with 0, the answer file closed" "RC 0 OPENED 1 LEFT 0" "$OUT"
assert_grep "… it warns" "descriptor could not be closed" "$OUT"
assert_eq "… and the record is written" 1 "$(lines "$T/rec-close.jsonl")"
# #623 r5: under an ancestor that cannot be listed, where the platform can open a directory for search only; r6:
# elsewhere no record is written, and an account that lists it anyway (root) proves nothing either way
SEARCH_OPEN=$(python3 -c 'import os; print("yes" if getattr(os, "O_PATH", 0) or getattr(os, "O_SEARCH", 0) else "no")')
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o111)' "$T/g1/.claude"
LISTED=no; ls "$T/g1/.claude" >/dev/null 2>&1 && LISTED=yes
OUT=$(IDD_STOP_LOG="$T/rec-g1.jsonl" python3 "$LOG" append --cwd "$T/g1" --repo $REPO --issue 41 --answer "$GA" \
  --gate-file "$GD/idd-all-gate-41.json" 2>&1)
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$T/g1/.claude"
if [ "$LISTED" = yes ]; then
  assert_eq "an ancestor that cannot be listed: not tested (this account lists it anyway)" skipped skipped
  OUT=$(IDD_STOP_LOG="$T/rec-g1.jsonl" python3 "$LOG" append --cwd "$T/g1" --repo $REPO --issue 41 --answer "$GA" \
    --gate-file "$GD/idd-all-gate-41.json" 2>&1)
  assert_eq "this issue's regular gate file: the record is written" 1 "$(lines "$T/rec-g1.jsonl")"
elif [ "$SEARCH_OPEN" = yes ]; then
  assert_eq "this issue's regular gate file, under an ancestor that cannot be listed: the record is written" 1 \
    "$(lines "$T/rec-g1.jsonl")"
else
  assert_eq "under an ancestor that cannot be listed, without a search-only open: no record" 0 "$(lines "$T/rec-g1.jsonl")"
  OUT=$(IDD_STOP_LOG="$T/rec-g1.jsonl" python3 "$LOG" append --cwd "$T/g1" --repo $REPO --issue 41 --answer "$GA" \
    --gate-file "$GD/idd-all-gate-41.json" 2>&1)
  assert_eq "this issue's regular gate file: the record is written" 1 "$(lines "$T/rec-g1.jsonl")"
fi

# A plugin root whose close-stage.py prints a fixed answer when run, and is the real module when imported.
ROOT="$T/root"; mkdir -p "$ROOT/scripts"
cp "$LOG" "$ROOT/scripts/stop-mode-log.py"
cp -R "$PLUGIN/scripts/lib" "$ROOT/scripts/lib"          # stop-mode-log reads stopmode from its own lib/
cat > "$ROOT/scripts/close-stage.py" <<'PY'
import importlib.util, os, sys
_spec = importlib.util.spec_from_file_location("real_close_stage", os.environ["REAL_CS"])
_m = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(_m)
globals().update({k: v for k, v in vars(_m).items() if not k.startswith("__")})
if __name__ == "__main__":
    print(os.environ["FAKE_ANSWER"]); sys.exit(int(os.environ.get("FAKE_RC", "0")))
PY
run_block() { # <cwd> <issue> <record path> ; prints the block's output then "RC=<rc> NEXT_RC=<rc> NEXT_JSON=<json>"
  # the gate block's file: GATE_FILE_JSON's value when it is set, no file when it is not
  local gf="$1/.claude/.idd/state/idd-all-gate-$2.json"
  if [ "${GATE_FILE_JSON+x}" ]; then printf '%s\n' "$GATE_FILE_JSON" > "$gf"; else rm -f "$gf"; fi
  ( cd "$T" && CLAUDE_PLUGIN_ROOT="$ROOT" REAL_CS="$CS" IDD_STOP_LOG="$3" CWD="$1" GITHUB_REPO=$REPO N="$2" \
      bash -c "$(cat "$BLOCK")"'
      echo "RC=$? NEXT_RC=$NEXT_RC NEXT_JSON=$NEXT_JSON"' 2>&1 )
}
run_state "$T/b1" 21 exhaustive-blocking "not_clean:0:1"
ANS='{"decision": "stop", "merge": false, "mode": "exhaustive-blocking", "reason": "coverage", "decided": true}'
GOK='{"status": "not_clean", "blocking": 0}'        # the gate's answer, as the gate block leaves it
OUT=$(GATE_FILE_JSON="$GOK" FAKE_ANSWER="$ANS" run_block "$T/b1" 21 "$T/rec-b.jsonl")
assert_eq "the block writes the record" 1 "$(lines "$T/rec-b.jsonl")"
assert_grep "the block keeps next's answer" "NEXT_RC=0 NEXT_JSON=$ANS" "$OUT"
# spec scenario: A failed append does not change the run
mkdir -p "$T/ro"; chmod 500 "$T/ro"
OUT=$(GATE_FILE_JSON="$GOK" FAKE_ANSWER="$ANS" run_block "$T/b1" 21 "$T/ro/sub/rec.jsonl")
assert_grep "a failed append prints a warning" "stop-mode record was not written" "$OUT"
assert_grep "… and leaves NEXT_JSON and NEXT_RC as next answered" "NEXT_RC=0 NEXT_JSON=$ANS" "$OUT"
assert_grep "… and the block ends as before" "RC=0 " "$OUT"
chmod 700 "$T/ro"
# #603 r3: the block with no gate file writes nothing and says so; a shell that lost GATE_JSON does not matter
OUT=$(GATE_JSON= FAKE_ANSWER="$ANS" run_block "$T/b1" 21 "$T/rec-lost.jsonl")
assert_eq "no gate file: the block writes no record" 0 "$(lines "$T/rec-lost.jsonl")"
assert_grep "… says the gate's answer is missing" "gate's answer" "$OUT"
assert_grep "… and keeps next's answer" "NEXT_RC=0 NEXT_JSON=$ANS" "$OUT"
# #603 r1: the block hands the gate's answer to append, so a replaced gate writes nothing
OUT=$(GATE_FILE_JSON='{"status": "unparseable", "replaced": true}' FAKE_ANSWER="$ANS" run_block "$T/b1" 21 "$T/rec-g.jsonl")
assert_eq "a replaced gate: the block writes no record" 0 "$(lines "$T/rec-g.jsonl")"
assert_grep "… and keeps next's answer" "NEXT_RC=0 NEXT_JSON=$ANS" "$OUT"
UND='{"decision": "stop", "merge": false, "mode": "exhaustive-blocking", "reason": "x", "decided": false}'
OUT=$(FAKE_ANSWER="$UND" FAKE_RC=3 run_block "$T/b1" 21 "$T/rec-c.jsonl")
assert_grep "an undecided next keeps NEXT_RC 3" "NEXT_RC=3 " "$OUT"

# #622: with RUN_ID filled in, as the model copies it, the block passes it on: an ending is recorded although another
# run's record is on disk and the gate's answer is gone; without it (above) the gate's answer decides
record b-id
run_state "$T/b2" 22 exhaustive-all "not_clean:1:0"; A=$(rid "$T/b2" 22)
run_state "$T/b2" 22 early ""
sed "s/^RUN_ID=\"\"/RUN_ID=\"$A\"/" "$BLOCK" > "$T/next-block-id.sh"
STOP='{"decision": "stop", "merge": false, "mode": "exhaustive-all", "reason": "x", "decided": true, "round": 1, "rounds": [{"to_fix": 1}]}'
OUT=$(BLOCK="$T/next-block-id.sh" FAKE_ANSWER="$STOP" run_block "$T/b2" 22 "$REC")
assert_eq "the block with the run's id: the ending is recorded under it" "end $A exhaustive-all" \
  "$(tail -1 "$REC" | jq -r '"\(.event) \(.run_id) \(.mode)"')"
assert_grep "… and keeps next's answer" "NEXT_RC=0 NEXT_JSON=$STOP" "$OUT"
# spectra-scenario: idd-pr-hitl-modes / A failed append does not change the run / a fix answer whose record cannot be written
# run again, the block would ask next a second time, which turns a fix answer into a stop
record b-fix
run_state "$T/b3" 23 exhaustive-blocking "not_clean:2:0"; A=$(rid "$T/b3" 23)
sed "s/^RUN_ID=\"\"/RUN_ID=\"$A\"/" "$BLOCK" > "$T/next-block-fix.sh"
FIX='{"decision": "fix", "merge": false, "mode": "exhaustive-blocking", "reason": "2 to fix", "decided": true, "round": 1}'
OUT=$(BLOCK="$T/next-block-fix.sh" FAKE_ANSWER="$FIX" run_block "$T/b3" 23 "$T/s-link.jsonl")
assert_grep "a fix answer whose record cannot be written: the warning says that the run goes on and not to run the block again" \
  "⚠ the stop-mode record was not written (the run goes on as next answered; do not run this block again for it)" "$OUT"
assert_grep "… and the block keeps next's answer and ends with 0" "RC=0 NEXT_RC=0 NEXT_JSON=$FIX" "$OUT"
assert_eq "… with nothing written through the link" target "$(cat "$T/s-target.txt")"

print_summary
