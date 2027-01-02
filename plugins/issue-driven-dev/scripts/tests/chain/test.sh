#!/usr/bin/env bash
# chain — the issues a /idd-all run derives are solved on its branch, in its pull request (#457).
# scripts/chain-queue.py with lib/chainstate.py, what scripts/close-stage.py does with a chain, manifest-append.sh, and the
# texts that call them. gh is a stand-in (./gh), git is real. `test.sh <name>` runs one group; without a name every
# group runs, as many at the same time as there are cores, each in a process of its own.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"; ROOT="$(cd "$PLUGIN/../.." && pwd)"; SKILL="$PLUGIN/skills/idd-all/SKILL.md"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
W=$(git_fixture_mktemp) || exit 1
mkdir -p "$W/tmp" "$W/bin"; export TMPDIR="$W/tmp"; unset CLAUDE_CODE_REMOTE IDD_CHAIN_CURRENT_ROOT_ID
printf '#!/bin/sh\nexec python3 "%s/gh" "$@"\n' "$HERE" > "$W/bin/gh"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/bin/gh"
export PATH="$W/bin:$PATH" IDD_CLOSE_STAGE_TEST=1 IDD_SLEEP=0 IDD_CI_GATE="$HERE/../close-stage/fake-ci-gate.py"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
CQ="$PLUGIN/scripts/chain-queue.py"; CS="$PLUGIN/scripts/close-stage.py"
ONLY="${1:-}"; group() { [ -z "$ONLY" ] || [ "$ONLY" = "$1" ] || return 1; echo "chain: $1"; }
field() { python3 -c 'import json,sys
d = json.loads(sys.stdin.read() or "{}")
for k in sys.argv[1].split("."):
    d = d.get(k, "<missing>") if isinstance(d, dict) else "<missing>"
print(d if isinstance(d, str) else json.dumps(d))' "$1"; }

scenario() { # name → C (clone on idd/7-x), FAKE_GH_DIR, BASE
  S="$W/$1"; C="$S/clone"; mkdir -p "$S/gh" "$S/o"; export FAKE_GH_DIR="$S/gh" FAKE_REMOTE="$S/o/r.git"
  git_fixture_init "$S/o/r.git" -b main --bare; git_fixture_init "$C" -b main
  git -C "$C" remote add origin "$S/o/r.git"; echo base > "$C/f"; git -C "$C" add f; git -C "$C" commit -qm base; git -C "$C" push -q origin main
  git -C "$C" checkout -q -b idd/7-x; BASE=$(git -C "$C" rev-parse HEAD); echo me > "$S/gh/login"; issue 7
}
head_of() { git -C "$C" rev-parse HEAD; }
issue() { # number [state] [label] [body]
  mkdir -p "$S/gh/$1"; echo me > "$S/gh/$1/login"
  python3 -c 'import json,sys; n, state, label, body = (sys.argv[2:] + ["open", "", ""])[:4] if len(sys.argv) < 6 else sys.argv[2:6]
json.dump({"number": int(n), "state": state or "open", "labels": [{"name": label}] if label else [], "body": body, "body_html": ""}, open(sys.argv[1], "w"))' \
    "$S/gh/$1/issue.json" "$1" "${2:-open}" "${3:-}" "${4:-}"
}
phase() { issue "$1" open "" "## Current Status

**Phase**: $2"; }
init() { # issue [in-chain] [review] [stop] [path] [rest-root]
  local b=idd/7-x; [ "${5:-PR}" = PR ] || b=main
  python3 "$CS" init --cwd "$C" --repo o/r --issue "$1" --path "${5:-PR}" --requested-path "${5:-PR}" --interaction unattended --branch "$b" \
    --default main --review "${3:-no}" --in-chain "${2:-no}" --stop "${4:-none}" --merged-branch delete --rest-root none --rest-token none > /dev/null
}
cq() { local c="$1" n="$2"; shift 2; python3 "$CQ" "$c" --cwd "$C" --repo o/r --issue "$n" "$@" 2>"$S/err"; }
spawn() { # new-issue kind [root-id] : what a sub-skill does when it filed an issue
  [ -d "$S/gh/$1" ] || issue "$1"
  bash "$PLUGIN/scripts/manifest-append.sh" "$C" "$1" idd-verify "Phase 4" "$2" false false "a title" "${3:-7}" 2>"$S/err"
}
work() { # issue [subject]: a commit
  echo "$RANDOM" >> "$C/f"; git -C "$C" commit -qam "${2:-feat: x (#$1)}"
}
report() { # issue from to [rows]: the verify report, and Phase 4's read of it
  python3 "$HERE/report.py" "$S/gh/$1/comments.json" "$@"
  python3 "$CS" gate --cwd "$C" --repo o/r --issue "$1" --base "$2" --sha "$3" > "$S/gate" 2>&1
}
solve_root() { init 7; cq start 7 --no-chain no > "$S/start"; work 7; report 7 "$BASE" "$(head_of)"; }
solve() { # member [rows]: what /idd-all #M --in-chain does, as far as the scripts see it
  local m="$1" from; shift; from=$(cq check "$m" --field before 2>/dev/null || python3 "$CQ" check --cwd "$C" --issue "$m" --field before)
  init "$m" yes; work "$m"; phase "$m" verified; report "$m" "$from" "$(head_of)" "$@"
}
next_is() { # name issue|done
  OUT=$(cq next 7); local key=issue; [ "$2" != done ] || key=do
  assert_eq "$1" "$2" "$(printf '%s' "$OUT" | field "$key")"
}
left() { python3 "$CQ" report --cwd "$C" --issue 7 | python3 -c 'import json,sys; print("; ".join("#%d %s" % (x["issue"], x["why"]) for x in json.load(sys.stdin)["left_out"]))'; }

if [ -z "$ONLY" ]; then   # every group: one after another they take about ten minutes
  GROUPS_ALL=$(sed -n 's/^if group \([a-z-]*\); then$/\1/p' "$HERE/test.sh")
  printf '%s\n' "$GROUPS_ALL" | xargs -P "$(python3 -c 'import os; print(os.cpu_count() or 1)')" -I{} sh -c 'bash "$1" "$2" > "$3/$2.log" 2>&1; echo $? > "$3/$2.rc"' sh "$HERE/test.sh" {} "$W"
  for g in $GROUPS_ALL; do
    cat "$W/$g.log"; rc=$(cat "$W/$g.rc" 2> /dev/null); p=$(sed -n 's/^PASS: //p' "$W/$g.log" | tail -1); f=$(sed -n 's/^FAIL: //p' "$W/$g.log" | tail -1)
    PASS=$((PASS + ${p:-0})); FAIL=$((FAIL + ${f:-0}))
    # a group that stopped half way has no summary, or an exit code without a failed check
    if [ "${f:-0}" -gt 0 ]; then FAILURES+=("in $g")
    elif [ "$rc" != 0 ] || [ "${p:-0}" -eq 0 ]; then fail "the group $g ran to its end" "exit ${rc:-none}, ${p:-no} checks"; fi
  done
else
# ── on or off ──────────────────────────────────────────────────────────────
# spectra-scenario: idd-all-chain / a run chains unless it is told not to / when a run chains
if group switch; then
  scenario switch; init 7
  on() { assert_grep "$1" "→ Chain: on" "$OUT"; assert_file_exists "$1: the manifest is there" "$C/.claude/.idd/state/chain-spawned-issues.json"; }
  is_off() { assert_grep "$1" "→ Chain: off — $2" "$OUT"; assert_file_absent "$1: no manifest" "$C/.claude/.idd/state/chain-spawned-issues.json"
    next_is "$1: next gives nothing" done; }
  OUT=$(cq start 7 --no-chain no); on "nothing is said: on"
  OUT=$(cq start 7 --no-chain yes); is_off "--no-chain" "--no-chain"
  cq start 7 > /dev/null; assert_exit "the flag was lost: a usage error, never on" 2 $?
  config() { mkdir -p "$C/.claude/.idd"; printf '%s' "$1" > "$C/.claude/.idd/local.json"; OUT=$(cq start 7 --no-chain no); rm "$C/.claude/.idd/local.json"; }
  config '{"pr_policy": "always"}'; on "the field is absent"
  config '{"chain": true}'; on "chain: true"
  config '{"chain": false}'; is_off "chain: false" 'the configuration says "chain": false'
  for bad in '"false"' '"no"' 0 null '{}' '[]'; do config "{\"chain\": $bad}"; is_off "chain: $bad" "chain in"; done
  for bad in '' 'chain: false' '[]' '{} {}'; do config "$bad"; is_off "a configuration that reads '$bad'" "the configuration"; done
  OUT=$(CLAUDE_CODE_REMOTE=true cq start 7 --no-chain no); assert_grep "a cloud session" "→ Chain: off — a Claude Code cloud session" "$OUT"
  init 7 no no none direct-commit; OUT=$(cq start 7 --no-chain no); is_off "a direct commit" "a direct commit"
  init 7; python3 - "$C/.claude/.idd/state/idd-all-run-7.json" <<'P'
import json, sys
st = json.load(open(sys.argv[1])); st["rest_root"] = "/somewhere"; json.dump(st, open(sys.argv[1], "w"))
P
  OUT=$(cq start 7 --no-chain no); is_off "rest mode" "rest mode has one issue in flight"
  rm "$C/.claude/.idd/state/idd-all-run-7.json"; OUT=$(cq start 7 --no-chain no); is_off "no run state" "the run was not recorded"
  assert_eq "the state folder does not show in git status" "" "$(git -C "$C" status --porcelain)"
  cq start 7 --no-chain no --chain yes > /dev/null; assert_exit "an unknown flag is a usage error" 2 $?
  cq start x --no-chain no > /dev/null; assert_exit "… and an issue that is no number" 2 $?
fi

# ── the queue ──────────────────────────────────────────────────────────────
# spectra-scenario: idd-all-chain / derived issues are solved in the run that derived them / which filed issues join
if group queue; then
  scenario queue; solve_root
  spawn 21 sister-bug; spawn 22 follow-up-finding; spawn 23 tangential; spawn 24 sister-concern; spawn 25 upstream-tracking; spawn 26 sister-bug; issue 26 closed
  next_is "the first one that was filed" 21
  assert_eq "… is called as part of the chain, without a question about the cross-model seat" "#21 --in-chain --cwd $C --accept-no-cross-model" "$(printf '%s' "$OUT" | field args)"
  next_is "asked again before it ended: the same one" 21; assert_eq "… and says so" true "$(printf '%s' "$OUT" | field again)"
  spawn 31 sister-bug 21; assert_exit "the running issue files under the root, with its own number" 0 $?
  assert_eq "… root_id is the root" 7 "$(jq '.spawned[-1].root_id' "$C/.claude/.idd/state/chain-spawned-issues.json")"
  spawn 32 sister-bug 99; assert_exit "an issue that is not of this chain is refused" 2 $?
  solve 21; cq record 7 --member 21 --security-left no > /dev/null
  next_is "what #21 filed comes first" 31
  for m in 31 22 23 24; do [ "$m" = 31 ] || next_is "then #$m" "$m"; solve "$m"; cq record 7 --member "$m" --security-left no > /dev/null; done
  next_is "then none" done
  assert_eq "what was not solved is named, each with its reason" "#25 upstream-tracking: it does not belong to this change; #26 it is closed" "$(left)"
  assert_file_absent "nothing can join any more: the manifest is gone" "$C/.claude/.idd/state/chain-spawned-issues.json"
  assert_eq "the Refs line" "#7 #21 #31 #22 #23 #24" "$(python3 "$CQ" report --cwd "$C" --issue 7 | field refs)"

  # spectra-scenario: idd-all-chain / the two limits / how far a chain goes
  scenario limits; solve_root; for m in $(seq 21 32); do spawn "$m" tangential; done
  for m in $(seq 21 29); do next_is "issue $((m - 19)) of 10" "$m"; solve "$m"; cq record 7 --member "$m" --security-left no > /dev/null; done
  next_is "the eleventh is not run" done
  assert_eq "… and stays filed" "#30 the limit of 10 issues; #31 the limit of 10 issues; #32 the limit of 10 issues" "$(left)"
  scenario depth; solve_root; spawn 21 sister-bug
  for m in 21 22 23; do next_is "level $((m - 20))" "$m"; spawn $((m + 1)) sister-bug "$m"; solve "$m"; cq record 7 --member "$m" --security-left no > /dev/null; done
  next_is "level 4 is not run" done; assert_eq "… and is named" "#24 more than 3 levels below #7" "$(left)"
fi

# spectra-scenario: idd-all-chain / the chain begins only when the root passed
if group begin; then
  scenario begin; init 7; cq start 7 --no-chain no > /dev/null; work 7; report 7 "$BASE" "$(head_of)" "Blocking:HIGH:b"; spawn 21 sister-bug
  next_is "the root did not pass: nothing is run" done
  assert_eq "… and what it filed is named" "#21 the verify gate says not_clean for #7: the chain did not begin" "$(left)"
  assert_eq "the run is no chain, and ends as before" false "$(python3 "$CQ" report --cwd "$C" --issue 7 | field chain)"
  assert_eq "chain-check says so too" false "$(python3 "$CS" chain-check --cwd "$C" --repo o/r --issue 7 | field chain)"
  scenario begin-mode; init 7 no no early; cq start 7 --no-chain no > /dev/null; work 7; report 7 "$BASE" "$(head_of)"  "In-scope fix:MEDIUM:x"; spawn 21 sister-bug
  next_is "a stop mode that has still to fix" done
  scenario begin-review; init 7 no yes; cq start 7 --no-chain no > /dev/null; work 7; report 7 "$BASE" "$(head_of)"; spawn 21 sister-bug
  next_is "--review chains too" 21; assert_grep "… and its issues carry it" "--review" "$(printf '%s' "$OUT" | field args)"
  scenario begin-run; solve_root; spawn 21 sister-bug; python3 "$CS" reset --cwd "$C" --issue 7; init 7
  next_is "a chain that ran nothing went with the run" done
  scenario begin-branch; solve_root; spawn 21 sister-bug; git -C "$C" checkout -q main; cq next 7 > /dev/null
  assert_exit "another branch is checked out: stop" 3 $?; assert_grep "… and say which" "the clone is on main, and the chain is on idd/7-x" "$(cat "$S/err")"
fi

# spectra-scenario: idd-all-chain / an epic is solved through its children
# spectra-scenario: north-star-tracker / the root of the chain is the Epic of an ordered bundle
if group epic; then
  scenario epic; issue 7 open epic "## Children
- [ ] #11 a
- [x] #12 b
- [ ] #13 c
- [ ] #14 d"
  issue 11; issue 12 closed; issue 13; issue 14
  python3 "$CQ" epic --cwd "$C" --repo o/r --issue 7 --no-chain no > "$S/out"; assert_exit "an epic may be run" 0 $?
  git -C "$C" branch idd/14-d; git -C "$C" checkout -q idd/14-d; work 14; git -C "$C" checkout -q idd/7-x
  init 7; OUT=$(cq start 7 --no-chain no); assert_grep "on, for its children" "the open children of this epic are solved on idd/7-x" "$OUT"
  next_is "the first open child, in the order of the body; no verify of the epic is asked for" 11
  solve 11; spawn 21 sister-bug 11; cq record 7 --member 11 --security-left no > /dev/null
  next_is "what a child derived" 21; solve 21; cq record 7 --member 21 --security-left no > /dev/null
  next_is "a closed child is passed over" 13; solve 13; cq record 7 --member 13 --security-left no > /dev/null
  next_is "the chain ends" done; assert_grep "a child that has a branch already is left alone" "#14 existing work:" "$(left)"
  assert_eq "the epic is not in the Refs line" "#11 #21 #13" "$(python3 "$CQ" report --cwd "$C" --issue 7 | field refs)"
  scenario epic-limit; issue 7 open epic "$(for m in $(seq 11 21); do echo "- [ ] #$m x"; done)"; for m in $(seq 11 21); do issue "$m"; done
  init 7; cq start 7 --no-chain no > /dev/null; for m in $(seq 11 20); do next_is "child $((m - 10)) of 10: the epic does not count" "$m"; solve "$m"; cq record 7 --member "$m" --security-left no > /dev/null; done
  next_is "the eleventh child stays" done; assert_eq "… with the reason" "#21 the limit of 10 issues" "$(left)"
  may() { case "$*" in *--no-chain*) ;; *) set -- --no-chain no "$@" ;; esac; OUT=$(python3 "$CQ" epic --cwd "$C" --repo o/r --issue 7 "$@" 2>&1); }
  may --no-chain yes; assert_exit "--no-chain: an epic is not run" 3 $?; assert_grep "… and says why" "--no-chain" "$OUT"
  may --rest yes; assert_exit "nor in rest mode" 3 $?; may --in-chain yes; assert_exit "nor inside a chain" 3 $?
  CLAUDE_CODE_REMOTE=true may; assert_exit "nor in a cloud session" 3 $?
  issue 7 open north-star; may; assert_exit "nor a roadmap" 3 $?; issue 7; may; assert_exit "an ordinary issue is none" 3 $?
  rm -r "$S/gh/7"; may; assert_exit "an issue that cannot be read" 1 $?
  scenario epic-off; issue 7 open epic; init 7 no no none direct-commit; cq start 7 --no-chain no > "$S/out"; assert_exit "an epic with the chain off: the run stops" 3 $?
  assert_grep "… and says what to do" "run its children by themselves" "$(cat "$S/err")"
fi

# spectra-scenario: idd-all-chain / a sub-run is what the chain runs now
# spectra-scenario: idd-all-chain / an issue of the chain ends
if group sub-run; then
  scenario sub; solve_root; spawn 21 sister-bug; python3 "$CQ" check --cwd "$C" --issue 21 2> /dev/null; assert_exit "before its turn" 3 $?
  next_is "in flight" 21; AT=$(head_of)
  assert_eq "where its commits begin" "$AT" "$(python3 "$CQ" check --cwd "$C" --issue 21 --field before)"
  python3 "$CQ" check --cwd "$C" --issue 7 2> /dev/null; assert_exit "the root is not one" 3 $?
  init 21 yes; cq start 21 --no-chain no > "$S/out"; assert_eq "start of a sub-run says nothing and changes nothing" " true" "$(cat "$S/out") $([ -f "$C/.claude/.idd/state/chain-spawned-issues.json" ] && echo true)"
  . "$PLUGIN/scripts/lib/unattended-state.sh"; mark_unattended "$C" idd-all
  python3 "$CS" reset --cwd "$C" --issue 21 --finish yes --keep-stopped yes 2> "$S/err"; assert_exit "the sub-run cleans up" 0 $?
  assert_file_exists "… its record stays for the close stage" "$C/.claude/.idd/state/idd-all-run-21.json"
  is_unattended "$C"; assert_exit "… and the marker of the root" 0 $?
  git -C "$C" checkout -q main; python3 "$CQ" check --cwd "$C" --issue 21 2> /dev/null; assert_exit "on another branch" 3 $?; git -C "$C" checkout -q idd/7-x
  python3 "$CS" reset --cwd "$C" --issue 7 --finish yes --keep-stopped yes 2> /dev/null
  assert_file_exists "a root that stopped keeps its chain: the close stage can run again" "$C/.claude/.idd/state/idd-all-chain-7.json"
  assert_file_absent "… but nothing joins it any more" "$C/.claude/.idd/state/chain-spawned-issues.json"
fi

# spectra-scenario: idd-all-chain / an issue that does not pass ends the queue / what the chain does after each outcome
if group outcome; then
  scenario fail; solve_root; spawn 21 sister-bug; spawn 22 sister-bug; next_is "first" 21; solve 21 "Blocking:HIGH:b"; phase 21 needs-fix
  OUT=$(cq record 7 --member 21 --security-left no); assert_grep "a Blocking finding: failed" "#21 failed" "$OUT"
  TIP=$(head_of); next_is "the queue ends" done; assert_eq "the commits stay" "$TIP" "$(head_of)"
  assert_eq "what was waiting is named" "#22 the chain stopped at #21" "$(left)"
  assert_grep "the chain did not pass" "#21 did not pass" "$(python3 "$CQ" report --cwd "$C" --issue 7 | field why)"
  scenario open; solve_root; spawn 21 sister-bug; spawn 22 sister-bug; next_is "first" 21; solve 21 "In-scope fix:MEDIUM:x"; phase 21 needs-fix
  assert_grep "0 Blocking, an In-scope fix left: open" "#21 open — row 1 (MEDIUM): x" "$(cq record 7 --member 21 --security-left no)"
  next_is "the others go on" 22; solve 22; cq record 7 --member 22 --security-left no > /dev/null; next_is "the end" done
  assert_eq "… and the chain did not pass" "#21 ended as open" "$(python3 "$CQ" report --cwd "$C" --issue 7 | field why)"
  scenario security; solve_root; spawn 21 sister-bug; next_is "first" 21; solve 21 "In-scope fix:MEDIUM:x"; phase 21 needs-fix
  cq record 7 --member 21 --security-left yes > /dev/null
  assert_eq "a security finding withholds the branch" "#21" "$(git -C "$C" config --local --get branch.idd/7-x.iddwithheld)"
  # the gate of the root is settled for its own commit; the finding of #21 is not settled by that
  git -C "$C" reset -q --hard HEAD~1
  bash "$PLUGIN/scripts/keep-commits.sh" --check yes --cwd "$C" --issue 7 --branch idd/7-x --repo o/r > "$S/out"; assert_exit "a clean verify of the root does not clear it" 3 $?
  scenario rewrite; solve_root; spawn 21 sister-bug; next_is "first" 21; git -C "$C" commit -q --amend -m "feat: y (#7)"
  cq record 7 --member 21 --security-left no > "$S/out"; assert_grep "the run rewrote the branch: failed" "rewrote the branch" "$(cat "$S/out")"
  cq record 7 --member 21 --security-left no > /dev/null; assert_exit "recorded twice: refused" 3 $?
fi

# ── the close stage ────────────────────────────────────────────────────────
pr() { git -C "$C" push -q origin HEAD:idd/7-x 2> /dev/null
  printf '[{"number": 9, "headRefName": "idd/7-x", "baseRefName": "main", "headRefOid": "%s", "title": "feat: thing (#7)", "url": "https://example.test/pr/9", "isCrossRepository": false}]' "$(head_of)" > "$S/gh/prs.json"
  echo '{"state": "MERGED", "mergeCommit": {"oid": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}' > "$S/gh/after-merge-1.json"
  echo '[{"name": "test", "bucket": "pass", "event": "pull_request"}]' > "$S/gh/checks-1.json"; }
run() { pr; OUT=$(python3 "$CS" run --cwd "$C" --repo o/r --issue 7 --ci-timeout 0.5 --ci-grace 0 2> "$S/err"); RC=$?; }
stops() { [ -z "${SHOW:-}" ] || echo "    $OUT"; assert_eq "$1: no merge" "stopped" "$(printf '%s' "$OUT" | field status)"; assert_grep "$1: the reason" "$2" "$(printf '%s' "$OUT" | field reason)"
  assert_eq "$1: gh pr merge is not called" 0 "$(grep -c '"merge", "9"' "$S/gh/all.log")"; }
chain_of_two() { # name [rows of #21]: a root and one member, both verified
  scenario "$1"; shift; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; solve 21 "$@"; cq record 7 --member 21 --security-left no > /dev/null; cq next 7 > /dev/null; }
# spectra-scenario: idd-all-chain / a chain merges when every issue in it passes / which chains merge
if group merge; then
  chain_of_two merged; assert_eq "chain-check: every issue passes" clean "$(python3 "$CS" chain-check --cwd "$C" --repo o/r --issue 7 | field state)"
  run; assert_eq "every issue passes: merged" merged "$(printf '%s' "$OUT" | field status)"
  assert_eq "the result names the issues" "[7, 21]" "$(printf '%s' "$OUT" | field issues)"
  assert_output_grep "the squash message names them too" 'Refs #7 #21\n\nMerged by /idd-all after every issue of the chain passed' "$S/gh/all.log"
  echo CLOSED > "$S/gh/21/issue-state"; echo CLOSED > "$S/gh/7/issue-state"
  python3 - "$S/gh/21/comments.json" <<'P'
import json, sys, time
c = json.load(open(sys.argv[1])); c.append(dict(c[-1], id=1, body="## Closing Summary\n", created_at=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 60)))); json.dump(c, open(sys.argv[1], "w"))
P
  confirm() { python3 "$CS" confirm-close --cwd "$C" --repo o/r "$@" | field status; }
  assert_eq "the close of #21 is confirmed against the merge of #7" closed "$(confirm --issue 21 --of 7)"
  assert_eq "#22 is not in that merge" not_confirmed "$(confirm --issue 22 --of 7)"
  assert_eq "#7 has no closing summary yet" not_confirmed "$(confirm --issue 7)"

  chain_of_two member-open "In-scope fix:MEDIUM:x"; run; stops "an issue left open" "chain — #21"
  chain_of_two low "In-scope fix:LOW:x"; run; assert_eq "LOW rows alone do not hold it" merged "$(printf '%s' "$OUT" | field status)"
  assert_eq "… and are counted" 1 "$(printf '%s' "$OUT" | field low_in_scope)"
  scenario unfinished; solve_root; spawn 21 sister-bug; spawn 22 sister-bug; cq next 7 > /dev/null; solve 21; cq record 7 --member 21 --security-left no > /dev/null
  run; stops "the queue is not done" "the chain did not end"
  cq next 7 > /dev/null; run; stops "an issue is in flight" "the run of #22 did not end"
  chain_of_two late; work 21; run; stops "a commit after the last verify" "came after the last verify of the chain"
  chain_of_two later-report; report 21 "$(git -C "$C" rev-parse HEAD~1)" "$(head_of)" "Blocking:HIGH:b"; run; stops "a newer report of #21 fails" "#21: guardrail 1 (verify gate) — not_clean"
  chain_of_two other-range; python3 - "$S/gh/21/comments.json" "$BASE" <<'P'
import json, re, sys
c = json.load(open(sys.argv[1])); c[-1]["body_html"] = re.sub(r"<code>[0-9a-f]+\.\.", f"<code>{sys.argv[2]}..", c[-1]["body_html"]); json.dump(c, open(sys.argv[1], "w"))
P
  run; stops "the report of #21 is about other commits" "#21: guardrail 1"
  scenario foreign; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; AT=$(head_of); init 21 yes; work 21 "feat: nothing said"; phase 21 verified; report 21 "$AT" "$(head_of)"
  cq record 7 --member 21 --security-left no > /dev/null; cq next 7 > /dev/null; run; stops "a commit that names no issue" "do not reference #21"
  scenario wrong-name; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; AT=$(head_of); init 21 yes; work 21 "feat: y (#7)"; phase 21 verified; report 21 "$AT" "$(head_of)"
  cq record 7 --member 21 --security-left no > /dev/null; cq next 7 > /dev/null; run; stops "a commit of #21 that names the root only" "do not reference #21"
  chain_of_two outsider; python3 - "$S/gh/21/comments.json" <<'P'
import json, sys
c = json.load(open(sys.argv[1])); c.append(dict(c[-1], id=5, body="stop", body_html="<p>stop</p>", user={"login": "other", "type": "User"})); json.dump(c, open(sys.argv[1], "w"))
P
  run; stops "somebody wrote on #21" "#21: "
  chain_of_two moved; git -C "$C" checkout -q main; echo z > "$C/z"; git -C "$C" add z; git -C "$C" commit -qm "other (#55)"; git -C "$C" push -q origin main; git -C "$C" checkout -q idd/7-x
  run; stops "another pull request landed meanwhile" "the branch is behind main"
  chain_of_two damaged; echo '{"schema": 1}' > "$C/.claude/.idd/state/idd-all-chain-7.json"; run; stops "a chain state that cannot be used is not read as no chain" "chain — its record cannot be used"
  assert_eq "… and the pull request promises nothing" "true not_clean" "$(python3 "$CS" chain-check --cwd "$C" --repo o/r --issue 7 > "$S/cc"; field chain < "$S/cc") $(field state < "$S/cc")"
  chain_of_two decision; pr; OUT=$(python3 "$CS" run --cwd "$C" --repo o/r --issue 7 --accept-report 701 --max-severity LOW 2> /dev/null); stops "a decision about one report" "a decision names one report of one issue"
  scenario alone; solve_root; cq next 7 > /dev/null; run; assert_eq "no derived issue: merged as before" merged "$(printf '%s' "$OUT" | field status)"
  assert_eq "… and the result has no list" "<missing>" "$(printf '%s' "$OUT" | field issues)"
  assert_output_grep "… and the message is as before" 'Refs #7\n\nMerged by /idd-all after a clean verify' "$S/gh/all.log"
  scenario epic-merge; issue 7 open epic "- [ ] #11 a"; issue 11; echo '[]' > "$S/gh/7/comments.json"; init 7; cq start 7 --no-chain no > /dev/null; cq next 7 > /dev/null; solve 11
  cq record 7 --member 11 --security-left no > /dev/null; cq next 7 > /dev/null; run; assert_eq "an epic without a Diagnosis: its children merge" merged "$(printf '%s' "$OUT" | field status)"
  assert_eq "… and the epic is not among the issues to close" "[11]" "$(printf '%s' "$OUT" | field issues)"
  python3 "$CS" reset --cwd "$C" --issue 7 --finish yes --keep-stopped yes; assert_eq "the clean-up takes the whole chain" "" "$(cd "$C/.claude/.idd/state" && ls | grep -v lock)"
fi

# spectra-scenario: idd-pr-hitl-modes / an issue of a chain fixes what its root would fix
if group depth-of-fixing; then
  scenario fixing; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; solve 21 "In-scope fix:MEDIUM:x"
  nxt() { python3 "$CS" next --cwd "$C" --repo o/r --issue 21 --read-only yes | field "$1"; }
  assert_eq "an In-scope fix is fixed in a chain too" fix "$(nxt decision)"
  scenario clean-sub; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; solve 21
  assert_eq "a clean round stops" "stop false" "$(nxt decision) $(nxt merge)"
  scenario review-sub; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; AT=$(head_of); init 21 yes yes; work 21; report 21 "$AT" "$(head_of)" "In-scope fix:MEDIUM:x"
  assert_eq "with --review it is left to a person, as before" stop "$(nxt decision)"
fi

if group text; then
  assert_eq "the skill idd-all-chain is gone" no "$([ -e "$PLUGIN/skills/idd-all-chain" ] && echo yes || echo no)"
  # a live text names it only as the spec capability, as the state file, or to say that it was folded in (#457)
  LEFT=$(cd "$ROOT" && grep -rnE '/idd-all-chain|idd-all-chain' plugins/issue-driven-dev/skills plugins/issue-driven-dev/references plugins/issue-driven-dev/rules \
    plugins/issue-driven-dev/hooks plugins/issue-driven-dev/MANIFESTO.md README.md docs/commands.md docs/workflows.md docs/wiki \
    | grep -vE 'capability `idd-all-chain`|specs/idd-all-chain/|add-idd-all-chain-skill|idd-all-chain-<?N|#457')
  assert_eq "no live text sends anybody to the removed skill" "" "$LEFT"
  # each call stands in a bash block of the skill, with the values of that block
  python3 - "$SKILL" > "$W/calls" <<'P'
import re, sys
for block in re.findall(r"^[ \t]*```bash\n(.*?)^[ \t]*```", open(sys.argv[1], encoding="utf-8").read(), re.S | re.M):
    for call in re.findall(r'chain-queue\.py" (epic|start|next|record|check|report)\b|close-stage\.py" (chain-check)\b', block):
        print("".join(call), "-" if "CWD" in block else "without a folder")
P
  for call in epic start next record check report chain-check; do assert_grep "idd-all calls $call in a block" "$call -" "$(cat "$W/calls")"; done
  refute_grep "no block calls it without naming the folder" "without a folder" "$(cat "$W/calls")"
  assert_output_grep "the Refs line is the one of the chain" 'CHAIN_REFS' "$SKILL"
  assert_output_grep "--no-chain is a flag of idd-all" '--no-chain' "$SKILL"
  refute_output_grep "nothing asks whether to chain" 'AskUserQuestion.*chain' "$SKILL"
  assert_output_grep "the configuration field is documented" '"chain": false' "$PLUGIN/references/config-protocol.md"
  for f in README.md docs/commands.md plugins/issue-driven-dev/references/usecase-routing.md plugins/issue-driven-dev/references/chain-flow.md; do
    assert_output_grep "$f names the way to turn it off" '--no-chain' "$ROOT/$f"
  done
fi

# ── what the review of the branch found (#457) ─────────────────────────────
people() { # issue author [editor] [editedAt]: who wrote it, and who edited it last
  python3 - "$S/gh/$1/authors.json" "$2" "${3:-}" "${4:-2020-01-01T00:00:00Z}" <<'P'
import json, sys
path, author, editor, at = sys.argv[1:]
e = {"login": editor, "__typename": "User"} if editor else None
json.dump({"data": {"repository": {"issue": {"state": "OPEN", "author": {"login": author}, "editor": e, "lastEditedAt": at if e else None,
    "userContentEdits": {"totalCount": 1 if e else 0, "nodes": [{"editedAt": at, "editor": e}] if e else []},
    "timelineItems": {"totalCount": 0, "filteredCount": 0, "nodes": []}}}}}, open(path, "w"))
P
}
stranger() { echo '{"permission": "read", "role_name": "read"}' > "$S/gh/perm-stranger.json"; }
says() { # issue login [minutes from now]: a comment
  python3 - "$S/gh/$1/comments.json" "$2" "${3:-0}" <<'P'
import json, os, sys, time
p, who, m = sys.argv[1:]; c = json.load(open(p)) if os.path.exists(p) else []
at = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 60 * float(m)))
c.append({"id": 900 + len(c), "node_id": "x", "html_url": "u", "user": {"login": who, "type": "User"}, "author_association": "NONE",
          "created_at": at, "updated_at": at, "body": "wait", "body_html": "<p>wait</p>"}); json.dump(c, open(p, "w"))
P
}
older() { # issue minutes: its run record began so long ago
  python3 - "$C/.claude/.idd/state/idd-all-run-$1.json" "$2" <<'P'
import json, sys, time
p, m = sys.argv[1:]; st = json.load(open(p)); st["created_at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 60 * float(m))); json.dump(st, open(p, "w"))
P
}
rec() { cq record 7 --member "$1" --security-left "${2:-no}"; }
# spectra-scenario: idd-all-chain / who decides what an epic brings in / whose text is taken
if group people; then
  scenario nested; stranger; issue 7 open epic "- [ ] #10 a
- [ ] #11 b
- [ ] #12 c"; issue 10 open epic "- [ ] #40 x"; issue 11 open epic "- [ ] #50 x"; for m in 12 40 50; do issue $m; done; people 11 stranger
  init 7; cq start 7 --no-chain no > /dev/null
  next_is "a nested epic of an account that can write: its child" 40; solve 40; rec 40 > /dev/null
  next_is "a nested epic of a stranger: its list is not read" 12; assert_grep_re "… and the reason says who" "#11 .*stranger has no write access" "$(left)"
  solve 12; rec 12 > /dev/null; next_is "nothing of #50" done
  people 10 me stranger "$(date -u +%Y-%m-%dT%H:%M:%SZ)"; echo '[]' > "$S/gh/7/comments.json"; echo '[]' > "$S/gh/10/comments.json"; run
  stops "a stranger edited the nested epic during the run" "#10: "
  scenario nested-ok; issue 7 open epic "- [ ] #10 a"; issue 10 open epic "- [ ] #40 x"; issue 40; init 7; cq start 7 --no-chain no > /dev/null; cq next 7 > /dev/null; solve 40; rec 40 > /dev/null; cq next 7 > /dev/null
  echo '[]' > "$S/gh/7/comments.json"; echo '[]' > "$S/gh/10/comments.json"; says 10 colleague 1; run; stops "somebody wrote on the nested epic" "#10: colleague commented"
  rm "$S/gh/10/comments.json"; echo '[]' > "$S/gh/10/comments.json"; run; assert_eq "nobody did: merged" merged "$(printf '%s' "$OUT" | field status)"
  scenario root-epic; stranger; issue 7 open epic "- [ ] #11 a"; issue 11; people 7 me stranger
  python3 "$CQ" epic --cwd "$C" --repo o/r --issue 7 --no-chain no > "$S/out"; assert_exit "an epic a stranger edited last is not run" 3 $?; assert_grep "… and says why" "stranger has no write access" "$(cat "$S/out")"
  init 7; cq start 7 --no-chain no > /dev/null; next_is "nor is its list read later" done
  scenario hidden; issue 7 open epic "- [ ] #11 a
<!-- - [ ] #12 b -->
<!--
- [ ] #13 c
-->
\`<!--\` is how a comment begins
- [ ] #14 d
<!-- left open
- [ ] #15 e"; for m in 11 12 13 14 15; do issue $m; done
  assert_eq "a child inside an HTML comment is none" "11 14" "$(python3 "$PLUGIN/scripts/tracker-check.py" children --repo o/r 7 | tr '\n' ' ' | sed 's/ $//')"
  scenario strange-child; stranger; issue 7 open epic "$(for m in 11 12 13 14 15; do echo "- [ ] #$m x"; done)"; for m in 11 12 13 14 15; do issue $m; done
  people 11 stranger; people 12 me stranger; says 13 stranger -600; printf '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"me"},"editor":null,"lastEditedAt":"2020-01-01T00:00:00Z","userContentEdits":{"totalCount":1,"nodes":[]},"timelineItems":{"filteredCount":0,"nodes":[]}}}}}' > "$S/gh/14/authors.json"
  init 7; cq start 7 --no-chain no > /dev/null; next_is "children a stranger wrote, edited or commented on are left out" 15
  for m in 11 12 13; do assert_grep_re "#$m: … with that reason" "#$m [^;]*stranger has no write access" "$(left)"; done; assert_grep_re "#14: an editor GitHub does not name" "#14 [^;]*last editor" "$(left)"
  # M6: the word of a colleague, after the run began and before the issue's own run
  scenario waiting; issue 7 open epic "- [ ] #11 a
- [ ] #12 b"; issue 11; issue 12; init 7; older 7 30; cq start 7 --no-chain no > /dev/null; cq next 7 > /dev/null; solve 11; rec 11 > /dev/null; says 12 colleague -5
  cq next 7 > /dev/null; echo '[]' > "$S/gh/7/comments.json"; cp "$S/gh/12/comments.json" "$S/said"; solve 12
  python3 - "$S/gh/12/comments.json" "$S/said" <<'P'
import json, sys
a, b = (json.load(open(p)) for p in sys.argv[1:]); json.dump(b + [c for c in a if c["id"] != 900], open(sys.argv[1], "w"))
P
  rec 12 > /dev/null; cq next 7 > /dev/null; run; stops "a colleague wrote on a waiting child" "#12: colleague commented"
  scenario waiting-derived; solve_root; older 7 30; spawn 21 sister-bug; python3 - "$C/.claude/.idd/state/chain-spawned-issues.json" <<'P'
import json, sys, time
p = sys.argv[1]; d = json.load(open(p)); d["spawned"][0]["filed_at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 600)); json.dump(d, open(p, "w"))
P
  cq next 7 > /dev/null; solve 21; says 21 colleague -5; rec 21 > /dev/null; cq next 7 > /dev/null; run; stops "a colleague wrote on a derived issue before its run" "#21: colleague commented"
fi

# spectra-scenario: idd-all-chain / the answer about security cannot be lost / when the branch stays in the clone
if group held; then
  check() { bash "$PLUGIN/scripts/keep-commits.sh" --check yes --cwd "$C" --issue 7 --branch idd/7-x --repo o/r > "$S/out" 2>&1; }
  one() { scenario "$1"; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; work 21; }
  for answer in yes unknown; do
    one "rewritten-$answer"; git -C "$C" commit -q --amend -m "feat: y (#21)"; git -C "$C" reset -q --soft HEAD~2; git -C "$C" commit -qm "feat: z (#21)"; rec 21 $answer > /dev/null
    check; assert_exit "$answer, and the run rewrote the branch: nothing is published" 3 $?
    one "elsewhere-$answer"; git -C "$C" checkout -q main; rec 21 $answer > /dev/null; assert_exit "$answer, and the clone is on another branch: refused" 3 $?
    git -C "$C" checkout -q idd/7-x; check; assert_exit "… and nothing is published" 3 $?; assert_grep "… the record names the issue" "#21" "$(git -C "$C" config --local --get-all branch.idd/7-x.iddwithheld)"
  done
  one unrecorded; check; assert_exit "the outcome was never recorded: nothing is published" 3 $?; assert_grep "… and says which run" "#21" "$(cat "$S/out")"
  solve 21; rec 21 unknown > /dev/null; cq next 7 > /dev/null; check; assert_exit "recorded, and its commit is clean: published" 0 $?
  one answered; rec 21 no > /dev/null; check; assert_exit "answered no: published" 0 $?
  scenario damaged-state; solve_root; echo '{}' > "$C/.claude/.idd/state/idd-all-chain-7.json"; check; assert_exit "a chain state that cannot be read: nothing is published" 3 $?
fi

# spectra-scenario: idd-all-chain / a chain merges when every issue in it passes / which chains merge (the chain that did not end)
if group unfinished; then
  scenario never-asked; solve_root; run; stops "next was never asked" "the chain did not end"
  assert_eq "… the pull request promises nothing" "true not_clean" "$(python3 "$CS" chain-check --cwd "$C" --repo o/r --issue 7 > "$S/cc"; field chain < "$S/cc") $(field state < "$S/cc")"
  assert_eq "… and report says so" true "$(python3 "$CQ" report --cwd "$C" --issue 7 | field chain)"
  scenario first-next; solve_root; spawn 21 sister-bug; rm "$C/.claude/.idd/state/chain-spawned-issues.json"; cq next 7 > /dev/null; assert_exit "the first next stops" 3 $?; run; stops "… and so does the merge" "the chain did not end"
  scenario empty-run; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; AT=$(head_of); init 21 yes; phase 21 verified; report 21 "$AT" "$AT"; rec 21 > /dev/null; cq next 7 > /dev/null
  assert_eq "an issue that added no commit is not in Refs" "#7" "$(python3 "$CQ" report --cwd "$C" --issue 7 | field refs)"
  run; assert_output_grep "… nor in the squash message" 'Refs #7\n' "$S/gh/all.log"; assert_eq "… nor among the issues to close" "[7]" "$(printf '%s' "$OUT" | field issues)"
  scenario again; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; M="$C/.claude/.idd/state/chain-spawned-issues.json"; jq '.in_flight = null' "$M" > "$S/m"; cp "$S/m" "$M"; cq next 7 > /dev/null
  assert_eq "asked again, the manifest says which issue runs" 21 "$(jq .in_flight "$M")"
fi

# spectra-scenario: idd-all-chain / a chain belongs to one run
if group owner; then
  ST="" ; id_of() { jq -r .run_id "$C/.claude/.idd/state/idd-all-run-$1.json"; }
  scenario owner; solve_root; spawn 21 sister-bug
  cq next 7 --run-id 0000000000000000 > /dev/null; assert_exit "next of another run" 3 $?; cq next 7 --run-id "$(id_of 7)" > /dev/null; assert_exit "next of this run" 0 $?
  cq record 7 --member 21 --security-left no --run-id 0000000000000000 > /dev/null; assert_exit "record of another run" 3 $?
  assert_eq "report for another run: no chain that passed" "true of another run" "$(python3 "$CQ" report --cwd "$C" --issue 7 --run-id 0000000000000000 > "$S/r"; field chain < "$S/r") $(field why < "$S/r" | grep -o 'of another run')"
  # another root in the same clone
  issue 5; python3 "$CS" init --cwd "$C" --repo o/r --issue 5 --path PR --requested-path PR --interaction unattended --branch idd/5-y --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none > /dev/null
  cp "$C/.claude/.idd/state/chain-spawned-issues.json" "$S/before"; OUT=$(cq start 5 --no-chain no); assert_grep "a chain that has not ended: the next root does not take its manifest" "→ Chain: off — the chain of #7" "$OUT"
  require "… which is as it was" cmp -s "$S/before" "$C/.claude/.idd/state/chain-spawned-issues.json"
  jq '.session_id = "x"' "$S/before" > "$C/.claude/.idd/state/chain-spawned-issues.json"; cq next 7 > /dev/null; assert_exit "a manifest of another run is refused" 3 $?
  # the state of a chain that crashed: its root was started again since, or never cleaned up
  scenario crashed; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; D="$C/.claude/.idd/state"
  jq '.root = 5 | .branch = "idd/5-y" | .run_id = "1111111111111111"' "$D/idd-all-chain-7.json" > "$D/idd-all-chain-5.json"
  assert_eq "the state of a crashed chain does not hide this one" 7 "$(python3 "$CQ" check --cwd "$C" --issue 21 --field root 2> /dev/null)"
  init 21 yes; python3 "$CS" reset --cwd "$C" --issue 21 --finish yes --keep-stopped yes 2> "$S/err"; assert_grep "… nor from the clean-up" "the chain of #7" "$(cat "$S/err")"
  touch -d '3 days ago' "$D"/*; cq next 7 > /dev/null; jq '.root = 9 | .done = false' "$D/idd-all-chain-7.json" > "$D/idd-all-chain-9.json"
fi

# spectra-scenario: idd-all-chain / a stopped chain is taken up by the next run of its root / what the next run does
past() { # issue: its reports, which ./report.py dates a day ahead, are of an earlier run
  python3 - "$S/gh/$1/comments.json" <<'P'
import json, sys, time
at = lambda s: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + s)); c = json.load(open(sys.argv[1]))
for x in c:
    for k in ("created_at", "updated_at"):
        x[k] = at(-60) if x[k] > at(3600) else x[k]
json.dump(c, open(sys.argv[1], "w"))
P
}
again7() { past 7; python3 "$CS" reset --cwd "$C" --issue 7 2> /dev/null; init 7; OUT=$(cq start 7 --no-chain "${1:-no}"); RC=$?; }
verify7() { report 7 "$(git -C "$C" merge-base origin/main HEAD)" "$(head_of)" "$@"; }
if group rerun; then
  refs() { python3 "$CQ" report --cwd "$C" --issue 7 | field refs; }
  # everything passed, and another pull request landed meanwhile
  chain_of_two behind; git -C "$C" checkout -q main; echo z > "$C/z"; git -C "$C" add z; git -C "$C" commit -qm "other (#55)"; git -C "$C" push -q origin main; git -C "$C" checkout -q idd/7-x
  run; stops "the default branch moved on" "the branch is behind main"; python3 "$CS" reset --cwd "$C" --issue 7 --finish yes --keep-stopped yes 2> /dev/null
  again7; assert_grep "the next run takes the issues of the branch up" "#21" "$OUT"; assert_eq "… and names them from the start" "#7 #21" "$(refs)"
  git -C "$C" fetch -q origin; git -C "$C" merge -q --no-edit origin/main; verify7; next_is "nothing is left to run" done
  run; assert_eq "the whole branch verified again for #7: merged" "merged [7, 21]" "$(printf '%s' "$OUT" | field status) $(printf '%s' "$OUT" | field issues)"
  # #21 failed, and #22 never ran
  scenario failed; solve_root; spawn 21 sister-bug; spawn 22 sister-bug; cq next 7 > /dev/null; FROM=$(head_of); solve 21 "Blocking:HIGH:b"; phase 21 needs-fix; rec 21 > /dev/null; cq next 7 > /dev/null
  python3 "$CS" reset --cwd "$C" --issue 7 --finish yes --keep-stopped yes 2> /dev/null; again7; verify7; past 21
  next_is "the issue that failed runs again" 21; assert_eq "… and is verified from where it first began" "$FROM" "$(python3 "$CQ" check --cwd "$C" --issue 21 --field before)"
  solve 21; rec 21 > /dev/null; next_is "then the one that waited" 22; solve 22; rec 22 > /dev/null; next_is "then none" done
  assert_eq "the Refs line" "#7 #21 #22" "$(refs)"; run; assert_eq "every issue passes now: merged" merged "$(printf '%s' "$OUT" | field status)"
  # a session that died
  scenario died; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; work 21; again7; verify7
  bash "$PLUGIN/scripts/keep-commits.sh" --check yes --cwd "$C" --issue 7 --branch idd/7-x --repo o/r > /dev/null; assert_exit "nobody said whether #21 is safe: nothing is published" 3 $?
  next_is "the issue that was in flight runs again" 21; solve 21; rec 21 > /dev/null; next_is "the end" done; run; assert_eq "merged" merged "$(printf '%s' "$OUT" | field status)"
  # the chain is off now
  scenario rerun-off; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; solve 21 "Blocking:HIGH:b"; phase 21 needs-fix; rec 21 > /dev/null; again7 yes; verify7
  next_is "--no-chain: nothing runs" done; assert_eq "… and the pull request names what it holds" "#7 #21" "$(refs)"; run; stops "… and is not merged" "#21 ended as failed"
  # a branch that is new, or rewritten
  chain_of_two rebuilt; git -C "$C" reset -q --hard "$BASE"; again7; assert_eq "a branch without the old commits begins anew" "0 #7" "$RC $(refs)"
  chain_of_two rebased; git -C "$C" commit -q --amend -m "feat: reworded (#21)"; again7; assert_exit "commits of #21 that the chain did not make: the run stops" 3 "$RC"; assert_grep "… and says what to do" "by hand" "$(cat "$S/err")"
  chain_of_two landed; git -C "$C" push -q origin HEAD:main; git -C "$C" fetch -q origin; again7; assert_eq "merged meanwhile: begins anew" "#7" "$(refs)"
  # a commit of the new run that names neither
  chain_of_two unnamed; again7; work 7 "feat: nothing said"; verify7; cq next 7 > /dev/null; run; stops "a commit of the new run that names no issue" "do not reference #7"
fi
# spectra-scenario: idd-all-chain / a stopped chain is taken up by the next run of its root / what the next run does (what changed since)
epic_of() { issue 7 open epic "$(for m in "$@"; do echo "- [ ] #$m x"; done)"; for m in "$@"; do [ -d "$S/gh/$m" ] || issue "$m"; done; }
epic() { scenario "$1"; shift; epic_of "$@"; echo '[]' > "$S/gh/7/comments.json"; init 7; cq start 7 --no-chain no > /dev/null; }
child() { next_is "the child #$1" "$1"; solve "$@"; rec "$1" > /dev/null; }
status() { printf '%s' "$OUT" | field status; }
held_now() { bash "$PLUGIN/scripts/keep-commits.sh" --check yes --cwd "$C" --issue 7 --branch idd/7-x --repo o/r > "$S/out"; }
squash() { git -C "$C" reset -q --soft "$BASE"; git -C "$C" commit -qm "feat: all (#7)"; }
if group rerun-doubt; then
  # what somebody wrote on an epic is not forgotten by the next run
  epic objection 11; child 11; cq next 7 > /dev/null; says 7 colleague; sleep 1
  run; stops "a colleague wrote on the epic" "colleague commented"
  again7; cq next 7 > /dev/null; run; stops "… and the next run does not forget it" "colleague commented"
  # a member whose text, record or place in the epic changed since
  chain_of_two edited; issue 21 open "" "do something else"; again7; assert_grep "the text of a verified issue changed: it runs again" "#21 run (again)" "$OUT"
  verify7; next_is "… after the root" 21; assert_grep "… and counts as open until then" '"outcome": "open"' "$(python3 "$CQ" report --cwd "$C" --issue 7)"
  past 21; solve 21; rec 21 > /dev/null; next_is "… once" done; run; assert_eq "… then it is merged" merged "$(status)"
  chain_of_two status-only; phase 21 implemented; again7; verify7; next_is "Current Status alone changed: nothing runs again" done
  chain_of_two record-lost; rm "$C/.claude/.idd/state/idd-all-run-21.json"; again7; verify7; next_is "the record of its run is gone: it runs again" 21
  chain_of_two unreadable; mv "$S/gh/21/issue.json" "$S/gone"; again7; assert_exit "its text cannot be read: the run stops" 3 "$RC"
  epic delisted 11 12; child 11; child 12 "Blocking:HIGH:b"; epic_of 12; again7
  next_is "a child that is off the list, with its commits on the branch: the chain ends" done; assert_grep "… and says so" "#11 of an earlier run is no open child of #7 any more" "$OUT"
  run; stops "… and a person decides" "no open child"
  # an epic can be merged by a second run
  epic order 11 12; next_is "#11" 11; solve 11 "In-scope fix:MEDIUM:x"; phase 11 needs-fix; rec 11 > /dev/null; child 12; cq next 7 > /dev/null
  again7; past 11; child 11; next_is "the end" done; run
  assert_eq "an open child ran again after a verified one: merged" "merged [12, 11]" "$(status) $(printf '%s' "$OUT" | field issues)"
  epic aged 11; child 11; cq next 7 > /dev/null; R11="$C/.claude/.idd/state/idd-all-run-11.json"
  jq --arg at "$(date -u -d '25 hours ago' +%Y-%m-%dT%H:%M:%SZ)" '.rounds[-1].at = $at' "$R11" > "$S/r11"; cp "$S/r11" "$R11"
  again7; past 11; child 11; next_is "the end" done; run; assert_eq "the verify of a child is a day old: it is verified again, and merged" merged "$(status)"
  # what waited
  scenario waited; solve_root; spawn 21 sister-bug; spawn 22 sister-bug; cq next 7 > /dev/null; solve 21 "Blocking:HIGH:b"; phase 21 needs-fix; rec 21 > /dev/null; cq next 7 > /dev/null
  says 22 colleague; cp "$S/gh/22/comments.json" "$S/said"; sleep 1; again7; verify7; past 21; next_is "#21 again" 21; solve 21; rec 21 > /dev/null; next_is "then #22" 22
  rm "$S/gh/22/comments.json"; solve 22; jq -s '.[1] + .[0]' "$S/gh/22/comments.json" "$S/said" > "$S/both"; cp "$S/both" "$S/gh/22/comments.json"
  rec 22 > /dev/null; cq next 7 > /dev/null; run; assert_eq "an answer on an issue that waited, before this run read it, does not stop the merge" merged "$(status)"
  scenario root-failed; init 7; cq start 7 --no-chain no > /dev/null; work 7; report 7 "$BASE" "$(head_of)" "Blocking:HIGH:b"; spawn 21 sister-bug; next_is "the root did not pass" done
  python3 "$CS" reset --cwd "$C" --issue 7 --finish yes --keep-stopped yes 2> /dev/null; again7; assert_grep "what it filed waits for the next run" "waited in an earlier run: #21" "$OUT"
  work 7; verify7; next_is "… which runs it" 21
  scenario twice; solve_root; spawn 21 sister-bug; OUT=$(cq start 7 --no-chain no); assert_grep "start twice in one run: on" "→ Chain: on" "$OUT"; next_is "… and what was filed is still there" 21
fi

# spectra-scenario: idd-all-chain / a stopped chain is taken up by the next run of its root / what the next run does (what the branch still holds)
if group rerun-branch; then
  # a mark of commits that are gone
  chain_of_two unmarked; git -C "$C" config --local --add branch.idd/7-x.iddwithheld "#21"; again7
  held_now; assert_exit "the commits of #21 are there: withheld" 3 $?; assert_grep "… and the line names #21" "of #21, which ran in the chain of #7" "$(cat "$S/out")"
  git -C "$C" reset -q --hard "$BASE"; again7; assert_eq "they are gone: so is the mark" "" "$(git -C "$C" config --local --get-all branch.idd/7-x.iddwithheld)"
  # … but not while what they withheld is still there, in whatever commit
  chain_of_two squashed; git -C "$C" config --local --add branch.idd/7-x.iddwithheld "#21"; squash; again7
  held_now; assert_exit "squashed into a commit of #7: still withheld" 3 $?
  epic nameless 11; cq next 7 > /dev/null; work 11 "feat: nothing said"; again7
  held_now; assert_exit "the run of #11 died after a commit that names nobody: withheld" 3 $?; assert_grep "… and it is taken up" "#11 run (again)" "$OUT"
  epic died-squashed 11 12; child 11; cq next 7 > /dev/null; work 12; squash; again7
  held_now; assert_exit "the run of #12 died, and everything was squashed: withheld" 3 $?; assert_grep "… and the line names it" "#12" "$(cat "$S/out")"
  # an epic in between that is off the list
  scenario nested-off; issue 7 open epic "- [ ] #10 a
- [ ] #12 b"; issue 10 open epic "- [ ] #11 x"; issue 11; issue 12; echo '[]' > "$S/gh/7/comments.json"; echo '[]' > "$S/gh/10/comments.json"
  init 7; cq start 7 --no-chain no > /dev/null; child 11; child 12 "Blocking:HIGH:b"; cp "$C/.claude/.idd/state/idd-all-chain-7.json" "$S/first"
  again7; past 12; child 12; next_is "the nested epic is still listed: the end" done; run; assert_eq "… merged" merged "$(status)"
  scenario nested-off2; issue 7 open epic "- [ ] #10 a
- [ ] #12 b"; issue 10 open epic "- [ ] #11 x"; issue 11; issue 12; echo '[]' > "$S/gh/7/comments.json"; echo '[]' > "$S/gh/10/comments.json"
  init 7; cq start 7 --no-chain no > /dev/null; child 11; child 12 "Blocking:HIGH:b"; issue 7 open epic "- [ ] #12 b"; again7; past 12; child 12
  next_is "the nested epic is off the list: the end" done; run; stops "… and a person decides about its child" "#11 came from the list of #10"
  # an epic that an issue filed
  scenario derived-epic; solve_root; issue 21 open epic "- [ ] #31 x"; issue 31; echo '[]' > "$S/gh/21/comments.json"; spawn 21 sister-bug; spawn 22 sister-bug; child 31; child 22 "Blocking:HIGH:b"
  again7; verify7; past 22; child 22; next_is "the end" done; run; assert_eq "a derived epic is read again, and its child merged" merged "$(status)"
  for flag in yes no; do   # the two ways on which no list is read again: the chain is off, and the root did not pass at first
    scenario "derived-off-$flag"; solve_root; issue 21 open epic "- [ ] #31 x"; issue 31; echo '[]' > "$S/gh/21/comments.json"; spawn 21 sister-bug; child 31; cq next 7 > /dev/null
    issue 21 open epic "- [x] #31 x"; again7 $flag; if [ $flag = no ]; then verify7 "Blocking:HIGH:b"; cq next 7 > /dev/null; fi; verify7; cq next 7 > /dev/null
    run; stops "--no-chain $flag, and nobody read the list of the derived epic again" "#31 came from the list of #21"
  done
  # somebody took up an issue that waited
  scenario taken; solve_root; spawn 21 sister-bug; spawn 22 sister-bug; cq next 7 > /dev/null; solve 21 "Blocking:HIGH:b"; phase 21 needs-fix; rec 21 > /dev/null; cq next 7 > /dev/null
  git -C "$C" branch idd/22-own main; git -C "$C" checkout -q idd/22-own; echo o > "$C/o"; git -C "$C" add o; git -C "$C" commit -qm "feat: o (#22)"; git -C "$C" push -q origin idd/22-own; git -C "$C" checkout -q idd/7-x
  again7; verify7; past 21; child 21; next_is "an issue that waited and has a branch of its own now is not run" done; assert_grep "… and the report says why" "#22 existing work" "$(left)"
  # its text changed while its outcome was not recorded yet: the Diagnosis says what the body was
  DR="$PLUGIN/scripts/diagnosis-resume.py"
  for what in kept changed; do
    scenario "stamped-$what"; solve_root; spawn 21 sister-bug; cq next 7 > /dev/null; solve 21
    python3 -c 'import json, sys; sys.path.insert(0, sys.argv[1]); from current_status_splice import sealed; p = sys.argv[2]; i = json.load(open(p))
i["body"] = "\n".join(sealed(i["body"].split("\n"), 0, [])); json.dump(i, open(p, "w"))' "$PLUGIN/scripts/lib" "$S/gh/21/issue.json"   # as idd-update writes it
    D=$(python3 "$DR" body-digest --repo o/r --issue 21 | grep -oE '[0-9a-f]{64}'); jq -r '.[0].body' "$S/gh/21/comments.json" | python3 "$DR" stamp --digest "$D" > "$S/stamped"
    jq --rawfile b "$S/stamped" '.[0].body = $b' "$S/gh/21/comments.json" > "$S/c21"; cp "$S/c21" "$S/gh/21/comments.json"
    [ "$what" = kept ] || { jq '.body = "Also do X.\n\n" + .body' "$S/gh/21/issue.json" > "$S/i21"; cp "$S/i21" "$S/gh/21/issue.json"; }
    rec 21 > /dev/null; cq next 7 > /dev/null; python3 "$DR" check --repo o/r --issue 21 --cwd "$C" > "$S/check" 2>&1; again7; verify7
    if [ "$what" = kept ]; then next_is "a stamped Diagnosis and the same text: nothing runs again" done
    else assert_grep "the text changed before the outcome was recorded" "REASON=body-changed" "$(cat "$S/check")"; next_is "… it runs again" 21; fi
  done
  scenario closed-since; solve_root; spawn 21 sister-bug; child 21; cq next 7 > /dev/null; issue 21 closed; again7; verify7; next_is "a verified issue somebody closed: nothing runs" done; run; stops "… and a person decides" "#21 ended as open"
  # the run goes on in another clone
  chain_of_two moved-run; mkdir -p "$S/to/.claude/.idd/state"
  python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import chainstate; chainstate.move(sys.argv[2], sys.argv[3], 7, "idd/7-z")' "$PLUGIN/scripts/lib" "$C" "$S/to"
  assert_eq "a run that moves takes the records of its issues along" "idd/7-z idd/7-z" \
    "$(jq -r .branch "$S/to/.claude/.idd/state/idd-all-run-21.json") $(jq -r .branch "$S/to/.claude/.idd/state/idd-all-chain-7.json")"
fi
fi
print_summary chain
