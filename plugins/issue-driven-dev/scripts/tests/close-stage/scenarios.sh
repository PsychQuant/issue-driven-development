#!/usr/bin/env bash
# close-stage suite (#392) — scripts/close-stage.py runs /idd-all's close stage
# in one process: every guardrail, then the squash merge or the push.
#
# gh is replaced by fake-gh.py (answers from a scenario directory, logs every
# call); git is real: each scenario gets a throwaway repository whose origin is
# a local bare remote at .../o/r.git (so the origin check sees repo o/r), and
# the direct-commit cases really push there. Each guardrail is checked twice:
# the run stops with the expected reason, and the merge / push did NOT happen.

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
CS="$HERE/../../close-stage.py"
FAKE="$HERE/fake-gh.py"
# run_parallel.py puts these lines in front of every scenario, so each has a sandbox of its own (#452): no GIT_*
# variable of the caller is left, GIT_CONFIG (#667) among them, git reads no configuration of this machine, and the
# EXIT trap removes it all. A case that is about one of those variables sets its own.
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1
# #630: every temporary file of a block, and Python's last-resort probe of the current directory (`tempfile` writes
# a file holding "blat" there when it finds no other directory usable), lands in a directory the block removes on exit.
mkdir -p "$WORK/tmp"; export TMPDIR="$WORK/tmp"; cd "$WORK" || exit 1
export IDD_CLOSE_STAGE_TEST=1 IDD_SLEEP=0
# Every process close-stage.py starts in a scenario is watched (../spawn-audit/sitecustomize.py, #667): the log gets one
# line for each, and run_parallel.py ends every scenario with spawn_audit_check.
export IDD_SPAWN_AUDIT="$WORK/spawn-audit.log" PYTHONPATH="$HERE/../spawn-audit${PYTHONPATH:+:$PYTHONPATH}"
: > "$IDD_SPAWN_AUDIT"
# The local CI gate is replaced by fake-ci-gate.py (exit code from <scenario>/gh/ci-gate.rc, default 10 = remote mode).
export IDD_CI_GATE="$HERE/fake-ci-gate.py"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
REPO=o/r; N=7
# What GitHub writes on the check run of a job that it never started (#888)
NOT_ACQUIRED="The job was not acquired by Runner of type hosted even after multiple attempts"
BILLING="The job was not started because recent account payments have failed or your spending limit needs to be increased. Please check the 'Billing & plans' section in your settings"
export FX="$HERE/fixtures"   # GitHub's rendering of fixtures/*.md (../verify-gate/render-fixtures.sh <paths>)

# spec-example: idd-all-rest / every process the helpers start goes without GIT_CONFIG (row 1, this suite)
spawn_audit_check() { assert_eq "every process close-stage.py started in this scenario got an environment without GIT_CONFIG (#667)" "" "$(spawn_audit_bad)"; }
spawn_audit_bad() { # → the BAD lines of the watcher's log, counted; a log that cannot be read says so (grep's read error, exit 2, is not "no BAD", #756)
  local bad rc
  { [ -f "$IDD_SPAWN_AUDIT" ] && [ -r "$IDD_SPAWN_AUDIT" ]; } || { echo "the log of the watcher cannot be read"; return; }
  bad=$(grep '^BAD ' "$IDD_SPAWN_AUDIT" 2> /dev/null); rc=$?
  [ "$rc" -le 1 ] || { echo "the log of the watcher cannot be read (grep exit $rc)"; return; }
  [ -z "$bad" ] || printf '%s\n' "$bad" | LC_ALL=C sort | uniq -c
}
# The question list every run of this suite records (#918): a run with one answered question. A case about the list makes its own.
QL="$WORK/questions.json"; QLAPSE="$(date -u +%Y-%m-%dT%H:%M:%SZ)"; export CLAUDE_CODE_SESSION_ID=s IDD_RUNS_DIR="$WORK/runs"
question_file() { # file [class-site state [issue]] → a list of the run r1 with that one question
  printf '{"schema":1,"run":"%s","session":"s","first":1,"repo":"o/r","started_at":"%s","updated_at":"%s","ended_at":%s,"wait_started_at":null,"away":false,"questions":[{"id":"q1","issue":%s,"site":"%s","class":"%s","question":"what is slow","options":[],"default":"d","state":"%s","answer":null,"consent":null,"subject":null,"asked_at":"%s","settled_at":null}]}' \
    "${QRUN:-r1}" "$QLAPSE" "$QLAPSE" "${QEND:-null}" "${4:-7}" "${2:-ambiguity}" "$(case "${2:-ambiguity}" in (ambiguity|layer-v) echo intent;; (plan-approval) echo flow;; (*) echo consent;; esac)" "${3:-answered}" "$QLAPSE" > "$1"
}
question_file "$QL"
field() { python3 -c 'import json,sys; d=json.loads(sys.stdin.read() or "{}"); v=d.get(sys.argv[1], "<missing>"); print(v)' "$1"; }

new_scenario() { # name [workflow-file-content-on-main] → sets S (scenario dir), C (clone), SHA
  S="$WORK/$1"; mkdir -p "$S/gh" "$S/o"; C="$S/clone"
  git_fixture_init "$S/o/r.git" -b main --bare
  git_fixture_init "$C" -b main
  git -C "$C" remote add origin "$S/o/r.git"
  echo base > "$C/f.txt"; git -C "$C" add f.txt
  if [ -n "${2:-}" ]; then mkdir -p "$C/.github/workflows"; printf '%s\n' "$2" > "$C/.github/workflows/w.yml"; git -C "$C" add .github; fi
  git -C "$C" commit -q -m "base"
  git -C "$C" push -q origin main
  echo "me" > "$S/gh/login"
  export FAKE_REMOTE="$S/o/r.git"
}

work_commit() { # message (on the current branch)
  echo "$RANDOM" >> "$C/f.txt"; git -C "$C" commit -q -am "$1"; SHA=$(git -C "$C" rev-parse HEAD)
}

verify_comment() { # login head base verdict-line [rows] [heading] → append to comments.json
  # body_html is what GitHub renders for that body (the gate reads only the HTML).
  # rows: "Class:Finding;Class:Finding" — findings table rows.
  python3 - "$S/gh/comments.json" "$1" "$2" "$3" "$4" "${5:-}" "${6:-## Verify: #7 — round 1}" <<'EOF'
import json, re, sys, html
path, login, head, base, verdict, rows, heading = sys.argv[1:8]
reviewed = f"{base}..{head}" if base != "-" else head
pairs = [r.split(":", 1) for r in rows.split(";") if r]
import os
sev = os.environ.get("SEV", "LOW")                      # #595: findings above LOW
cover = os.environ.get("COVER", "1 / 1")
revs = os.environ.get("REVIEWERS", "6 / 6")             # empty: no reviewers line at all
rnd = os.environ.get("ROUND_CHECK", "Round check: cross-model completed; severity 0 / 0 covered")   # #632, #537; empty: no such line
rev_md = (f"{revs} reviewers completed\n\n" if revs else "") + (f"{rnd}\n\n" if rnd else "")
rev_html = (f"<p>{revs} reviewers completed</p>\n" if revs else "") + (f"<p>{rnd}</p>\n" if rnd else "")
md_rows = "".join(f"| {i} | {sev} | {f} | codex | {c} |\n" for i, (c, f) in enumerate(pairs, 1))
body = (f"{heading}\n\n{rev_md}### Aggregate\n{verdict}\n\n**Reviewed**: `{reviewed}`\n\n### 要求覆蓋率\n{cover} requirements addressed\n\n"
        "### Findings（合併後）\n| # | Severity | Finding | Source | Action |\n|---|---|---|---|---|\n" + md_rows)
strong = lambda t: re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", html.escape(t, quote=False))
html_rows = "".join(f"<tr><td>{i}</td><td>{sev}</td><td>{html.escape(f)}</td><td>codex</td><td>{c}</td></tr>\n"
                    for i, (c, f) in enumerate(pairs, 1))
body_html = (f"<h2>{html.escape(heading.lstrip('# '))}</h2>\n{rev_html}<h3>Aggregate</h3>\n<p>{strong(verdict)}</p>\n"
             f"<p><strong>Reviewed</strong>: <code>{reviewed}</code></p>\n<h3>要求覆蓋率</h3>\n<p>{cover} requirements addressed</p>\n"
             "<h3>Findings（合併後）</h3>\n"
             "<markdown-accessiblity-table><table><thead><tr><th>#</th><th>Severity</th><th>Finding</th><th>Source</th>"
             f"<th>Action</th></tr></thead><tbody>\n{html_rows}</tbody></table></markdown-accessiblity-table>\n")
import os
FXD = os.environ["FX"]
diag = open(f"{FXD}/diag-simple.md").read()
diag_html = open(f"{FXD}/diag-simple.html").read()
try:
    cs = json.load(open(path))
except Exception:
    cs = [{"id": 1, "html_url": "u1", "user": {"login": "me"}, "author_association": "OWNER",
           "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z", "body": diag, "body_html": diag_html}]
import time
# #630: a day ahead, so the report counts for the run however long the machine takes to reach `init` (the gate reads
# only reports at or after the run's start; at "+ 5 s" a loaded machine got there too late and the run stopped at guardrail 1).
t = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 86400))
cs.append({"id": len(cs) + 1, "node_id": f"IC_{len(cs) + 1}", "html_url": f"https://example.test/c{len(cs)+1}",
           "user": {"login": login, "type": "User"}, "author_association": "MEMBER", "created_at": t, "updated_at": t,
           "body": body, "body_html": body_html})
json.dump(cs, open(path, "w"))
EOF
}
PASS_LINE="**PASS** — 0 blocking, 0 follow-up"
MAC_CHECK='{"platforms": ["linux", {"name": "macos", "check": "swift-macos"}]}'; BOTH='{"platforms": ["linux", "macos"]}'   # #919
HERE_ONE=$(python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import platformname; print(platformname.here())' "$HERE/../../lib")   # the platform of this machine, and one it is not
TWO="{\"platforms\": [\"$HERE_ONE\", \"windows\"]}"
SEATLESS="without the cross-model seat (its quota was used up)"   # #890: how a decision, and a report, name that one gap
ONLY_GAP="codex: cross-model pass incomplete — its quota is used up"
SEAT_WAY="a person may decide to merge without that seat, and the close stage then merges (references/close-stage-rerun.md, #890)"
SINCE_DIAGNOSIS="on 2026-01-02, after the earliest Diagnosis still on the issue was posted (2026-01-01)"   # #350: when a comment was deleted
LEFT="**FAIL** — 0 blocking, 1 in-scope fix"   # #607: a PASS with an incomplete coverage line is unparseable to the gate
base_of() { git -C "$C" merge-base origin/main "$1"; }

pr_fixture() { # head-sha [title]
  printf '[{"number": 9, "headRefName": "idd/7-x", "baseRefName": "main", "headRefOid": "%s", "title": "%s", "url": "https://example.test/pr/9", "isCrossRepository": false}]' \
    "$1" "${2:-feat: thing (#7)}" > "$S/gh/prs.json"
  echo '{"state": "MERGED", "mergeCommit": {"oid": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}' > "$S/gh/after-merge-1.json"
  echo '[]' > "$S/gh/refs.json"
  printf '[{"oid": "%s", "messageHeadline": "feat: thing (#7)", "messageBody": "Refs #7"}]' "$1" > "$S/gh/commits.json"
  echo '[{"name": "test", "bucket": "pass", "event": "pull_request"}]' > "$S/gh/checks-1.json"
}

init_state() { # path [requested-path] [review] [in-chain] [interaction] [stop-mode] [merged-branch]
  local path="$1" req="${2:-$1}" review="${3:-no}" chain="${4:-no}" inter="${5:-unattended}" stop="${6:-none}" mb="${7:-delete}"
  local branch=main; [ "$path" = PR ] && branch="idd/7-x"
  python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path "$path" --requested-path "$req" \
    --interaction "$inter" --branch "$branch" --default main --review "$review" --in-chain "$chain" --stop "$stop" \
    --merged-branch "$mb" --rest-root none --rest-token none >/dev/null
}

run_stage() { # → OUT, RC. Phase 4 always judges the round before the close stage (#595): run the gate first,
  # unless the test is about a report Phase 4 never judged (NO_PREGATE=1).
  if [ -z "${NO_PREGATE:-}" ] && [ -n "${SHA:-}" ]; then
    IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")" >/dev/null 2>&1
  fi
  OUT=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" run --cwd "$C" --repo $REPO --issue $N --ci-timeout "${CI_TIMEOUT:-0.5}" --ci-grace 0 2>"$S/err"); RC=$?
}

calls_with() { [ -f "$S/gh/calls.log" ] || { echo 0; return; }; grep -c -- "$1" "$S/gh/calls.log"; }
merged_calls() { calls_with '"merge", "9", "--repo", "o/r", "--squash"'; }

pr_scenario() { # name [workflow-on-main] → a PR-mode scenario ready to merge
  new_scenario "$1" "${2:-}"
  git -C "$C" checkout -q -b idd/7-x; work_commit "feat: thing (#7)"
  pr_fixture "$SHA"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; init_state PR
}

unconfirmed_case() { # name expected-reason-substring: a merge that may have happened, not confirmed (#478 fix round 14)
  assert_eq "$1: merge-unconfirmed" "merge-unconfirmed" "$(printf '%s' "$OUT" | field status)"
  assert_exit "$1: exit" 3 "$RC"
  assert_grep "$1: reason" "$2" "$(printf '%s' "$OUT" | field reason)"
  assert_eq "$1: no merge call" "0" "$(merged_calls)"
}
stop_case() { # name expected-reason-substring
  assert_eq "$1: stopped" "stopped" "$(printf '%s' "$OUT" | field status)"
  assert_exit "$1: exit" 3 "$RC"
  assert_grep "$1: reason" "$2" "$(printf '%s' "$OUT" | field reason)"
  assert_eq "$1: no merge call" "0" "$(merged_calls)"
}

merged_status() { assert_eq "$1: merged" "merged" "$(printf '%s' "$OUT" | field status)"; }

echo "close-stage: PR mode"
pr_scenario happy; run_stage
assert_eq "clean run: merged" "merged" "$(printf '%s' "$OUT" | field status)"
assert_exit "clean run: exit" 0 "$RC"
assert_output_grep "merge is a squash pinned to the verified head" "\"--match-head-commit\", \"$SHA\"" "$S/gh/calls.log"
assert_output_grep "squash subject is the PR title plus the PR number" '"--subject", "feat: thing (#7) (#9)"' "$S/gh/calls.log"
assert_output_grep "squash body references the issue with Refs" 'Refs #7' "$S/gh/calls.log"
assert_eq "result names the merge commit" "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" "$(printf '%s' "$OUT" | field merge_sha)"
assert_grep "result records when it finished" "T" "$(printf '%s' "$OUT" | field done_at)"
assert_file_exists "result is written to the state dir" "$C/.claude/.idd/state/idd-all-result-7.json"
assert_eq "clean run: no Proposed Corrections counted" "0" "$(printf '%s' "$OUT" | field proposed_corrections)"
assert_eq "clean run: no LOW in-scope finding left" "0" "$(printf '%s' "$OUT" | field low_in_scope)"
assert_eq "clean run: the CI gate ran on the verified commit, in the clone" "1" "$(calls_with "\"ci-gate\", \"run\", \"--commit\", \"$SHA\", \"--cwd\"")"
after_checks() { # pattern — calls matching pattern made after the last `gh pr checks` call
  awk -v pat="$1" '/"pr", "checks"/{n=0; seen=1; next} seen && index($0, pat){n++} END{print n+0}' "$S/gh/calls.log"
}
assert_eq "the report is read again after the CI wait" "yes" "$([ "$(after_checks '"--jq", "[.[] | {id, node_id, html_url')" -ge 1 ] && echo yes)"
assert_eq "the default branch is fetched again after the CI wait" "1" "$(after_checks 'mergeQueue')"
assert_eq "the PR's reviews and comments are read after the CI wait" "1" "$(after_checks 'pullRequest(number')"

# spec-example: idd-pr-hitl-modes / the caller's git location variables
other_repo() { git_fixture_init "$S/other" -b main; git -C "$S/other" commit -q --allow-empty -m other; OTHER=$(git -C "$S/other" rev-parse HEAD); }   # #675
pr_scenario git-location; other_repo
export GIT_DIR="$S/other/.git" GIT_WORK_TREE="$S/other" GIT_COMMON_DIR="$S/other/.git" GIT_INDEX_FILE="$S/other/.git/index" GIT_OBJECT_DIRECTORY="$S/other/.git/objects"
OUT=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" >/dev/null 2>&1
  IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" run --cwd "$C" --repo $REPO --issue $N --ci-timeout 0.5 --ci-grace 0 2>"$S/err")
DB=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" delete-branch --cwd "$C" --repo $REPO --issue $N 2>>"$S/err")
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY
merged_status "GIT_DIR and the like of another repository (#675): the stage works on --cwd"
assert_eq "GIT_DIR of another repository: delete-branch deletes the branch of --cwd" "deleted" "$(printf '%s' "$DB" | field local)"
assert_eq "GIT_DIR of another repository: that repository is as it was" "$OTHER main" "$(git -C "$S/other" rev-parse HEAD) $(git -C "$S/other" branch --show-current)"
pr_scenario review; init_state PR PR yes no; run_stage; stop_case "--review" "--review"
pr_scenario chain; init_state PR PR no yes; run_stage; stop_case "--in-chain" "--in-chain"
pr_scenario degraded; init_state direct-commit PR; run_stage; stop_case "a run that is not on the path that was asked for" "the PR path was asked for"
# #918: the questions of the run. Only an answered question about the issue lets the run merge by itself
# spectra-scenario: run-questions / An unreadable question list prevents the merge
with_list() { QL="$S/questions.json"; question_file "$QL" "$@"; init_state PR; }
pr_scenario questions-open; with_list ambiguity open; run_stage; stop_case "a question about the issue without an answer" "has no answer: what is slow"
pr_scenario questions-defaulted; with_list layer-v defaulted; run_stage; stop_case "...also after its default was taken" "question q1 (layer-v)"
pr_scenario questions-redo; with_list plan-approval redo; run_stage; stop_case "an answer the work does not follow yet" "does not follow the answer"
pr_scenario questions-flow; with_list plan-approval defaulted; run_stage; merged_status "a plan nobody approved"
pr_scenario questions-consent; with_list ci-command defaulted; run_stage; merged_status "a consent nobody gave (its action was not done)"
pr_scenario questions-other-issue; with_list ambiguity open 8; run_stage; merged_status "a question about another issue"
pr_scenario questions-gone; with_list; rm "$QL"; run_stage; stop_case "a question list that is gone" "is gone"
pr_scenario questions-broken; with_list; printf '{' > "$QL"; run_stage; stop_case "a question list that cannot be read" "not readable JSON"
pr_scenario questions-replaced; with_list; QRUN=r2 question_file "$QL"; run_stage; stop_case "the list of another run" "another run"
pr_scenario questions-unavailable; QL=unavailable; init_state PR; run_stage; stop_case "a run whose list could not be made" "no question list"
pr_scenario questions-ended; QL="$S/q"; QEND='"2026-01-01T00:00:00Z"' question_file "$QL"; init_state PR; run_stage; stop_case "a list that had ended when the run began" "no question list"
pr_scenario questions-foreign; QL="$S/q"; question_file "$QL"; CLAUDE_CODE_SESSION_ID=other init_state PR; run_stage; stop_case "the list of another session" "no question list"
pr_scenario questions-stale; QL="$S/q"; question_file "$QL"; sed -i.bak -E 's/"updated_at":"[^"]*"/"updated_at":"2026-01-01T00:00:00Z"/' "$QL"; init_state PR; run_stage; stop_case "a list nobody wrote to for a day" "no question list"
pr_scenario questions-old-record; python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); del d["questions"]; json.dump(d, open(p, "w"))' "$C/.claude/.idd/state/idd-all-run-7.json"; run_stage; stop_case "a run an earlier version recorded" "run /idd-all #7 again"; stop_case "… and what is missing" "no question list"
pr_scenario questions-late; with_list; question_file "$S/late" ambiguity redo; printf 'cp "%s" "%s"\n' "$S/late" "$QL" > "$S/gh/on-checks.sh"; run_stage; stop_case "an answer that came while CI ran" "does not follow the answer"
# a list begun after the run was recorded: this session's, or the one of a session that took the run over
later_list() { export IDD_RUNS_DIR="$S/runs"; mkdir -p "$IDD_RUNS_DIR"; QLAPSE="$(date -u +%Y-%m-%dT%H:%M:%SZ)" question_file "$IDD_RUNS_DIR/$1.0123456789abcdef.json" "${@:2}"; }
pr_scenario questions-later; with_list; later_list s ambiguity defaulted; run_stage; stop_case "a list begun again, with a question nobody answered" "in a later question list of this session has no answer"
pr_scenario questions-taken-over; with_list; later_list s2 plan-approval redo; run_stage; stop_case "another session took the run over, and the work does not follow an answer" "in a later question list of another session was answered"
pr_scenario questions-later-other; with_list; later_list s2 ambiguity open 8; run_stage; merged_status "a later list about another issue"
pr_scenario questions-later-broken; with_list; later_list s2; printf '{' > "$IDD_RUNS_DIR/s2.0123456789abcdef.json"; run_stage; stop_case "a later list that cannot be read" "not readable JSON (s2."
pr_scenario questions-none; QL=none; init_state PR; assert_exit "init: --questions none without --in-chain yes" 64 $?
init_state PR PR no yes; assert_exit "init: ...with it" 0 $?
QL=relative; init_state PR; assert_exit "init: a path that is not absolute" 64 $?
# spec-example: idd-pr-hitl-modes / when the close stage meets the repository setting (#460)
# merge_setting <text> [branch] → .claude/.idd/repo.json with that text in one commit: on origin's default branch, or on the branch checked out in the clone
merge_setting() {
  local d="$S/setting"; rm -rf "$d"; git clone -q "$S/o/r.git" "$d"; mkdir -p "$d/.claude/.idd"; printf '%s' "$1" > "$d/.claude/.idd/repo.json"
  git -C "$d" add -f .claude/.idd/repo.json; git -C "$d" commit -q -m "setting"; git -C "$d" push -q origin main
}
set_first() { # text [path] → with that setting on origin's default branch before the work of the run began: a scenario of that path, ready to merge or to push
  merge_setting "$1"; git -C "$C" pull -q origin main; [ "${2:-PR}" != PR ] || git -C "$C" checkout -q -b idd/7-x
  work_commit "feat: thing (#7)"; pr_fixture "$SHA"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; init_state "${2:-PR}"
}
new_scenario setting-hold; set_first '{"auto_merge": false}'; run_stage; stop_case "the repository leaves merges to a person" "repository setting — auto_merge is false in .claude/.idd/repo.json on origin/main"
assert_eq "the repository leaves merges to a person: CI is not run for it" "0" "$(calls_with '"ci-gate", "run"')"
new_scenario setting-bad; set_first '{"auto_merge": "no"}'; run_stage; stop_case "a setting that cannot be used" "cannot be used: auto_merge is not true or false"
new_scenario setting-true; merge_setting '{"auto_merge": true}'; git -C "$C" pull -q origin main; git -C "$C" checkout -q -b idd/7-x
mkdir -p "$C/.claude/.idd"; printf '{"auto_merge": false}' > "$C/.claude/.idd/repo.json"; git -C "$C" add -f .claude/.idd/repo.json; work_commit "feat: thing (#7)"
pr_fixture "$SHA"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; init_state PR; run_stage; merged_status "what the branch of the run itself writes into the file does not count"
pr_scenario setting-during-ci; printf '%s\n' ". '$S/hook.sh'" > "$S/gh/on-ci-gate.sh"
{ printf 'S=%q\n' "$S"; declare -f merge_setting; echo "merge_setting '{\"auto_merge\": false}'"; } > "$S/hook.sh"; run_stage; stop_case "set while CI ran" "the branch is behind main"
pr_scenario setting-last; printf '%s\n' ". '$S/hook.sh'" > "$S/gh/on-people.sh"
{ printf 'S=%q\n' "$S"; declare -f merge_setting; echo "merge_setting '{\"auto_merge\": false}'"; } > "$S/hook.sh"; run_stage; stop_case "set after the default branch was read for the last time but one" "repository setting — auto_merge is false"
# a failed verify is the reason the person has to hear: the setting is no reason of its own then
setting_failed() { # label path → the setting is there, and the newest verify report says FAIL
  set_first '{"auto_merge": false}' "$2"; rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 1 blocking" "Blocking:a broken thing"; run_stage
  stop_case "$1" "guardrail 1 (verify gate)"; refute_grep "$1: the setting does not hide it" "repository setting" "$(printf '%s' "$OUT" | field reason)"
}
new_scenario setting-failed; setting_failed "the setting and a failed verify" PR
# spec-example: local-ci-gate / when a commit has passed on a platform (#919)
platform_record() { # platform (none: no such line) result [login] [commit] [association] → a record of the CI gate on the issue, the newest comment there
  python3 - "$S/gh/comments.json" "$1" "$2" "${3:-me}" "${4:-$SHA}" "${5:-MEMBER}" <<'EOF'
import json, sys
path, platform, result, login, sha, assoc = sys.argv[1:7]
cs = json.load(open(path)); t = "2026-01-01T00:00:00Z"   # before the run began: another account's comment stops none that began later
body = f"## Local CI: {result}\n\n- **Commit**: `{sha}`\n" + (f"- **Platform**: {platform}\n" if platform != "none" else "") + "- **Exit code**: 0\n"
cs.insert(-1, {"id": 200 + len(cs), "html_url": f"https://example.test/r{len(cs)}", "user": {"login": login, "type": "User"}, "author_association": assoc,
               "created_at": t, "updated_at": t, "body": body, "body_html": "<h2>Local CI</h2>"})
json.dump(cs, open(path, "w"))
EOF
}
platform_case() { # text → the scenario is ready to merge, with that setting and a pass of the CI gate recorded for linux
  set_first "$1"; ci_gate 0; platform_record linux pass
}
waits_for() { # label platform why
  stop_case "$1" "guardrail 2 (platforms) — waiting for $2"; assert_grep "$1: why" "$3" "$(printf '%s' "$OUT" | field reason)"
  assert_eq "$1: the stage can run again" "anytime ['$2']" "$(printf '%s' "$OUT" | field rerun) $(printf '%s' "$OUT" | field platforms_waiting)"
}
new_scenario platform-missing; platform_case "$BOTH"; run_stage; waits_for "no record for macos" macos "no CI record of this commit for it is on the issue"
platform_record macos pass; run_stage; merged_case "the record for macos came, and the stage runs again"
new_scenario platform-old; platform_case "$BOTH"; platform_record macos pass me "$(git -C "$C" rev-parse main)"; run_stage; waits_for "the record for macos is of another commit" macos "no CI record of this commit"
new_scenario platform-unnamed; platform_case "$BOTH"; platform_record none pass; run_stage; waits_for "a record that names no platform" macos "no CI record of this commit"
new_scenario platform-stranger; platform_case "$BOTH"; platform_record macos pass stranger "$SHA" NONE; platform_record macos pass reader "$SHA" COLLABORATOR
echo '{"permission":"read","role_name":"read"}' > "$S/gh/perm-reader.json"; platform_text
assert_output_grep "records by accounts that cannot write count for nothing" "- macos: no pass yet; no CI record of this commit for it is on the issue" "$S/text"
run_stage; stop_case "records by accounts that cannot write: the stage stops for the accounts" "who has no write access"
new_scenario platform-writer; platform_case "$BOTH"; platform_record macos pass writer; echo '{"permission":"write","role_name":"write"}' > "$S/gh/perm-writer.json"
run_stage; merged_case "a record by another account that can write"
new_scenario platform-failed; platform_case "$BOTH"; platform_record macos pass; platform_record macos fail; platform_record linux pass; run_stage
stop_case "the newest record for macos says fail" "guardrail 2 (platforms) — macos did not pass on commit"
new_scenario platform-check; platform_case "$MAC_CHECK"; checks 1 0 swift-macos:pass:52; run_stage; merged_case "the check named for macos is green"
new_scenario platform-check-other; platform_case "$MAC_CHECK"; checks 1 0 suites:pass:52; run_stage; waits_for "only another check is green" macos 'the check `swift-macos` has not run on this commit'
new_scenario platform-check-idle; platform_case "$MAC_CHECK"; job_answer not-acquired swift-macos 52; checks 1 1 swift-macos:cancel:52; run_stage; waits_for "the check named for macos never started" macos "ended with cancelled"
new_scenario platform-check-runs; platform_case "$MAC_CHECK"; checks 1 8 swift-macos:pending:52; run_stage; waits_for "the check named for macos is still running when the time is up" macos "has not ended"
new_scenario platform-check-comes; platform_case "$MAC_CHECK"; checks 1 0 swift-macos:pass:52   # the third look at it finds it ended
cat > "$S/gh/check-runs.py" <<'EOF'
seen = os.path.join(d, "looks"); k = int(read("looks", "0")) + 1; open(seen, "w").write(str(k))
if k < 3:
    pages[0]["check_runs"][0].update(status="in_progress", conclusion=None)
EOF
CI_TIMEOUT=60 run_stage; merged_case "the check named for macos ends while the stage waits for it"
new_scenario platform-check-needs; platform_case "$MAC_CHECK"; checks 1 0 swift-macos:pass:52   # a job behind `needs:`: until the third look only the job before it is there
cat > "$S/gh/check-runs.py" <<'EOF'
seen = os.path.join(d, "looks"); k = int(read("looks", "0")) + 1; open(seen, "w").write(str(k))
if k < 3:
    pages[0]["check_runs"][0].update(name="build", status="in_progress", conclusion=None)
EOF
CI_TIMEOUT=60 run_stage; merged_case "the check named for macos begins only after another one has ended"
new_scenario platform-check-red; platform_case "$MAC_CHECK"; platform_record macos pass; checks 1 1 swift-macos:fail:52; job_answer ran-and-failed swift-macos 52; run_stage
stop_case "the named check failed, and a record says pass" "guardrail 2 (platforms) — macos did not pass on commit"; assert_grep "the named check failed, and a record says pass: which one" 'the check `swift-macos` ended with failure' "$(printf '%s' "$OUT" | field reason)"
new_scenario platform-check-red-idle; platform_case "$MAC_CHECK"; platform_record macos pass; checks 1 1 swift-macos:fail:52; job_answer not-acquired swift-macos 52 failure "$BILLING"; run_stage
merged_case "a record says pass, and the named check never started (#888)"
new_scenario platform-check-skipped; platform_case "$MAC_CHECK"; checks 1 0 swift-macos:skipping:52; run_stage; waits_for "the check named for macos was skipped" macos "ended with skipped"
new_scenario platform-pr; set_first '{}'; git -C "$C" checkout -q main; merge_setting "$BOTH"; git -C "$C" pull -q origin main; git -C "$C" checkout -q -B idd/7-x
mkdir -p "$C/.claude/.idd"; printf '{"platforms": ["linux"]}' > "$C/.claude/.idd/repo.json"; git -C "$C" add -f .claude/.idd/repo.json; work_commit "feat: thing (#7)"
pr_fixture "$SHA"; rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; init_state PR; ci_gate 0; platform_record linux pass; run_stage; waits_for "the pull request itself takes macos off the list" macos "no CI record of this commit"
new_scenario platform-last; platform_case '{"platforms": ["linux"]}'; printf '%s\n' ". '$S/hook.sh'" > "$S/gh/on-people.sh"
{ printf 'S=%q\n' "$S"; declare -f merge_setting; echo "merge_setting '{\"platforms\": [\"macos\"]}'"; } > "$S/hook.sh"; run_stage; stop_case "the list changed right before the merge" "the platforms the repository asks for changed while the close stage ran"
new_scenario platform-unread; platform_case "$MAC_CHECK"; echo 1 > "$S/gh/check-runs.rc"; run_stage; stop_case "the checks cannot be read" "guardrail 2 (platforms) — could not read the checks of"
assert_eq "the checks cannot be read: the stage can run again" anytime "$(printf '%s' "$OUT" | field rerun)"
direct_init() { python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path "${1:-direct-commit}" --requested-path "${1:-direct-commit}" --interaction unattended --branch "${2:-main}" --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none; }
new_scenario platform-direct; set_first "$TWO" direct-commit; ci_gate 0; platform_record "$HERE_ONE" pass; BASE=$(git -C "$S/o/r.git" rev-parse main)
assert_grep "direct: init says before the work that this path cannot finish" "→ Platforms: this run cannot finish on the direct-commit path: its commits have to pass on windows first" "$(direct_init)"
run_stage; stop_case "direct: no record for the other platform" "guardrail 2 (platforms) — waiting for windows"
assert_grep "direct: it asks for a pull request" "this path cannot finish: a pull request is needed (/idd-all #7 --pr)" "$(printf '%s' "$OUT" | field reason)"
refute_grep "direct: and sends nobody to another machine" "On such a machine" "$(printf '%s' "$OUT" | field reason)"
assert_eq "direct: running the stage again does not help" "<missing> ['windows']" "$(printf '%s' "$OUT" | field rerun) $(printf '%s' "$OUT" | field platforms_waiting)"
assert_eq "direct: nothing was pushed" "$BASE" "$(git -C "$S/o/r.git" rev-parse main)"
new_scenario platform-direct-here; set_first "{\"platforms\": [\"$HERE_ONE\"]}" direct-commit; ci_gate 0; refute_grep "direct, only this platform: init does not send the run away" "cannot finish" "$(direct_init)"
run_stage; waits_for "direct: the record of this machine is missing" "$HERE_ONE" "its record is not on the issue: post it"
new_scenario platform-unposted; set_first "$TWO"; ci_gate 0; platform_record windows pass; run_stage; waits_for "the record of this machine was not posted" "$HERE_ONE" "The CI gate passed on this machine ($HERE_ONE), but its record is not on the issue: post it"
refute_grep "the record of this machine was not posted: no other machine is asked for" "such a machine" "$(printf '%s' "$OUT" | field reason)"
new_scenario platform-text; platform_case "$MAC_CHECK"; checks 1 0 suites:pass:52
platform_text() { IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$HERE/../../platform-evidence.py" --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --default main > "$S/text" 2>&1; RC=$?; }
platform_text; assert_exit "text of the pull request: written" 0 "$RC"
assert_output_grep "text of the pull request: linux passed, with the record" "- linux: passed; its CI record on the issue says pass ([record](https://example.test/r" "$S/text"
assert_output_grep "text of the pull request: macos is missing, and what to do" "- macos: no pass yet; the check \`swift-macos\` has not run on this commit. The check \`swift-macos\` decides, or on a machine with macos that has \`ci.command\` set, run \`/idd-all #7\`" "$S/text"
assert_eq "text of the pull request: a later rest run does not read it as left to a person" "" "$(python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import openpr; print(openpr.waits(open(sys.argv[2]).read()))' "$HERE/../../lib" "$S/text")"
# spec-example: local-ci-gate / the line about the local CI gate (#919)
new_scenario platform-text-cloud; platform_case "$MAC_CHECK"; rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; echo 3 > "$S/gh/ci-gate-status.rc"; CLAUDE_CODE_REMOTE=true platform_text
assert_output_grep "a list, and a cloud session without a command: the platform is missing" "- linux: no pass yet" "$S/text"
assert_output_grep "a list, and a cloud session without a command: and why" "Local CI: not run in this cloud session, where \`ci.command\` is not set; the remote CI decides" "$S/text"
text_is() { assert_eq "$1" "0|Local CI of commit \`$SHA\`: $2" "$RC|$(cat "$S/text")"; }
pr_scenario platform-none; platform_text; text_is "no list, no result" "no result was found"
echo 3 > "$S/gh/ci-gate-status.rc"; CLAUDE_CODE_REMOTE=true platform_text; text_is "no list, a cloud session without a command" "not run in this cloud session, where \`ci.command\` is not set; the remote CI decides"
assert_eq "no list: a later rest run does not read the line as left to a person" "" "$(python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import openpr; print(openpr.waits(open(sys.argv[2]).read()))' "$HERE/../../lib" "$S/text")"
echo 10 > "$S/gh/ci-gate-status.rc"; platform_text; text_is "no list, ci.mode is remote" "not run here, because \`ci.mode\` is \`remote\`; the remote CI decides"
printf '{"commit": "%s", "platform": "linux", "result": "pass"}' "$SHA" > "$C/.claude/.idd/state/idd-ci-gate-$SHA.json"; platform_text; text_is "no list, the record was not posted" "passed on linux (no record of it on the issue was found)"
platform_record macos pass; platform_text
assert_grep "no list, a record: the platform and the record" "Local CI of commit \`$SHA\`: passed on macos ([record](https://example.test/r" "$(cat "$S/text")"
pr_scenario platform-init; merge_setting "$BOTH"
assert_grep "init says which platforms a merge waits for" "→ Platforms: a run merges a commit only after it passed on linux and macos" "$(direct_init PR idd/7-x)"
refute_grep "init: a pull request can wait for another machine" "cannot finish" "$(python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch idd/7-x --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none)"
pr_scenario setting-init; merge_setting '{"auto_merge": false}'
python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch idd/7-x --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none > "$S/init.out" 2>&1
assert_exit "init with the setting: the run is recorded" 0 "$?"
assert_output_grep "init prints what the repository says before the work starts" "→ Repository setting: auto_merge is false in .claude/.idd/repo.json on origin/main — a run stops at verified here" "$S/init.out"
git -C "$C" remote set-url origin "$S/gone.git"
python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch idd/7-x --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none > "$S/init.out" 2>&1
assert_exit "init where origin cannot be read: the run is recorded all the same" 0 "$?"
assert_output_grep "init where origin cannot be read: it says so" "→ Repository setting: .claude/.idd/repo.json on origin/main cannot be read" "$S/init.out"
pr_scenario nostate; rm -f "$C/.claude/.idd/state/idd-all-run-7.json"; run_stage; stop_case "no run state" "no run state"
pr_scenario stale; python3 - "$C/.claude/.idd/state/idd-all-run-7.json" <<'EOF'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d["created_at"] = "2020-01-01T00:00:00Z"; json.dump(d, open(p, "w"))
EOF
run_stage; stop_case "a run state from an earlier run" "older than 7 days"
pr_scenario stale-result; echo '{"status":"merged","pr":9,"merge_sha":"bbbb"}' > "$C/.claude/.idd/state/idd-all-result-7.json"
init_state PR PR yes no; run_stage
assert_eq "an earlier result file is not reused" "stopped" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["status"])' "$C/.claude/.idd/state/idd-all-result-7.json")"
pr_scenario forged; rm "$S/gh/comments.json"; verify_comment someone-else "$SHA" "$(base_of "$SHA")" "$PASS_LINE"
echo '{"permission":"read","role_name":"read"}' > "$S/gh/perm-someone-else.json"; run_stage
stop_case "a report by another account" "after the run started"
pr_scenario teammate-fail; verify_comment teammate "$SHA" "$(base_of "$SHA")" "**FAIL** — 1 blocking"; run_stage
stop_case "a newer FAIL by a teammate with write access" "teammate commented"
pr_scenario pointer; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE" "" "## Verify (via PR #9)"; run_stage
stop_case "the newest verify comment is a PR-mode pointer (r4 #22)" "not a '## Verify: #7' report"
# #790: an HTML comment in front of the heading is not the first line a person sees.
reword_report() { python3 - "$S/gh/comments.json" "$1" "${2:-last}" <<'EOF'
import json, sys
path, how, which = sys.argv[1:4]
cs = json.load(open(path)); c = cs[-1]
first, rest = c["body"].split("\n", 1)
c["body"] = {"marker": "<!-- idd:comment type=verify -->\n" + first + "\n" + rest,
             "two": "<!-- a -->\n\n<!-- b -->\n" + first + "\n" + rest,
             "preamble": "Round 2 of verify.\n\n" + first + "\n" + rest,
             "emoji": first.replace("## Verify", "## 🔍 Verify") + "\n" + rest,
             "fenced": "The template:\n\n```\n" + first + "\n```\n"}[how]
json.dump(cs, open(path, "w"))
EOF
}
# spec-example: idd-pr-hitl-modes / which comment is the verify report by its opening lines
pr_scenario report-marker; reword_report marker; run_stage; merged_status "a report that opens with the idd:comment marker (#790)"
pr_scenario report-two-markers; reword_report two; run_stage; merged_status "a report that opens with two HTML comments (#790)"
pr_scenario report-preamble; reword_report preamble; run_stage; stop_case "a report with text before its heading (#790)" "does not open with '## Verify: #7'"
pr_scenario report-newer-preamble; verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 1 blocking" "Blocking:x"; reword_report preamble; run_stage
stop_case "a newer FAIL with text before its heading is not skipped (#481 r7 27)" "does not open with '## Verify: #7'"
pr_scenario report-newer-marker; verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 1 blocking" "Blocking:x"; reword_report marker; run_stage
stop_case "a newer FAIL behind a marker is the one judged (#481 r7 31)" "the verdict is FAIL"
pr_scenario report-newer-emoji; verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 1 blocking" "Blocking:x"; reword_report emoji; run_stage
stop_case "a newer FAIL with an emoji in its heading is not skipped" "not a '## Verify: #7' report"
pr_scenario report-fenced; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; reword_report fenced; run_stage; merged_status "a later comment that shows the heading in a code fence (#790)"
pr_scenario rejected; rm "$S/gh/comments.json"
verify_comment me "$SHA" "$(base_of "$SHA")" "**PASS** — 0 blocking, 0 in-scope fix, 0 follow-up, 1 rejected" "Rejected:claims X"; run_stage
stop_case "a report with a Rejected finding (r4 #7)" "Rejected"
pr_scenario old-report; python3 - "$S/gh/comments.json" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1])); cs[-1]["created_at"] = "2026-01-01T00:00:00Z"; json.dump(cs, open(sys.argv[1], "w"))
EOF
run_stage; stop_case "a clean report from before this run" "since"
pr_scenario othersha; rm "$S/gh/comments.json"; verify_comment me "1111111111111111111111111111111111111111" "$(base_of "$SHA")" "$PASS_LINE"; run_stage
stop_case "a report on another commit" "Reviewed"
pr_scenario otherbase; rm "$S/gh/comments.json"; verify_comment me "$SHA" "2222222222222222222222222222222222222222" "$PASS_LINE"; run_stage
stop_case "a report on a shorter range than the PR" "range"
pr_scenario nobase; rm "$S/gh/comments.json"; verify_comment me "$SHA" "-" "$PASS_LINE"; run_stage
stop_case "a report naming only the tip commit" "range"
pr_scenario failverdict; rm "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 1 blocking"; run_stage
stop_case "a FAIL report" "guardrail 1"
pr_scenario cifail; echo '[{"name": "test", "bucket": "fail", "event": "pull_request"}]' > "$S/gh/checks-1.json"; run_stage
stop_case "a failed check" "failed: test"
pr_scenario cipending; echo '[{"name": "test", "bucket": "pending", "event": "pull_request"}]' > "$S/gh/checks-1.json"; echo 8 > "$S/gh/checks.rc"
echo '[{"name": "test", "bucket": "pass", "event": "pull_request"}]' > "$S/gh/checks-2.json"
CI_TIMEOUT=60 run_stage   # #602: 0.5 s was shorter than one fake gh call under load; the wait never sleeps (IDD_SLEEP=0)
assert_eq "a pending check that then passes: merged" "merged" "$(printf '%s' "$OUT" | field status)"
pr_scenario nochecks; rm "$S/gh/checks-1.json"; run_stage
assert_eq "no checks and no pull_request workflow: merged" "merged" "$(printf '%s' "$OUT" | field status)"
wf_scenario() { # name → PR scenario whose default branch has a workflow on every pull_request
  pr_scenario "$1" $'on:\n  pull_request:\n'
}
wf_scenario nochecks-wf; rm "$S/gh/checks-1.json"; run_stage
stop_case "no checks yet although a workflow runs on every pull_request" "guardrail 2"
wf_scenario early-external; echo '[{"name": "cla", "bucket": "pass", "event": ""}]' > "$S/gh/checks-1.json"; run_stage
stop_case "only an external status, the pull_request workflow never reports" "no pull_request check"
wf_scenario late-pr-check; echo '[{"name": "cla", "bucket": "pass", "event": ""}]' > "$S/gh/checks-1.json"
echo '[{"name": "cla", "bucket": "pass", "event": ""}, {"name": "ci", "bucket": "fail", "event": "pull_request"}]' > "$S/gh/checks-2.json"
CI_TIMEOUT=60 run_stage   # #602 r2 #16: waits for a second poll, like cipending; the wait never sleeps
stop_case "the pull_request check appears later and fails" "failed: ci"
pr_scenario pathfilter $'on:\n  pull_request:\n    paths: [docs/**]\n'; rm "$S/gh/checks-1.json"; run_stage
assert_eq "a path-filtered pull_request workflow does not make the stage wait for a check" "merged" "$(printf '%s' "$OUT" | field status)"
pr_scenario release $'on:\n  push:\n    branches: [main]\njobs:\n  r:\n    steps:\n      - run: gh release create v1\n'; run_stage
stop_case "a workflow on main that publishes on push" "publishes on push"
pr_scenario tagrelease $'on:\n  push:\n    tags: [\'v*\']\njobs:\n  r:\n    steps:\n      - run: gh release create v1\n'; run_stage
assert_eq "a release workflow triggered by tags only does not stop the stage" "merged" "$(printf '%s' "$OUT" | field status)"
# r7 #16: a workflow that publishes when a release is published, or only when another workflow calls it, does not run on a merge.
pr_scenario on-release $'on:\n  release:\n    types: [published]\njobs:\n  r:\n    steps:\n      - run: npm publish\n'; run_stage
assert_eq "a publish-on-release workflow does not stop the stage" "merged" "$(printf '%s' "$OUT" | field status)"
pr_scenario on-workflow-call $'on:\n  workflow_call:\njobs:\n  r:\n    steps:\n      - run: npm publish\n'; run_stage
assert_eq "a reusable publishing workflow nothing calls on push does not stop the stage" "merged" "$(printf '%s' "$OUT" | field status)"
pr_scenario editsci; mkdir -p "$C/.github/workflows"; printf 'on: push\n' > "$C/.github/workflows/new.yml"
git -C "$C" add .github; work_commit "ci (#7)"; pr_fixture "$SHA"; rm "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; run_stage
stop_case "a change that edits CI" "edits CI"
pr_scenario behind; git -C "$WORK/behind/clone" stash -q 2>/dev/null; ( cd "$WORK" && rm -rf behind-other && git clone -q "$S/o/r.git" behind-other && cd behind-other && echo x > g.txt && git add g.txt && git -c user.name=t -c user.email=t@e commit -q -m other && git push -q origin main ); run_stage
stop_case "a branch that fell behind the default branch" "behind"
pr_scenario queue; echo '{"data":{"repository":{"mergeQueue":{"id":"MQ"}}}}' > "$S/gh/mq.json"; run_stage
stop_case "a merge queue on the default branch" "merge queue"
pr_scenario closing; echo '[{"url": "https://example.test/issues/7"}]' > "$S/gh/refs.json"; run_stage
stop_case "the PR body would close the issue" "guardrail 3"
# spec-example: idd-pr-hitl-modes / forms of a close keyword
for body in "after merge run /idd-close #7" "fixes o/r#5" "Resolves: https://github.com/o/r/issues/5" "**fixes** #5" "__Closes__: #5" "fixes https://www.github.com/o/r/issues/5" "*resolved* **#5**"; do
  pr_scenario "trap-$RANDOM"; echo "$RANDOM" >> "$C/f.txt"; git -C "$C" commit -q -am "x (#7)" -m "$body"; SHA=$(git -C "$C" rev-parse HEAD)
  pr_fixture "$SHA"; rm "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; run_stage
  stop_case "commit body: $body" "guardrail 3"
done
pr_scenario title; pr_fixture "$SHA" "login bug, fixes #3"; run_stage
stop_case "a PR title that would close another issue" "guardrail 4"
# #630: the fixture's report must count for a run that starts later, however long the machine takes between
# writing the report and `init` (under load that gap went past the old 5 s stamp and this file's checks failed at guardrail 1).
new_scenario late-init; git -C "$C" checkout -q -b idd/7-x; work_commit "feat: thing (#7)"
pr_fixture "$SHA"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; sleep 6; init_state PR; run_stage
assert_eq "a run that starts 6 s after the fixture wrote its report: merged" "merged" "$(printf '%s' "$OUT" | field status)"
assert_eq "a run that starts 6 s after the fixture wrote its report: one merge call" "1" "$(merged_calls)"
# spec-example: idd-pr-hitl-modes / commits that do not name the issue
other_work() { ( cd "$S" && rm -rf up && git clone -q o/r.git up && cd up && echo "$RANDOM" > "$1" && git add "$1" && git commit -q -m "$2" && git push -q origin main ); }   # file subject — a commit on the remote's main
commit_file() { echo "$RANDOM" > "$C/$1"; git -C "$C" add "$1"; git -C "$C" commit -q -m "$2"; }   # file subject
judged() { SHA=$(git -C "$C" rev-parse HEAD); pr_fixture "$SHA"; rm -f "$S/gh/comments.json"; git -C "$C" fetch -q origin; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; run_stage; }
pr_scenario foreign-default-merge; other_work g.txt "other (#8)"; git -C "$C" fetch -q origin; git -C "$C" merge -q --no-edit origin/main; judged   # #589
merged_status "the only commit without the issue merges the default branch"
assert_grep "the result names the commit that was not counted" "$(git -C "$C" rev-parse --short=7 HEAD)" "$(printf '%s' "$OUT" | field commits_on_default)"
pr_scenario foreign-conflict-merge; ( cd "$S" && git clone -q o/r.git up && cd up && echo theirs > f.txt && git commit -q -am "other (#8)" && git push -q origin main ); git -C "$C" fetch -q origin; git -C "$C" merge -q --no-edit origin/main >/dev/null 2>&1; echo both > "$C/f.txt"; git -C "$C" commit -q -am "Merge remote-tracking branch 'origin/main'"; judged
merged_status "a merge of the default branch that settled a conflict (its result is in the reviewed diff)"
pr_scenario foreign-stacked; commit_file a1.txt "feat: A1 part one (#5)"; commit_file a1b.txt "feat: A1 part two (#5)"
( cd "$S" && git clone -q o/r.git up && cp "$C/a1.txt" "$C/a1b.txt" up/ && cd up && git add . && git commit -q -m "feat: A1 (#5) (#50)" && git push -q origin main ); git -C "$C" fetch -q origin; git -C "$C" merge -q -m "merge main (#7)" origin/main; judged
merged_status "another issue's commits that were squash-merged already (stacked work)"
pr_scenario foreign-real; commit_file g.txt "stray work (#8)"; judged
stop_case "a commit of another issue whose file would land" "do not reference #7"
pr_scenario foreign-real-and-merge; commit_file g.txt "stray work (#8)"; STRAY=$(git -C "$C" rev-parse --short=7 HEAD); other_work h.txt "other (#9)"; git -C "$C" fetch -q origin; git -C "$C" merge -q --no-edit origin/main; judged
stop_case "a stray commit beside a merge of the default branch: the stop names the stray one only" "commit(s) $STRAY on the branch"
assert_grep "… and says which commits it did not count" "already on main" "$(printf '%s' "$OUT" | field reason)"
pr_scenario foreign-same-file; echo stray >> "$C/f.txt"; git -C "$C" commit -q -am "stray edit (#8)"; judged
stop_case "a stray commit in a file this issue changes too" "do not reference #7"
pr_scenario foreign-branch-merge; git -C "$C" checkout -q -b side main; commit_file s.txt "side (#8)"; git -C "$C" checkout -q idd/7-x; git -C "$C" merge -q --no-edit side; judged
stop_case "a merge of a branch that is not on the default branch" "do not reference #7"
pr_scenario foreign-submodule; git -C "$C" update-index --add --cacheinfo "160000,$SHA,vendor"; git -C "$C" commit -q -m "bump vendor (#8)"; git -C "$C" config diff.ignoreSubmodules all; mkdir -p "$C/vendor"; judged
stop_case "a stray commit that moves a submodule, with diff.ignoreSubmodules set" "do not reference #7"
pr_scenario foreign-trap; other_work g.txt "other (#8)"; git -C "$C" fetch -q origin; git -C "$C" merge -q -m "Merge main, fixes #8" origin/main; judged
stop_case "a merge of the default branch with a close keyword" "guardrail 3"
pr_scenario mergefail; echo 1 > "$S/gh/merge.rc"; echo '{"state": "OPEN", "mergeCommit": null}' > "$S/gh/after-merge-1.json"; run_stage
assert_eq "gh pr merge fails: stopped" "stopped" "$(printf '%s' "$OUT" | field status)"
assert_grep "gh pr merge fails: reason" "reads OPEN" "$(printf '%s' "$OUT" | field reason)"
pr_scenario mergeerr-but-merged; echo 1 > "$S/gh/merge.rc"; run_stage
assert_eq "gh pr merge errors but the PR is MERGED: merged" "merged" "$(printf '%s' "$OUT" | field status)"
pr_scenario stillopen; echo '{"state": "OPEN", "mergeCommit": null}' > "$S/gh/after-merge-1.json"; run_stage
assert_eq "still OPEN after merging: stopped" "stopped" "$(printf '%s' "$OUT" | field status)"
assert_grep "still OPEN after merging: auto-merge disabled" "auto-merge disabled" "$(printf '%s' "$OUT" | field reason)"
assert_eq "still OPEN after merging: the disable call was made" "1" "$(calls_with '"--disable-auto"')"
assert_eq "still OPEN after merging: the result says the merge was refused" "refused" "$(printf '%s' "$OUT" | field merge_attempted)"
pr_scenario lateconfirm; echo 'not json' > "$S/gh/after-merge-1.json"
echo '{"state": "MERGED", "mergeCommit": {"oid": "cccccccccccccccccccccccccccccccccccccccc"}}' > "$S/gh/after-merge-2.json"; run_stage
assert_eq "a merge confirmed on the second read: merged" "merged" "$(printf '%s' "$OUT" | field status)"
pr_scenario unconfirmed; echo '{"state": "MERGED", "mergeCommit": null}' > "$S/gh/after-merge-1.json"; run_stage
assert_grep "merged without a readable merge commit: reason says it may have merged" "may have merged" "$(printf '%s' "$OUT" | field reason)"
assert_eq "merged without a readable merge commit: PR number kept" "9" "$(printf '%s' "$OUT" | field pr)"
pr_scenario readonly; echo READ > "$S/gh/perm"; run_stage; stop_case "read-only permission" "permission"
pr_scenario outsider; echo '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"stranger"},"editor":null}}}}' > "$S/gh/authors.json"
echo '{"permission":"read","role_name":"read"}' > "$S/gh/perm-stranger.json"; run_stage
stop_case "an issue opened by someone without write access" "author stranger"
pr_scenario outsider-edit; echo '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"me"},"editor":{"login":"stranger"}}}}}' > "$S/gh/authors.json"
echo '{"permission":"none","role_name":"none"}' > "$S/gh/perm-stranger.json"; run_stage
stop_case "an issue body last edited by someone without write access" "last editor stranger"
# #565: GitHub returns no editor both for a body nobody edited and for one edited by an account it cannot return.
# An edited body with no editor to check stops the run, the same rule rest mode applies.
pr_scenario editor-unreadable-time; echo '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"me"},"editor":null,"lastEditedAt":"2020-01-01T00:00:00Z","userContentEdits":{"totalCount":0,"nodes":[]},"timelineItems":{"totalCount":3,"filteredCount":0,"nodes":[]}}}}}' > "$S/gh/authors.json"; run_stage
stop_case "a body with a time of a last edit and no editor returned (#565)" "no account for its last editor"
pr_scenario editor-unreadable-history; echo '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"me"},"editor":null,"lastEditedAt":null,"userContentEdits":{"totalCount":2,"nodes":[{"editedAt":"2020-01-01T00:00:01Z","editor":null},{"editedAt":"2020-01-01T00:00:00Z","editor":{"login":"me"}}]},"timelineItems":{"totalCount":3,"filteredCount":0,"nodes":[]}}}}}' > "$S/gh/authors.json"; run_stage
stop_case "a body with an edit history and no editor returned (#565)" "no account for its last editor"
pr_scenario editor-never-edited; echo '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"me"},"editor":null,"lastEditedAt":null,"userContentEdits":{"totalCount":0,"nodes":[]},"timelineItems":{"totalCount":3,"filteredCount":0,"nodes":[]}}}}}' > "$S/gh/authors.json"; run_stage
assert_eq "a body nobody edited, with the time of a last edit read as null: merged (#565)" "merged" "$(printf '%s' "$OUT" | field status)"
assert_output_grep "the issue query asks for the time of the last edit (#565)" "editor{login} lastEditedAt" "$S/gh/calls.log"
pr_scenario editor-readable-time; echo '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"me"},"editor":{"login":"me"},"lastEditedAt":"2020-01-01T00:00:00Z","userContentEdits":{"totalCount":2,"nodes":[{"editedAt":"2020-01-01T00:00:00Z","editor":{"login":"me"}},{"editedAt":"2019-12-31T00:00:00Z","editor":{"login":"me"}}]},"timelineItems":{"totalCount":3,"filteredCount":0,"nodes":[]}}}}}' > "$S/gh/authors.json"; run_stage
assert_eq "a body edited before the run by an account with write access: merged (#565)" "merged" "$(printf '%s' "$OUT" | field status)"
pr_scenario meeting; python3 - "$S/gh/comments.json" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1])); cs[0]["body"] = "## Diagnosis\n\n### Type\nmeeting\n"; json.dump(cs, open(sys.argv[1], "w"))
EOF
run_stage; stop_case "a meeting issue" "meeting"
pr_scenario twoprs; python3 - "$S/gh/prs.json" <<'EOF'
import json, sys
p = json.load(open(sys.argv[1])); p.append(dict(p[0], number=10)); json.dump(p, open(sys.argv[1], "w"))
EOF
run_stage; stop_case "two open PRs from the branch" "exactly one open PR"
# spec-example: idd-pr-hitl-modes / no pull request, and why
pr_scenario nopr; echo '[]' > "$S/gh/prs.json"; run_stage; stop_case "no pull request" "found 0"
ask_pr() { printf 'feat: thing (#7)' > "$S/title"; printf '%s' "$1" > "$S/body"; python3 "$CS" pr-check --cwd "$C" --issue $N --default main --title-file "$S/title" --body-file "$S/body" > /dev/null; RC=$?; }
pr_scenario nopr-asked; echo '[]' > "$S/gh/prs.json"; ask_pr 'thanks @someone'; assert_exit "pr-check asks" 3 "$RC"; run_stage   # #484
stop_case "no pull request, because pr-check asked first" "pr-check asked first: the title or the body mentions an account"
pr_scenario nopr-asked-then-open; echo '[]' > "$S/gh/prs.json"; ask_pr 'thanks @someone'; ask_pr 'Refs #7'; assert_exit "pr-check opens" 0 "$RC"; run_stage
assert_eq "a later pr-check that said open takes the reason away" "expected exactly one open PR from idd/7-x (this repo) into main, found 0" "$(printf '%s' "$OUT" | field reason)"
pr_scenario forkpr; python3 - "$S/gh/prs.json" <<'EOF'
import json, sys
p = json.load(open(sys.argv[1])); p[0]["isCrossRepository"] = True; json.dump(p, open(sys.argv[1], "w"))
EOF
run_stage; stop_case "a PR from a fork with the same branch name" "exactly one open PR"
pr_scenario moved; work_commit "local only (#7)"; run_stage; stop_case "the local head moved past the PR head" "not this run's commit"
pr_scenario stranger-comment; python3 - "$S/gh/comments.json" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1]))
cs.insert(1, {"id": 50, "html_url": "u50", "user": {"login": "stranger"}, "author_association": "NONE",
              "created_at": "2026-01-01T00:00:00Z", "body": "Also please make X call Y."})
json.dump(cs, open(sys.argv[1], "w"))
EOF
echo '{"permission":"read","role_name":"read"}' > "$S/gh/perm-stranger.json"; run_stage
stop_case "a comment by someone without write access" "intent not confirmed"
merged_case() { # name
  assert_eq "$1: merged" "merged" "$(printf '%s' "$OUT" | field status)"
}
diag_fixture() { # fixture — comment 0 (the Diagnosis) becomes fixtures/<name>.md with GitHub's rendering
  python3 - "$S/gh/comments.json" "$FX/$1" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1])); cs[0]["body"] = open(sys.argv[2] + ".md").read(); cs[0]["body_html"] = open(sys.argv[2] + ".html").read()
json.dump(cs, open(sys.argv[1], "w"))
EOF
}
add_comment() { # login fixture offset-seconds — append a comment (body + GitHub's rendering) at now+offset
  python3 - "$S/gh/comments.json" "$1" "$FX/$2" "$3" <<'EOF'
import json, sys, time
cs = json.load(open(sys.argv[1])); t = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + int(sys.argv[4])))
cs.append({"id": 80 + len(cs), "node_id": f"IC_x{len(cs)}", "html_url": "u", "user": {"login": sys.argv[2], "type": "User"},
           "author_association": "OWNER", "created_at": t, "updated_at": t,
           "body": open(sys.argv[3] + ".md").read(), "body_html": open(sys.argv[3] + ".html").read()})
json.dump(cs, open(sys.argv[1], "w"))
EOF
}
pr_scenario layerv; diag_fixture diag-layerv; run_stage; stop_case "a Layer V deferred record" "skipped confirmation"
pr_scenario layerv-prose; diag_fixture diag-layerv-prose; run_stage; merged_case "a Diagnosis that only names the literal (prose and a fence)"
pr_scenario layerv-backticks; diag_fixture diag-inline-backticks; run_stage
stop_case "a record after an inline code span of three backticks (r5 #12)" "skipped confirmation"
pr_scenario layerv-decided; diag_fixture diag-layerv; add_comment me decision -3600; python3 - "$S/gh/comments.json" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1])); dec = cs.pop(); cs.insert(1, dec); json.dump(cs, open(sys.argv[1], "w"))
EOF
run_stage; merged_case "a record answered by a later Decision comment"
pr_scenario layerv-rerun; diag_fixture diag-layerv; add_comment me diag-simple -1800; run_stage
stop_case "an unattended re-diagnosis does not clear an earlier record (r5 #18)" "skipped confirmation"
pr_scenario choice; diag_fixture diag-choice; run_stage; stop_case "a choice-first default taken unattended (r4 #20)" "unattended-auto-Step-4-choice-default"
pr_scenario choice-own-comment; add_comment me comment-choice -1800; run_stage
stop_case "a choice default record posted as its own comment (r5 #7)" "unattended-auto-Step-4-choice-default"
# spec-example: idd-pr-hitl-modes / the count in the result
# Decision of 2026-11-10 (#392 comment 6761657951): Proposed Corrections nobody answered do not stop the merge; the result
# counts the comments that list them (spec Example "the count in the result").
corr() { assert_eq "$1: proposed_corrections" "$2" "$(printf '%s' "$OUT" | field proposed_corrections)"; }
report_corrections() { # the verify report gains a Proposed Corrections section, as idd-verify Step 3.5 writes it
  python3 - "$S/gh/comments.json" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1]))
cs[-1]["body"] += "\n### Proposed Corrections\n| # | Target | Section | 錯在哪 | Command |\n|---|---|---|---|---|\n| 1 | issue:7 | ## Expected | 預期行為寫反 | x |\n"
cs[-1]["body_html"] += ("<h3>Proposed Corrections</h3>\n<markdown-accessiblity-table><table><thead><tr><th>#</th><th>Target</th><th>Section</th>"
                        "<th>錯在哪</th><th>Command</th></tr></thead><tbody>\n<tr><td>1</td><td>issue:7</td><td>## Expected</td>"
                        "<td>預期行為寫反</td><td>x</td></tr>\n</tbody></table></markdown-accessiblity-table>\n")
json.dump(cs, open(sys.argv[1], "w"))
EOF
}
pr_scenario corrections; diag_fixture diag-corrections; run_stage
merged_case "Proposed Corrections listed by an unattended run do not stop the merge"; corr "in the Diagnosis" 1
pr_scenario corrections-attended; diag_fixture diag-corrections; init_state PR PR no no attended; run_stage
merged_case "Proposed Corrections in an attended run"; corr "attended" 1
pr_scenario corrections-verify; report_corrections; run_stage
merged_case "Proposed Corrections in the verify report of an unattended run"; corr "in the verify report" 1
pr_scenario corrections-two; diag_fixture diag-corrections; report_corrections; run_stage
merged_case "Proposed Corrections in the Diagnosis and in the verify report"; corr "in both" 2
pr_scenario corrections-decided; diag_fixture diag-corrections; add_comment me decision -3600; python3 - "$S/gh/comments.json" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1])); dec = cs.pop(); cs.insert(1, dec); json.dump(cs, open(sys.argv[1], "w"))
EOF
run_stage; merged_case "Proposed Corrections answered by a later Decision comment"; corr "answered by a Decision" 0
# r7 #15: a subheading inside the section does not end it.
pr_scenario corrections-sub; diag_fixture diag-corrections-sub; run_stage
merged_case "Proposed Corrections whose table stands under a subheading"; corr "under a subheading" 1
set_premise() { # line — the Diagnosis (comment 0) gets a ### Premise section with that line; '' takes the section away
  python3 - "$S/gh/comments.json" "$1" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1])); cs[0]["body"] = cs[0]["body"].split("\n### Premise\n")[0] + (f"\n### Premise\n{sys.argv[2]}\n" if sys.argv[2] else "")
json.dump(cs, open(sys.argv[1], "w"))
EOF
}
set_tier() { python3 - "$S/gh/comments.json" "$1" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1])); cs[0]["body"] = cs[0]["body"].replace("### Complexity\nSimple", "### Complexity\n" + sys.argv[2])
json.dump(cs, open(sys.argv[1], "w"))
EOF
}
# spec-example: idd-pr-hitl-modes / result by tier
# Decision of 2026-11-10 (#392 comment 6761899504): the tier does not decide the merge (spec Example "result by tier and
# interaction"). An unreadable tier still stops.
pr_scenario named-premise-6; set_premise "- **Premise**: 6 — gone"; run_stage
merged_case "a run that names the issue, whose premise scores 6"
pr_scenario simple-unattended; run_stage; merged_case "Simple tier in an unattended run"
pr_scenario plan-unattended; set_tier Plan; run_stage; merged_case "Plan tier in an unattended run"
pr_scenario spectra-unattended; set_tier "Spectra（decision-heavy）"; run_stage; merged_case "Spectra tier in an unattended run"
pr_scenario sdd-unattended; set_tier "SDD-warranted"; run_stage; merged_case "SDD-warranted tier in an unattended run"
pr_scenario plan-attended; set_tier Plan; init_state PR PR no no attended; run_stage; merged_case "Plan tier in an attended run"
pr_scenario no-tier; set_tier "TBD"; run_stage; stop_case "a Diagnosis without a readable tier" "Complexity tier"
pr_scenario no-tier-attended; set_tier "TBD"; init_state PR PR no no attended; run_stage; stop_case "a Diagnosis without a readable tier, attended" "Complexity tier"
# The Diagnosis read is the newest one, also under a suffixed heading (r5 #11): the first has no readable tier, the newest has one.
pr_scenario rerun-heading; set_tier "TBD"; add_comment me diag-rerun-plan -1800; run_stage
merged_case "the newest Diagnosis Phase 2 routes on is the one read, with a suffixed heading"
clarity_fixture() { cp "$FX/$1.md" "$S/gh/issue-body"; cp "$FX/$1.html" "$S/gh/issue-body.html"; }
pr_scenario clarity; clarity_fixture clarity-surfaced; run_stage; stop_case "an open Clarity Surface question" "open question"
pr_scenario clarity-resolved; clarity_fixture clarity-resolved; run_stage; merged_case "a resolved Clarity row that keeps its Reason (r4 #18)"
pr_scenario clarity-deferred-other; clarity_fixture clarity-deferred-other; run_stage
stop_case "a deferred Clarity row with another reason (r4 #27)" "open question"
# spec-example: idd-pr-hitl-modes / status values under the Clarity Surface heading
clarity_row() { python3 - "$S/gh" "$1" "$2" "${3:-Status}" <<'EOF'
import html, sys
d, heading, cell, head = sys.argv[1:5]
open(d + "/issue-body", "w").write(f"{heading}\n\n| Type | Question for you | {head} |\n|---|---|---|\n| ambiguity | y? | {cell} |\n")
n = len(heading) - len(heading.lstrip("#"))
open(d + "/issue-body.html", "w").write(f"<h{n}>{html.escape(heading.lstrip('# '))}</h{n}>\n<table><thead><tr><th>Type</th><th>Question for you</th><th>{head}</th></tr></thead>"
    f"<tbody><tr><td>ambiguity</td><td>y?</td><td>{html.escape(cell)}</td></tr></tbody></table>\n")
EOF
}
for cell in open "" "todo: ask" "Resolved" "resolvedish"; do   # #835
  pr_scenario "clarity-status-$RANDOM"; clarity_row "### Clarity Surface" "$cell"; run_stage
  stop_case "Clarity Surface, Status '$cell'" "open question"
done
for cell in resolved dismissed passed "resolved @ 2026-12-01 (reason: x)"; do
  pr_scenario "clarity-status-$RANDOM"; clarity_row "### Clarity Surface" "$cell"; run_stage; merged_case "Clarity Surface, Status '$cell'"
done
pr_scenario clarity-nostatus; clarity_row "### Clarity Surface" "done" "Answer"; run_stage; stop_case "a Clarity Surface table without a Status column" "open question"
pr_scenario clarity-progress; clarity_row "## Current Status" "in progress"; run_stage; merged_case "a progress table under another heading is not a clarity table"
pr_scenario clarity-second; clarity_fixture clarity-second; run_stage; stop_case "an open row in the second Clarity block (r4 #30)" "open question"
pr_scenario clarity-fenced; clarity_fixture clarity-fenced; run_stage; merged_case "a Clarity example inside a code fence"
# spec-example: idd-pr-hitl-modes / where the row stands and what its status says
# r7 #2: the row is read wherever GitHub shows it; the heading above it does not matter.
pr_scenario clarity-details; clarity_fixture clarity-details; run_stage; stop_case "an open row inside a details block" "open question"
pr_scenario clarity-h4; clarity_fixture clarity-h4; run_stage; stop_case "an open row under a level-4 heading" "open question"
pr_scenario clarity-raw; clarity_fixture clarity-raw; run_stage; stop_case "an open row GitHub did not draw as a table" "open question"
pr_scenario clarity-annotated; clarity_fixture clarity-annotated; run_stage; stop_case "a deferred status with a note after it" "open question"
pr_scenario clarity-quoted; clarity_fixture clarity-quoted; run_stage; stop_case "an open row inside a quote" "open question"
pr_scenario clarity-other-heading; clarity_fixture clarity-other-heading; run_stage; stop_case "an open row under another heading" "open question"
pr_scenario clarity-resolved-mentions; clarity_fixture clarity-resolved-mentions; run_stage
merged_case "resolved rows whose other cells say deferred or surfaced"
others_comment() { # login type created-offset-seconds
  python3 - "$S/gh/comments.json" "$1" "$2" "$3" <<'EOF'
import json, sys, time
cs = json.load(open(sys.argv[1]))
t = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + int(sys.argv[4])))
cs.append({"id": 70, "html_url": "u70", "user": {"login": sys.argv[2], "type": sys.argv[3]}, "author_association": "MEMBER",
           "created_at": t, "updated_at": t, "body": "Please hold off; do it differently.",
           "body_html": "<p>Please hold off; do it differently.</p>"})
json.dump(cs, open(sys.argv[1], "w"))
EOF
}
pr_scenario teammate-after; others_comment teammate User 5; run_stage
stop_case "a teammate's comment after the run started (r4 #48)" "after the run started"
pr_scenario bot-after; others_comment ci-bot Bot 5; run_stage; merged_case "a bot's comment after the run started"
# spec-example: idd-pr-hitl-modes / answers the close stage does not take for a yes
pr_scenario minimized-null; echo '{"data":{"node":null}}' > "$S/gh/minimized.json"; run_stage; stop_case "GitHub answers no node for the report (r7 #25)" "could not tell whether the verify report is hidden"   # #481
pr_scenario queue-null; echo '{"data":{"repository":null}}' > "$S/gh/mq.json"; run_stage; stop_case "GitHub answers no repository for the merge queue (r7 #25)" "merge queue"
pr_scenario bucket-unknown; echo '[{"name": "test", "bucket": "stale", "event": "pull_request"}]' > "$S/gh/checks-1.json"; run_stage; stop_case "a check whose state is not known (r7 #26)" "test (stale)"
pr_scenario default-other; echo trunk > "$S/gh/default-branch"; run_stage; stop_case "the run's default branch is not the repository's (r7 #33)" "the default branch of o/r is trunk"
pr_scenario comment-notime; others_comment teammate User 5; sed -i.bak 's/"created_at": "[^"]*", "updated_at": "[^"]*", "body": "Please/"created_at": "soon", "updated_at": "soon", "body": "Please/' "$S/gh/comments.json"; run_stage
stop_case "a comment whose time does not read counts as new (r7 #28)" "after the run started"
dashboard() { python3 - "$S/gh/comments.json" "$1" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1]))
cs.insert(1, {"id": 71, "node_id": "IC_71", "html_url": "u71", "user": {"login": "teammate", "type": "User"}, "author_association": "MEMBER",
              "created_at": "2026-01-01T00:00:00Z", "updated_at": "2099-01-01T00:00:00Z", "body": sys.argv[2], "body_html": "<p>x</p>"})
json.dump(cs, open(sys.argv[1], "w"))
EOF
}
pr_scenario dashboard-mine; dashboard $'<!-- idd:dashboard -->\n## Status'; run_stage; merged_case "a teammate's dashboard comment this run rewrote"
pr_scenario dashboard-theirs; dashboard $'<!-- idd:dashboard -->\n## Status'; echo '{"data":{"node":{"editor":{"login":"teammate"}}}}' > "$S/gh/comment-editor.json"; run_stage
stop_case "a teammate edited their dashboard comment during the run (r7 #40)" "after the run started"
pr_scenario dashboard-quoted; dashboard $'Please wait.\n<!-- idd:dashboard -->'; run_stage; stop_case "an older comment that only quotes the marker (r7 #35)" "after the run started"
pr_scenario body-bot; echo '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"me"},"editor":{"login":"me"},"userContentEdits":{"totalCount":1,"nodes":[{"editedAt":"2099-01-01T00:00:00Z","editor":{"login":"helper","__typename":"Bot"}}]},"timelineItems":{"totalCount":1,"filteredCount":0,"nodes":[]}}}}}' > "$S/gh/authors.json"
run_stage; merged_case "a bot edited the issue text during the run, as the spec exempts bots (r7 #22)"
pr_scenario release-once $'on:\n  push:\n    branches: [main]\njobs:\n  r:\n    steps:\n      - run: npm publish\n'; run_stage
assert_eq "a publishing workflow is named once (r7 #39)" 1 "$(printf '%s' "$OUT" | field reason | grep -o 'w.yml' | wc -l | tr -d ' ')"
new_scenario release-from-below $'on:\n  push:\n    branches: [main]\njobs:\n  r:\n    steps:\n      - run: npm publish\n'; git -C "$C" checkout -q -b idd/7-x; work_commit "feat: thing (#7)"   # --cwd is a folder below the top (#982)
pr_fixture "$SHA"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; mkdir "$C/sub"; C="$C/sub"; init_state PR; run_stage; stop_case "a publishing workflow, --cwd below the top" "publishes on push"
pr_scenario edited-after; echo '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"me"},"editor":{"login":"me"},"userContentEdits":{"totalCount":2,"nodes":[{"editedAt":"2099-01-01T00:00:00Z","editor":{"login":"teammate"}},{"editedAt":"2099-01-01T00:00:01Z","editor":{"login":"me"}}]},"timelineItems":{"totalCount":2,"filteredCount":0,"nodes":[]}}}}}' > "$S/gh/authors.json"
run_stage; stop_case "the issue text edited by someone else after the run started" "edited the issue text"
pr_scenario deleted-after; echo '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"me"},"editor":null,"userContentEdits":{"nodes":[]},"timelineItems":{"totalCount":5,"filteredCount":1,"nodes":[{"__typename":"CommentDeletedEvent","createdAt":"2099-01-01T00:00:00Z","deletedCommentAuthor":{"login":"stranger"}}]}}}}}' > "$S/gh/authors.json"
run_stage; stop_case "a comment deleted after the run started (r4 #4)" "was deleted after the run started"
pr_scenario deleted-before; echo '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"me"},"editor":null,"userContentEdits":{"nodes":[]},"timelineItems":{"totalCount":5,"filteredCount":1,"nodes":[{"__typename":"CommentDeletedEvent","createdAt":"2020-01-01T00:00:00Z","deletedCommentAuthor":{"login":"stranger"}}]}}}}}' > "$S/gh/authors.json"
run_stage; merged_case "a comment deleted before the run started, and before its Diagnosis"
pr_people() { # partial PR JSON, merged over the defaults (author me, nothing else)
  python3 - "$S/gh/pr-people.json" "$1" <<'EOF'
import json, sys
base = {"author": {"login": "me"}, "isDraft": False, "reviewDecision": None, "reviews": {"totalCount": 0, "nodes": []},
        "comments": {"totalCount": 0, "nodes": []}, "userContentEdits": {"totalCount": 0, "nodes": []},
        "timelineItems": {"totalCount": 1, "filteredCount": 0, "nodes": []}}
base.update(json.loads(sys.argv[2]))
json.dump({"data": {"repository": {"pullRequest": base}}}, open(sys.argv[1], "w"))
EOF
}
issue_meta_json() { # partial issue JSON, merged over the defaults (OPEN, author me, nothing else)
  python3 - "$S/gh/authors.json" "$1" <<'EOF'
import json, sys
base = {"state": "OPEN", "author": {"login": "me"}, "editor": None, "userContentEdits": {"totalCount": 0, "nodes": []},
        "timelineItems": {"totalCount": 3, "filteredCount": 0, "nodes": []}}
base.update(json.loads(sys.argv[2]))
json.dump({"data": {"repository": {"issue": base}}}, open(sys.argv[1], "w"))
EOF
}
pr_scenario draft; pr_people '{"isDraft":true,"reviewDecision":null,"reviews":{"nodes":[]},"comments":{"nodes":[]}}'; run_stage
stop_case "a draft PR" "draft"
pr_scenario changes; pr_people '{"isDraft":false,"reviewDecision":"CHANGES_REQUESTED","reviews":{"nodes":[]},"comments":{"nodes":[]}}'; run_stage
stop_case "changes requested on the PR (r4 #15)" "changes requested"
pr_scenario prcomment; pr_people '{"isDraft":false,"reviewDecision":null,"reviews":{"nodes":[]},"comments":{"nodes":[{"author":{"login":"teammate","__typename":"User"}}]}}'; run_stage
stop_case "a comment on the PR" "comment by teammate"
pr_scenario prbot; pr_people '{"isDraft":false,"reviewDecision":null,"reviews":{"nodes":[]},"comments":{"nodes":[{"author":{"login":"codecov","__typename":"Bot"}}]}}'; run_stage
merged_case "a bot comment on the PR"
pr_scenario prother; pr_people '{"author":{"login":"teammate"}}'; run_stage
stop_case "a PR opened by another account (r5 #33)" "not by this account"
pr_scenario prlabel; pr_people '{"timelineItems":{"totalCount":5,"filteredCount":1,"nodes":[{"__typename":"LabeledEvent","createdAt":"2099-01-01T00:00:00Z","actor":{"login":"teammate","__typename":"User"}}]}}'; run_stage
stop_case "a label added to the PR by a teammate (r5 #16)" "labelled PR #9"
pr_scenario prownlabel; pr_people '{"timelineItems":{"totalCount":5,"filteredCount":1,"nodes":[{"__typename":"LabeledEvent","createdAt":"2099-01-01T00:00:00Z","actor":{"login":"me","__typename":"User"}}]}}'; run_stage
merged_case "a label this account added to its own PR"
pr_scenario predit; pr_people '{"userContentEdits":{"totalCount":1,"nodes":[{"editor":{"login":"teammate"}}]}}'; run_stage
stop_case "the PR description edited by a teammate (r5 #16)" "edited PR #9"
pr_scenario prmany; python3 - "$S/gh" <<'EOF'
import json, sys
nodes = [{"author": {"login": f"bot{i}", "__typename": "Bot"}} for i in range(100)]
open(sys.argv[1] + "/pr-people.json", "w").write(json.dumps({"data": {"repository": {"pullRequest": {
    "author": {"login": "me"}, "isDraft": False, "reviewDecision": None, "reviews": {"totalCount": 0, "nodes": []},
    "comments": {"totalCount": 101, "nodes": nodes}, "userContentEdits": {"totalCount": 0, "nodes": []},
    "timelineItems": {"totalCount": 1, "filteredCount": 0, "nodes": []}}}}}))
EOF
run_stage; stop_case "a person's comment hidden behind 100 bot comments (r5 #2)" "more comments than one read returns"
pr_scenario issue-closed; issue_meta_json '{"state":"CLOSED"}'; run_stage
stop_case "the issue closed during the run (r5 #6)" "someone closed it"
pr_scenario issue-labelled; issue_meta_json '{"timelineItems":{"totalCount":5,"filteredCount":1,"nodes":[{"__typename":"LabeledEvent","createdAt":"2099-01-01T00:00:00Z","actor":{"login":"teammate","__typename":"User"}}]}}'; run_stage
stop_case "a label added to the issue by a teammate (r5 #6)" "labelled the issue"
pr_scenario issue-many; issue_meta_json '{"timelineItems":{"totalCount":154,"filteredCount":150,"nodes":[{"__typename":"LabeledEvent","createdAt":"2099-01-01T00:00:00Z","actor":{"login":"me","__typename":"User"}}]}}'; run_stage
stop_case "more issue events than one read returns, all after the run began (r5 #2)" "more entries than one read returns"
# spec-example: idd-pr-hitl-modes / a comment deleted before the run began
# spectra-scenario: idd-pr-hitl-modes / An outsider deletes a comment before the run begins / a comment deleted before the run began
# #350: a run can go by a Diagnosis older than itself. The one of the fixture is of 2026-01-01.
old_diagnosis() { # login association → a Diagnosis of 2025-12-01 in front of the one of the fixture
  python3 - "$S/gh/comments.json" "$1" "$2" <<'EOF'
import json, sys
p, login, assoc = sys.argv[1:4]; cs = json.load(open(p)); t = "2025-12-01T00:00:00Z"
json.dump([dict(cs[0], id=70, node_id="IC_70", user={"login": login, "type": "User"}, author_association=assoc, created_at=t, updated_at=t)] + cs, open(p, "w"))
EOF
}
issue_events() { # count ["type login time[;type login time…]"] → the newest events of the issue, and how many there are
  issue_meta_json "$(python3 - "$@" <<'EOF'
import json, sys
nodes = []
for row in sys.argv[2].split(";") if len(sys.argv) > 2 else []:
    kind, who, at = row.split()
    who = None if who == "-" else {"login": who}
    nodes.append({"__typename": kind, "createdAt": at, **({"deletedCommentAuthor": who} if kind == "CommentDeletedEvent" else {"actor": dict(who, __typename="User")})})
print(json.dumps({"timelineItems": {"totalCount": 200, "filteredCount": int(sys.argv[1]), "nodes": nodes}}))
EOF
)"
}
pr_scenario deleted-since-diagnosis; issue_events 1 "CommentDeletedEvent stranger 2026-01-02T00:00:00Z"; run_stage; stop_case "a comment deleted between the Diagnosis and the run" "a comment by stranger was deleted $SINCE_DIAGNOSIS"
pr_scenario deleted-since-unknown; issue_events 1 "CommentDeletedEvent - 2026-01-02T00:00:00Z"; run_stage; stop_case "… by an account GitHub does not name" "a comment by an unknown account was deleted $SINCE_DIAGNOSIS"
pr_scenario deleted-since-own; issue_events 1 "CommentDeletedEvent me 2026-01-02T00:00:00Z"; run_stage; merged_case "… one of this account"
pr_scenario labelled-since-diagnosis; issue_events 1 "LabeledEvent teammate 2026-01-02T00:00:00Z"; run_stage; merged_case "a label a teammate added between the Diagnosis and the run"
pr_scenario deleted-then-diagnosed; add_comment me diag-simple -1800; issue_events 1 "CommentDeletedEvent stranger 2026-01-02T00:00:00Z"; run_stage; stop_case "a comment deleted between two Diagnoses, both before the run" "a comment by stranger was deleted $SINCE_DIAGNOSIS"
pr_scenario deleted-then-rediagnosed; add_comment me diag-simple 0; issue_events 1 "CommentDeletedEvent stranger 2026-01-02T00:00:00Z"; run_stage; stop_case "… the second Diagnosis is one of this run" "a comment by stranger was deleted $SINCE_DIAGNOSIS"
pr_scenario deleted-before-both; add_comment me diag-simple 0; issue_events 1 "CommentDeletedEvent stranger 2025-12-31T00:00:00Z"; run_stage; merged_case "a comment deleted before the earliest Diagnosis"
pr_scenario deleted-after-teammates; old_diagnosis teammate MEMBER; issue_events 1 "CommentDeletedEvent stranger 2025-12-20T00:00:00Z"; run_stage; stop_case "the earliest Diagnosis is one of a teammate" "was deleted on 2025-12-20, after the earliest Diagnosis still on the issue was posted (2025-12-01)"
pr_scenario deleted-in-the-wait; issue_events 1 "CommentDeletedEvent stranger 2026-01-02T00:00:00Z"; mv "$S/gh/authors.json" "$S/later.json"; printf 'cp "%s" "%s"\n' "$S/later.json" "$S/gh/authors.json" > "$S/gh/on-checks.sh"; run_stage
stop_case "such a deletion that GitHub shows only right before the merge" "a comment by stranger was deleted $SINCE_DIAGNOSIS"
pr_scenario events-since-diagnosis; issue_events 150 "CommentDeletedEvent me 2026-01-02T00:00:00Z;CommentDeletedEvent me 2099-01-01T00:00:00Z"; run_stage; stop_case "more deleted comments than one read returns, the oldest read is newer than the Diagnosis" "more entries than one read returns"
pr_scenario events-before-diagnosis; issue_events 150 "CommentDeletedEvent me 2025-12-31T00:00:00Z;CommentDeletedEvent me 2099-01-01T00:00:00Z"; run_stage; merged_case "… and the oldest read is older than the Diagnosis"
# A long timeline: its events since the Diagnosis do not hide the deleted comments, which are then read alone.
long_timeline() { mv "$S/gh/authors.json" "$S/gh/deletions.json"; issue_events 150 "LabeledEvent me 2026-01-02T00:00:00Z"; }   # what issue_events wrote becomes the answer about deleted comments
pr_scenario events-long; issue_events 0; long_timeline; run_stage; merged_case "150 events since the Diagnosis, and no comment was deleted"
pr_scenario events-long-deleted; issue_events 1 "CommentDeletedEvent stranger 2026-01-02T00:00:00Z"; long_timeline; run_stage; stop_case "… and one was, which the newest events hide" "a comment by stranger was deleted $SINCE_DIAGNOSIS"
pr_scenario events-long-unread; issue_events 0; long_timeline; echo '{"data":{"repository":{"issue":null}}}' > "$S/gh/deletions.json"; run_stage; stop_case "… and the deleted comments cannot be read" "could not read the issue's deleted comments"
# spec-example: idd-pr-hitl-modes / timeline answers and the result
# spectra-scenario: idd-pr-hitl-modes / A PR whose only timeline entries are its commits / timeline answers and the result
# 2026-11-10: GitHub's totalCount counts every timeline entry (commits, comments); the entries that match the filter are
# counted by filteredCount. The first two answers were recorded from a sandbox PR and its issue.
pr_scenario real-pr-timeline; cp "$FX/real-pr-one-commit.json" "$S/gh/pr-people.json"; run_stage
merged_case "a PR whose only timeline entry is its commit (the answer GitHub gave)"
pr_scenario real-issue-timeline; cp "$FX/real-issue-no-events.json" "$S/gh/authors.json"; run_stage
merged_case "an issue with no timeline event and two body edits by this account (the answer GitHub gave)"
pr_scenario pr-timeline-commits; pr_people '{"timelineItems":{"totalCount":16,"filteredCount":1,"nodes":[{"__typename":"ClosedEvent","createdAt":"2099-01-01T00:00:00Z","actor":{"login":"me","__typename":"User"}}]}}'; run_stage
merged_case "a PR timeline of 16 entries, one of them matching the filter"
pr_scenario pr-timeline-many; python3 - "$S/gh" <<'EOF'
import json, sys
nodes = [{"__typename": "LabeledEvent", "createdAt": "2099-01-01T00:00:00Z", "actor": {"login": "me", "__typename": "User"}} for _ in range(100)]
open(sys.argv[1] + "/pr-people.json", "w").write(json.dumps({"data": {"repository": {"pullRequest": {
    "author": {"login": "me"}, "isDraft": False, "reviewDecision": None, "reviews": {"totalCount": 0, "nodes": []},
    "comments": {"totalCount": 0, "nodes": []}, "userContentEdits": {"totalCount": 0, "nodes": []},
    "timelineItems": {"totalCount": 180, "filteredCount": 150, "nodes": nodes}}}}}))
EOF
run_stage; stop_case "more matching PR timeline events than one read returns" "more timelineItems than one read returns"
pr_scenario pr-timeline-nocount; pr_people '{"timelineItems":{"totalCount":1,"nodes":[]}}'; run_stage
stop_case "a PR timeline answer without filteredCount" "filteredCount"
pr_scenario issue-timeline-nocount; issue_meta_json '{"timelineItems":{"totalCount":1,"nodes":[]}}'; run_stage
stop_case "an issue timeline answer without filteredCount" "filteredCount"
pr_scenario issue-many-old; issue_meta_json '{"timelineItems":{"totalCount":154,"filteredCount":150,"nodes":[{"__typename":"LabeledEvent","createdAt":"2020-01-01T00:00:00Z","actor":{"login":"teammate","__typename":"User"}}]}}'; run_stage
merged_case "more matching issue events than read, the oldest one read from before the run began"
# spec-example: idd-pr-hitl-modes / gate exit code, remote checks and the result
# The CI guardrail follows the local CI gate (spec Example "gate exit code, remote checks and the result").
ci_gate() { echo "$1" > "$S/gh/ci-gate.rc"; }
pr_scenario ci-local-pass; ci_gate 0; run_stage; merged_case "local CI passes, remote checks passed"
assert_eq "local CI passes: no failed remote check" "[]" "$(printf '%s' "$OUT" | field remote_ci_failed)"
pr_scenario ci-local-remote-fail; ci_gate 0; echo '[{"name": "test", "bucket": "fail", "event": "pull_request"}]' > "$S/gh/checks-1.json"; run_stage
merged_case "local CI passes while a remote check failed"
assert_eq "local pass, remote fail: the failed check is in the result" "['test']" "$(printf '%s' "$OUT" | field remote_ci_failed)"
pr_scenario ci-local-remote-pending; ci_gate 0; echo '[{"name": "test", "bucket": "pending", "event": "pull_request"}]' > "$S/gh/checks-1.json"; echo 8 > "$S/gh/checks.rc"; run_stage
merged_case "local CI passes while a remote check is pending"
assert_eq "local pass, remote pending: nothing failed" "[]" "$(printf '%s' "$OUT" | field remote_ci_failed)"
assert_eq "local pass, remote pending: the pending check is in the result" "['test']" "$(printf '%s' "$OUT" | field remote_ci_pending)"
assert_eq "local pass, remote pending: the checks are read once, without waiting" "1" "$(calls_with '"pr", "checks"')"
pr_scenario ci-local-remote-unreadable; ci_gate 0; echo 'not json' > "$S/gh/checks-1.json"; run_stage
merged_case "local CI passes while the remote checks cannot be read"
assert_eq "local pass, remote unreadable: the result says so" "not readable" "$(printf '%s' "$OUT" | field remote_ci_failed)"
wf_scenario ci-local-nochecks-wf; ci_gate 0; rm "$S/gh/checks-1.json"; run_stage
merged_case "local CI passes and no remote check has appeared, although a workflow runs on every pull_request"
for rc in 1 2 3 4 7; do
  pr_scenario "ci-gate-$rc"; ci_gate "$rc"; run_stage
  stop_case "local CI gate exits $rc" "guardrail 2 (CI)"
  assert_eq "local CI gate exits $rc: the remote checks are not read" "0" "$(calls_with '"pr", "checks"')"
done
# spec-example: local-ci-gate / stored result and what the close stage does
# spec-example: idd-pr-hitl-modes / running the close stage again on the same commit
state_val() { python3 -c 'import json,sys; st=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$C/.claude/.idd/state/idd-all-run-7.json" "$1"; }
retry_stage() { OUT=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" run --cwd "$C" --repo $REPO --issue $N --ci-timeout 0.5 --ci-grace 0 "$@" 2>"$S/err"); RC=$?; }   # #517
keep_reset() { python3 "$CS" reset --cwd "$C" --issue $N "$@" 2>"$S/err"; RC=$?; }
kept_files() { ( cd "$C/.claude/.idd/state" 2>/dev/null && ls idd-all-run-7.json idd-all-result-7.json 2>/dev/null | tr '\n' ' ' ); }
pr_scenario ci-retry; ci_gate 1; run_stage; stop_case "ci-retry: the local CI gate fails" "ended with fail"
assert_eq "ci-retry: the result says a person asks for another try" person "$(printf '%s' "$OUT" | field rerun)"
assert_eq "ci-retry: the failure is in the run state" "['fail']" "$(state_val '[c["result"] for c in st["ci_failures"]]')"
keep_reset --keep-stopped yes; assert_eq "ci-retry: Phase 6 keeps the run and its result" "idd-all-result-7.json idd-all-run-7.json " "$(kept_files)"
ci_gate 0; retry_stage; stop_case "ci-retry: run again without --retry" "a person asks for it"
assert_eq "ci-retry: without --retry the gate does not run again" 1 "$(gate_runs)"
retry_stage --retry yes; assert_eq "ci-retry: run again when a person asks: merged" merged "$(printf '%s' "$OUT" | field status)"
assert_eq "ci-retry: the result says which attempt it was" 2 "$(printf '%s' "$OUT" | field ci_attempt)"
assert_grep "ci-retry: and lists the earlier result on this commit" "'result': 'fail'" "$(printf '%s' "$OUT" | field ci_earlier_failures)"
assert_eq "ci-retry: the verify report was not asked for again" 1 "$(rounds_len)"
keep_reset --keep-stopped yes; assert_eq "ci-retry: after the merge Phase 6 removes both" "" "$(kept_files)"
pr_scenario ci-retry-newcommit; ci_gate 1; run_stage; work_commit "fix: again (#7)"; pr_fixture "$SHA"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; ci_gate 0; run_stage
assert_eq "a failure on an earlier commit does not hold the next one" merged "$(printf '%s' "$OUT" | field status)"
pr_scenario ci-retry-remote; echo '[{"name": "test", "bucket": "fail", "event": "pull_request"}]' > "$S/gh/checks-1.json"; run_stage
assert_eq "a failed remote check: another try needs a person" person "$(printf '%s' "$OUT" | field rerun)"
pr_scenario ci-pending-again; echo '[{"name": "Analyze (swift)", "bucket": "pending", "event": "pull_request"}]' > "$S/gh/checks-1.json"; echo 8 > "$S/gh/checks.rc"; run_stage
stop_case "remote checks still pending" "pending: Analyze (swift)"
assert_eq "still pending: the result names the check (#811)" "['Analyze (swift)']" "$(printf '%s' "$OUT" | field remote_ci_pending)"
assert_eq "still pending: the stage can run again without a person's word" anytime "$(printf '%s' "$OUT" | field rerun)"
echo 0 > "$S/gh/checks.rc"; echo '[{"name": "Analyze (swift)", "bucket": "pass", "event": "pull_request"}]' > "$S/gh/checks-1.json"; rm -f "$S/gh/checks.count"; retry_stage
assert_eq "the checks ended: run again, merged without a new verify round (#811)" merged "$(printf '%s' "$OUT" | field status)"
pr_scenario ci-retry-pending; ci_gate 1; run_stage; ci_gate 10; echo '[{"name": "slow", "bucket": "pending", "event": "pull_request"}]' > "$S/gh/checks-1.json"; echo 8 > "$S/gh/checks.rc"; retry_stage --retry yes
assert_eq "an approved retry that ends in a wait: can run again" anytime "$(printf '%s' "$OUT" | field rerun)"
echo 0 > "$S/gh/checks.rc"; echo '[{"name": "slow", "bucket": "pass", "event": "pull_request"}]' > "$S/gh/checks-1.json"; rm -f "$S/gh/checks.count"; retry_stage
assert_eq "… and it does: the person's word still holds for that attempt" merged "$(printf '%s' "$OUT" | field status)"
pr_scenario ci-retry-used; ci_gate 1; run_stage; retry_stage --retry yes; retry_stage; stop_case "a retry that failed uses the word up" "a person asks for it"
fail_meanwhile() { printf 'python3 - "%s" <<"X"\nimport json, sys\np = sys.argv[1]; st = json.load(open(p)); st["ci_failures"] = [{"sha": "%s", "result": "fail", "at": "2026-12-20T00:00:00Z"}]\njson.dump(st, open(p, "w"))\nX\n' "$C/.claude/.idd/state/idd-all-run-7.json" "$SHA" > "$S/gh/on-checks.sh"; }
pr_scenario ci-failed-meanwhile; fail_meanwhile; run_stage; stop_case "a failure of this commit recorded while CI ran" "recorded while the close stage ran"
pr_scenario close-stage-twice; printf 'IDD_GH="%s" FAKE_GH_DIR="%s" python3 "%s" run --cwd "%s" --repo %s --issue %s --ci-timeout 0.5 --ci-grace 0 > "%s/second"; echo $? > "%s/second.rc"\n' "$FAKE" "$S/gh" "$CS" "$C" "$REPO" "$N" "$S" "$S" > "$S/gh/on-checks.sh"; run_stage
merged_status "the first of two close stages"; assert_eq "two close stages at once: one merge call" 1 "$(merged_calls)"
assert_eq "the second one stops" "3 stopped" "$(cat "$S/second.rc") $(field status < "$S/second")"
assert_grep "… because the first is running" "another close stage of this issue is running" "$(field reason < "$S/second")"
pr_scenario ci-unset-again; ci_gate 3; run_stage; assert_eq "the gate has no command: run again once it is set" anytime "$(printf '%s' "$OUT" | field rerun)"
for how in "review|PR PR yes no" "chain|PR PR no yes"; do
  pr_scenario "keep-stopped-${how%%|*}"; init_state $(printf '%s' "${how#*|}"); run_stage; keep_reset --keep-stopped yes
  assert_eq "a ${how%%|*} run: Phase 6 keeps nothing, it never merges" "" "$(kept_files)"
done
pr_scenario keep-stopped-nomerge; keep_reset --keep-stopped yes; assert_eq "a run that never reached the close stage: its record is kept" "idd-all-run-7.json " "$(kept_files)"
keep_reset; assert_eq "reset without the flag removes it" "" "$(kept_files)"
# spectra-scenario: idd-pr-hitl-modes / Phase 6 cleans up in one command / what the clean-up of Phase 6 leaves
clean_up() { # run id → the clean-up of Phase 6, as the skill gives it, with the marker and a gate's answer there
  mkdir -p "$C/.claude/.idd/state"; echo '{"by": "x"}' > "$C/.claude/.idd/state/unattended.json"; echo '{}' > "$C/.claude/.idd/state/idd-all-gate-7.json"
  keep_reset --run-id "$1" --finish yes --keep-stopped yes
}
left() { ( cd "$C/.claude/.idd/state" 2>/dev/null && ls idd-all-run-7.json idd-all-result-7.json idd-all-gate-7.json unattended.json 2>/dev/null | tr '\n' ' ' ); }
pr_scenario p6-stopped; ci_gate 1; run_stage; clean_up "$(state_val 'st["run_id"]')"
assert_eq "Phase 6, a run that stopped without a merge: the run and its result stay, the marker and the gate's answer go" "0 idd-all-result-7.json idd-all-run-7.json " "$RC $(left)"
pr_scenario p6-merged; run_stage; clean_up "$(state_val 'st["run_id"]')"
assert_eq "Phase 6, a run that merged: nothing stays" "0 " "$RC $(left)"
pr_scenario p6-replaced; clean_up fedcba9876543210
assert_eq "Phase 6 of a run another one replaced: nothing of the other run goes" "4 idd-all-gate-7.json idd-all-run-7.json unattended.json " "$RC $(left)"
pr_scenario p6-gone; RID=$(state_val 'st["run_id"]'); keep_reset; clean_up "$RID"
assert_eq "Phase 6 after a person removed the record: the marker goes" "0 " "$RC $(left)"
new_scenario p6-gitdir; echo '{"by": "x"}' > "$C/.git/idd-unattended.json"; keep_reset --finish yes --keep-stopped yes
assert_eq "Phase 6 where .claude could not be written (#404): the marker in the git directory goes, and no state folder is made" "0 no no" \
  "$RC $([ -e "$C/.git/idd-unattended.json" ] && echo yes || echo no) $([ -e "$C/.claude/.idd/state" ] && echo yes || echo no)"
for how in with without; do   # another /idd-all makes the state folder, its run and its marker after the first look (#620)
  new_scenario "p6-gitdir-$how"; P="$S/pause"; ID=(); [ "$how" = without ] || ID=(--run-id fedcba9876543210)
  IDD_RESET_PAUSE="$P" python3 "$CS" reset --cwd "$C" --issue $N ${ID[@]+"${ID[@]}"} --finish yes --keep-stopped yes 2> "$S/err" & RP=$!
  wait_for "$P.checked"; init_state PR; echo '{"by": "other"}' > "$C/.claude/.idd/state/unattended.json"
  : > "$P.go"; wait "$RP"; RC=$?
  assert_eq "Phase 6, no state folder at first, $how a run id: the run and the marker another /idd-all put there meanwhile stay" \
    "4 idd-all-run-7.json unattended.json " "$RC $(left)"
  assert_grep "… and it says so ($how)" "nothing is removed" "$(cat "$S/err")"
done
SKILL_ALL="$HERE/../../../skills/idd-all/SKILL.md"
assert_eq "skill: Phase 6 names that command once, with the run id" 1 \
  "$(grep -c '^\*\*清理\*\*.*close-stage.py" reset --cwd "$CWD" --issue "$N" --run-id <Step 0.7 印出的 run_id> --finish yes --keep-stopped yes' "$SKILL_ALL")"
assert_eq "skill: and the resets of Phase 6 are that one and the one of a rest run, with its token" "--rest-token,--run-id," \
  "$(awk '/^### Phase 6/{f=1} /^## /{f=0} f' "$SKILL_ALL" | grep -o 'reset --cwd "$CWD" --issue "$N" --[a-z-]*' | sed 's/.* //' | LC_ALL=C sort | tr '\n' ',')"
# spectra-scenario: idd-pr-hitl-modes / A run stops before it has a record / the clean-up of a run that never reached Step 0.7
pr_scenario p6-no-record; SKILL_ALL="$HERE/../../../skills/idd-all/SKILL.md"; CLEAN_P6=$(grep '^\*\*清理\*\*' "$SKILL_ALL")
echo '{"by": "idd-all"}' > "$C/.claude/.idd/state/unattended.json"; echo '{}' > "$C/.claude/.idd/state/idd-all-gate-7.json"
EARLY=$(printf '%s\n' "$CLEAN_P6" | sed -n 's/.*還沒跑到 Step 0\.7 就停下的 run[^`]*`blocked`[^`]*`reset`[^`]*`→ Working in: not settled`[^`]*`\([^`]*\)`.*/\1/p')
CWD="$C" CLAUDE_PLUGIN_ROOT="$HERE/../../.." bash -c "${EARLY:-exit 9}"; RC=$?
assert_eq "skill: a run that stopped before Step 0.7 clears its marker, and leaves the files of the other run of the issue" \
  "0 idd-all-gate-7.json idd-all-run-7.json " "$RC $(left)"
assert_grep "skill: it leaves --run-id out only when Step 0.7 ran and printed none" '只有 Step 0.7 跑過而沒有印出 `run_id` 時才不帶 `--run-id`' "$CLEAN_P6"
assert_grep "skill: the abort duty calls no reset for such a run either" '還沒跑到 Step 0.7 的 run 不跑這一項' \
  "$(grep -F -- '- `close-stage.py reset --cwd "$CWD" --issue "$N"`' "$SKILL_ALL")"
assert_eq "skill: Phase 6 clears the marker by itself for such a run only, not for a meeting run" 0 \
  "$(awk '/^### Phase 6/{f=1} /^## /{f=0} f' "$SKILL_ALL" | grep -v '^\*\*清理\*\*' | grep -c 'clear_unattended "\$CWD"')"
pr_scenario keep-stopped-bad; keep_reset --keep-stopped no; assert_exit "--keep-stopped takes yes only" 64 "$RC"
retry_stage --retry no; assert_exit "--retry takes yes only" 64 "$RC"
# spec-example: idd-pr-hitl-modes / checks that never started
# spectra-scenario: idd-pr-hitl-modes / GitHub never started the only check that did not pass / checks that never started
# #888, #900: a check that GitHub never started is told apart from one that failed. fixtures/real-job-*.json are recorded
# answers of this repository's CI (2026-12); the billing sentence is the one quoted in #888, recorded nowhere.
job_answer() { # fixture check-name job-id [conclusion] [sentence] [python on j, the job, and a, its annotations] → what GitHub says about that job of commit $SHA
  python3 - "$FX/real-job-$1.json" "$S/gh" "$SHA" "$2" "$3" "${4:-}" "${5:-}" "${6:-pass}" <<'EOF'
import json, sys
src, out, sha, name, jid, conclusion, said, change = sys.argv[1:9]
d = json.load(open(src)); j, a = d["job"], d["annotations"]
j.update(id=int(jid), run_id=600 + int(jid) % 10, name=name, head_sha=sha, check_run_url=f"https://api.github.com/repos/o/r/check-runs/{jid}")
if conclusion:
    j["conclusion"] = conclusion
if said:
    a[0]["message"] = said
exec(change)
json.dump(j, open(f"{out}/job-{jid}.json", "w")); json.dump(a, open(f"{out}/annotations-{jid}.json", "w"))
EOF
}
checks() { # answer-number exit-code name:bucket[:job-id]… → one answer of `gh pr checks`; the run of job 51 is 601
  python3 - "$S/gh" "$@" <<'EOF'
import json, sys
d, k, rc = sys.argv[1:4]
rows = []
for row in sys.argv[4:]:
    name, bucket, jid = (row.split(":") + [""])[:3]
    rows.append({"name": name, "bucket": bucket, "event": "pull_request",
                 "link": f"https://github.com/o/r/actions/runs/{600 + int(jid) % 10}/job/{jid}" if jid else "https://example.test/x"})
json.dump(rows, open(f"{d}/checks-{k}.json", "w")); open(f"{d}/checks.rc", "w").write(rc)
EOF
}
earlier() { # name:conclusion:job-id[:status]… → check runs of $SHA that the newest run of the same name hides from `gh pr checks`
  python3 - "$S/gh/earlier-runs.json" "$SHA" "$@" <<'EOF'
import json, sys
path, sha = sys.argv[1:3]
rows = []
for row in sys.argv[3:]:
    name, ended, jid, status = (row.split(":") + ["completed"])[:4]
    rows.append({"id": int(jid), "name": name, "head_sha": sha, "status": status, "conclusion": ended or None,
                 "details_url": f"https://github.com/o/r/actions/runs/{600 + int(jid) % 10}/job/{jid}"})
json.dump(rows, open(path, "w"))
EOF
}
again() { job_answer ran-and-failed "$1" "$2" "${3:-success}" "" "j['run_attempt'] = ${4:-2}"; }   # name job-id [conclusion] [attempt] → a job of a later attempt
wf_run() { # job-id number [workflow] [event] [branch] → what GitHub says about the workflow run of that job
  printf '{"id": %d, "name": "tests", "workflow_id": %d, "run_number": %d, "event": "%s", "head_branch": "%s", "head_sha": "%s"}\n' \
    "$((600 + $1 % 10))" "${3:-70}" "$2" "${4:-pull_request}" "${5:-topic}" "$SHA" > "$S/gh/run-$((600 + $1 % 10)).json"
}
local_gate() { echo "$1" > "$S/gh/ci-gate-local-status.rc"; echo "$2" > "$S/gh/ci-gate-local.rc"; }   # exit of `status` and of `run`, both with --mode local
local_runs() { calls_with "\"ci-gate\", \"run\", \"--commit\", \"$SHA\", \"--cwd\", .*\"--mode\", \"local\""; }
pr_scenario idle-no-command; job_answer not-acquired bash32 51; checks 1 1 suites:pass:52 bash32:cancel:51; run_stage
stop_case "never started, no ci.command" "did not start: bash32 (GitHub: $NOT_ACQUIRED)"
assert_grep "never started, no ci.command: how to run it again" "run them again: gh run rerun 601 --failed --repo o/r" "$(printf '%s' "$OUT" | field reason)"
assert_grep "never started, no ci.command: how to let local CI decide" "set ci.command in .claude/.idd/local.json" "$(printf '%s' "$OUT" | field reason)"
assert_eq "never started, no ci.command: not called failed" 0 "$(printf '%s' "$OUT" | field reason | grep -c 'failed: bash32')"
assert_eq "never started, no ci.command: the stage can run again without a person's word" anytime "$(printf '%s' "$OUT" | field rerun)"
assert_eq "never started, no ci.command: no failure is recorded for the commit" "[]" "$(state_val 'st.get("ci_failures") or []')"
assert_eq "never started, no ci.command: the gate runs no command" 0 "$(local_runs)"
checks 1 0 suites:pass:52 bash32:pass:53; rm -f "$S/gh/checks.count"; retry_stage
merged_status "never started, run again on GitHub and passed: merged without --retry yes"
pr_scenario idle-local-pass; job_answer not-acquired bash32 51; checks 1 1 suites:pass:52 bash32:cancel:51; local_gate 0 0; run_stage
merged_status "never started, local CI passes"
assert_eq "never started, local CI passes: it ran on the verified commit" 1 "$(local_runs)"
assert_eq "never started, local CI passes: the result says why" "the remote checks did not start: bash32 (GitHub: $NOT_ACQUIRED); the local CI gate decided in their place and passed" "$(printf '%s' "$OUT" | field ci)"
assert_eq "never started, local CI passes: the check is listed with the reason" "['bash32 (did not start; GitHub: $NOT_ACQUIRED)']" "$(printf '%s' "$OUT" | field remote_ci_failed)"
assert_eq "never started, local CI passes: local_ci" pass "$(printf '%s' "$OUT" | field local_ci)"
pr_scenario idle-billing; job_answer not-acquired test 51 failure "$BILLING"; job_answer not-acquired lint 52 failure "$BILLING"; checks 1 1 test:fail:51 lint:fail:52; run_stage
stop_case "never started for a failed payment (failure, not cancelled)" "did not start: test (GitHub: The job was not started because recent account payments have failed or your spending limit needs to be increased), lint (GitHub: "
assert_grep "a failed payment: put right first, then one command for each workflow run" "put right what GitHub names, then run them again: gh run rerun 601 --failed --repo o/r; gh run rerun 602 --failed --repo o/r; or set" "$(printf '%s' "$OUT" | field reason)"
local_gate 0 0; rm -f "$S/gh/checks.count"; retry_stage; merged_status "a failed payment, local CI passes"
for rc in 1 2 3 4 10; do
  pr_scenario "idle-local-$rc"; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; local_gate 0 "$rc"; run_stage
  stop_case "never started, the local CI gate exits $rc" "the local CI gate ran in their place and ended with"
  assert_grep "never started, the local CI gate exits $rc: the command to see it" "run --commit ${SHA:0:7} --mode local" "$(printf '%s' "$OUT" | field reason)"
  case "$rc" in 1|2) want=person ;; *) want=anytime ;; esac
  assert_eq "never started, the local CI gate exits $rc: rerun" "$want" "$(printf '%s' "$OUT" | field rerun)"
done
pr_scenario idle-status-error; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; local_gate 4 0; run_stage
stop_case "never started, the gate cannot read its configuration" "the local CI gate cannot take their place (error, exit 4)"
pr_scenario idle-and-failed; job_answer not-acquired bash32 51; job_answer ran-and-failed suites 52; checks 1 1 bash32:cancel:51 suites:fail:52; local_gate 0 0; run_stage
stop_case "one never started, one really failed" "failed: suites; did not start: bash32 (GitHub: $NOT_ACQUIRED)"
assert_eq "one never started, one really failed: no fallback" 0 "$(local_runs)"
assert_eq "one never started, one really failed: a person asks for another try" "person ['failed: suites']" "$(printf '%s' "$OUT" | field rerun) $(state_val '[c["result"] for c in st["ci_failures"]]')"
pr_scenario idle-then-failed; job_answer not-acquired bash32 51; job_answer ran-and-failed suites 52; local_gate 0 0
checks 1 8 bash32:cancel:51 suites:pending:52; checks 2 1 bash32:cancel:51 suites:fail:52; CI_TIMEOUT=60 run_stage
stop_case "never started while another check is still running, which then fails" "failed: suites"
assert_eq "still running, then fails: no fallback" 0 "$(local_runs)"
assert_eq "still running, then fails: a job is read once" 1 "$(calls_with 'actions/jobs/51')"
pr_scenario idle-pending; job_answer not-acquired bash32 51; checks 1 8 bash32:cancel:51 suites:pending:52; local_gate 0 0; run_stage
stop_case "never started, and another check does not end" "pending: suites; did not start: bash32"
assert_eq "another check does not end: no fallback" 0 "$(local_runs)"
pr_scenario idle-strange; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51 odd:stale:52; local_gate 0 0; run_stage
stop_case "never started, and another check in an unknown state" "odd (stale)"
# every doubt counts as a check that failed: name|fixture|conclusion|sentence|python on the job and its annotations
while IFS='|' read -r what fixture conclusion said change <&3; do
  pr_scenario "doubt-${what//[^a-z]/-}"; job_answer "$fixture" bash32 51 "$conclusion" "$said" "$change"; checks 1 1 bash32:cancel:51; local_gate 0 0; run_stage
  stop_case "$what" "failed: bash32"
  assert_eq "$what: no fallback" 0 "$(local_runs)"
done 3<<'EOF'
cancelled by a person while it ran|cancelled-by-a-person
cancelled by a person before any step|not-acquired||The run was canceled by @someone.
cancelled for a newer run before any step|not-acquired||Canceling since a higher priority waiting request for tests-7 exists
no step and no annotation|not-acquired|||a.clear()
the sentence in the middle of another|not-acquired||Error: The job was not started because of x
a step ran although an annotation says not started|not-acquired|||j["steps"] = [{"name": "Set up job", "conclusion": "success"}]
no steps field|not-acquired|||del j["steps"]
steps is null|not-acquired|||j["steps"] = None
a job of another commit|not-acquired|||j["head_sha"] = "0" * 40
a job of another name|not-acquired|||j["name"] = "other"
a job of another workflow run|not-acquired|||j["run_id"] = 7
a job with another id than the link|not-acquired|||j["id"] = 9
a job whose conclusion is not the one of the check|not-acquired|failure
a job that has not ended|not-acquired|||j["status"] = "in_progress"
a job with another check run|not-acquired|||j["check_run_url"] = "https://api.github.com/repos/o/r/check-runs/9"
the job is no object|not-acquired|||j = [j]
an annotation without text|not-acquired|||a[0]["message"] = None
EOF
# spec-example: idd-pr-hitl-modes / GitHub does not answer about a check
# spectra-scenario: idd-pr-hitl-modes / GitHub does not answer about a job that did not start / GitHub does not answer about a check
# A read that fails says nothing about the commit: the stage stops, records no failure of it, and can run again by itself.
not_recorded() { # name reason-substring
  stop_case "$1" "$2"
  assert_eq "$1: the local gate does not run, nothing is recorded, the stage can run again" "0 anytime []" "$(local_runs) $(printf '%s' "$OUT" | field rerun) $(state_val 'st.get("ci_failures") or []')"
}
pr_scenario doubt-no-annotations; job_answer not-acquired bash32 51; rm "$S/gh/annotations-51.json"; checks 1 1 bash32:cancel:51; local_gate 0 0; run_stage
not_recorded "annotations that cannot be read" "not known: bash32 (whether its job started cannot be read: gh: Not Found (HTTP 404))"
while IFS='|' read -r code said hint <&3; do
  pr_scenario "unread-$code-${said//[^A-Za-z]/-}"; job_answer not-acquired bash32 51; rm "$S/gh/job-51.json"; echo "gh: $said (HTTP $code)" > "$S/gh/job-51.err"; checks 1 1 bash32:cancel:51; local_gate 0 0; run_stage
  not_recorded "GitHub answers $code ($said)" "not known: bash32 (whether its job started cannot be read: gh: $said (HTTP $code))"
  assert_eq "GitHub answers $code ($said): whether the reason sends the person to the token" "$hint" "$(printf '%s' "$OUT" | field reason | grep -c "check that the token of gh may read Actions and Checks")"
done 3<<'EOF'
403|Resource not accessible by integration|1
404|Not Found|1
403|API rate limit exceeded for user ID 1.|0
502|Server Error|0
EOF
pr_scenario doubt-no-job; job_answer not-acquired bash32 51; rm "$S/gh/job-51.json"; checks 1 1 bash32:cancel:51; local_gate 0 0; run_stage
not_recorded "a job that cannot be read" "not known: bash32 (whether its job started cannot be read: gh: Not Found (HTTP 404))"
job_answer not-acquired bash32 51; rm -f "$S/gh/checks.count"; retry_stage; merged_status "a job that could not be read, and says at the next try that it never started: no word of a person is needed"
pr_scenario unread-and-failed; job_answer not-acquired bash32 51; rm "$S/gh/job-51.json"; job_answer ran-and-failed suites 52; checks 1 1 bash32:cancel:51 suites:fail:52; local_gate 0 0; run_stage
stop_case "one job cannot be read, and one check failed" "failed: suites; not known: bash32 (whether its job started cannot be read: gh: Not Found (HTTP 404))"
assert_eq "one job cannot be read, and one check failed: only the failure is recorded" "person ['failed: suites']" "$(printf '%s' "$OUT" | field rerun) $(state_val '[c["result"] for c in st["ci_failures"]]')"
pr_scenario unread-local-mode; ci_gate 0; job_answer not-acquired bash32 51; rm "$S/gh/job-51.json"; checks 1 1 bash32:cancel:51; run_stage
merged_status "local mode: a job that cannot be read"
assert_eq "local mode: it is listed, and not as failed" "['bash32 (whether its job started cannot be read: gh: Not Found (HTTP 404))']" "$(printf '%s' "$OUT" | field remote_ci_failed)"
pr_scenario doubt-short; echo '[{"name": "test", "bucket": "fail", "event": "pull_request", "startedAt": "2026-12-23T00:00:00Z", "completedAt": "2026-12-23T00:00:02Z", "link": "https://example.test/x"}]' > "$S/gh/checks-1.json"; local_gate 0 0; run_stage
stop_case "a check that took two seconds, and no job to look at" "failed: test"
for link in "https://github.com/x/y/actions/runs/601/job/51" "https://github.com/o/r/actions/runs/601/job/51?x" "https://github.com/o/r/runs/51" "https://example.test/o/r/actions/runs/601/job/51"; do
  pr_scenario "doubt-link-${link//[^a-z0-9]/-}"; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; local_gate 0 0
  python3 -c 'import json,sys; p=sys.argv[1]; c=json.load(open(p)); c[0]["link"]=sys.argv[2]; json.dump(c, open(p,"w"))' "$S/gh/checks-1.json" "$link"; run_stage
  stop_case "a check that links to $link" "failed: bash32"
done
pr_scenario doubt-status; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; local_gate 0 0
python3 -c 'import json,sys; p=sys.argv[1]; c=json.load(open(p)); c[0]["event"]=""; json.dump(c, open(p,"w"))' "$S/gh/checks-1.json"; run_stage
stop_case "a commit status that links to such a job" "failed: bash32"
pr_scenario idle-said; job_answer not-acquired bash32 51 "" 'The job was not started because of @someone [x](https://example.test) closes #7'; checks 1 1 bash32:cancel:51; run_stage
stop_case "only the plain words of an annotation are passed on" "(GitHub: The job was not started because of);"
# spec-example: idd-pr-hitl-modes / what the newest run of a check hides
# spectra-scenario: idd-pr-hitl-modes / A rerun that never started hides a failure / what the newest run of a check hides
# `gh pr checks` lists the newest run of each check: the failure that somebody ran it again for is only in the list of
# every check run of the commit. what|earlier runs|further checks of `gh pr checks`|what the reason says
while IFS='|' read -r what before more reason <&3; do
  pr_scenario "hidden-${what//[^a-z]/-}"; job_answer not-acquired bash32 51; job_answer not-acquired bash32 41; job_answer ran-and-failed bash32 42; job_answer ran-and-failed deploy 43
  [ "$before" != bash32:cancelled:48 ] || echo 'pages[0]["check_runs"][1]["details_url"] = "https://github.com/o/r/actions/runs/601/job/41"' > "$S/gh/check-runs.py"   # 41 never started
  checks 1 1 bash32:cancel:51 $more; earlier $before; local_gate 0 0; run_stage
  stop_case "$what" "$reason"
  assert_eq "$what: no fallback" 0 "$(local_runs)"
  assert_eq "$what: a person asks for another try" person "$(printf '%s' "$OUT" | field rerun)"
done 3<<'EOF'
an earlier run failed|bash32:failure:42||failed: bash32 (an earlier run of it ended with failure)
an earlier run failed, on the second page|bash32:cancelled:41 suites:success:44 lint:success:45 bash32:failure:42|suites:pass:52 lint:pass:53|failed: bash32 (an earlier run of it ended with failure)
an earlier run was cancelled by a person|bash32:cancelled:42||failed: bash32 (an earlier run of it ended with cancelled)
an earlier run timed out|bash32:timed_out:44||failed: bash32 (an earlier run of it ended with timed_out)
an earlier run ended without a conclusion|bash32::44||failed: bash32 (an earlier run of it ended with None)
an earlier run whose link names the job of another run|bash32:cancelled:48||failed: bash32 (an earlier run of it ended with cancelled)
a check that is skipped now failed before|deploy:failure:43|deploy:skipping:52|failed: deploy (an earlier run of it ended with failure); did not start: bash32
a check that is not listed any more failed|deploy:failure:43||failed: deploy (an earlier run of it ended with failure); did not start: bash32
EOF
pr_scenario hidden-unread; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; earlier bash32:failure:49; local_gate 0 0; run_stage
not_recorded "an earlier run whose job cannot be read" "not known: bash32 (its earlier runs cannot be read: gh: Not Found (HTTP 404))"
pr_scenario hidden-none; job_answer not-acquired bash32 51; job_answer not-acquired bash32 41; job_answer ran-and-failed suites 42; again suites 52; checks 1 1 bash32:cancel:51 suites:pass:52
earlier bash32:cancelled:41 bash32:success:43 bash32:skipped:44 bash32:neutral:45 suites:failure:42; local_gate 0 0; run_stage
merged_status "earlier runs that never started or passed, and a failed check that passed when it was run again"
assert_eq "earlier runs that never started: every check run is asked for" "$(calls_with '/check-runs?')" "$(calls_with "commits/$SHA/check-runs?filter=all&per_page=100")"
pr_scenario hidden-real; job_answer not-acquired bash32 51; job_answer not-acquired bash32 41; checks 1 1 bash32:cancel:51 swift-macos:pass:52; local_gate 0 0   # recorded answers: attempt 1 of swift-macos failed, attempt 2 passed; bash32 never started, twice
real_runs() { python3 - "$FX/real-check-runs-all.json" "$S/gh/check-runs.py" "$SHA" "$1" <<'EOF'
import json, sys
src, out, sha, change = sys.argv[1:5]
text = open(src).read()
runs = json.loads(text)["check_runs"]
for check, ids in ("bash32", (51, 41)), ("swift-macos", (52, 42)):   # the jobs of the scenario
    for new, r in zip(ids, [r for r in runs if r["name"] == check]):
        r.update(id=new, details_url=f"https://github.com/o/r/actions/runs/{600 + new % 10}/job/{new}")
for new, j in zip((52, 42), json.load(open(src.replace("check-runs-all", "jobs-of-a-rerun")))["jobs"]):   # their run_attempt is 2 and 1
    j.update(id=new, run_id=602, head_sha=sha)
    json.dump(j, open(out.replace("check-runs.py", f"job-{new}.json"), "w"))
for r in runs:
    r["head_sha"] = sha
exec(change)
open(out, "w").write(f"pages = [json.loads({json.dumps(json.dumps({'total_count': len(runs), 'check_runs': runs}))})]\n")
EOF
}
real_runs pass; run_stage; merged_status "the recorded check runs of a commit whose run was started twice"
real_runs '[r for r in runs if r["name"] == "swift-macos"][0]["conclusion"] = "skipped"'
python3 -c 'import json,sys; p=sys.argv[1]; c=json.load(open(p)); c[1]["bucket"]="skipping"; json.dump(c, open(p,"w"))' "$S/gh/checks-1.json"
rm -f "$C/.claude/.idd/state/idd-all-result-7.json" "$S/gh/checks.count"; init_state PR; : > "$S/gh/calls.log"; run_stage
stop_case "the same commit, had swift-macos been skipped on its second attempt" "failed: swift-macos (an earlier run of it ended with failure)"
# spec-example: idd-pr-hitl-modes / what a pass of the same name clears
# spectra-scenario: idd-pr-hitl-modes / A pass hides a job of the same name / what a pass of the same name clears
# `gh pr checks` lists one entry for each name, workflow name and event: a job that passed can hide another job of the name.
# The listed `build` is job 52 (workflow run 602, attempt 1 unless a row says so); job 42 is of the same run, 43 of run 603.
# what|other runs of the name|the jobs and runs, as commands|reason of the stop, or merged
while IFS='|' read -r what before setup want <&3; do
  pr_scenario "twin-${what//[^a-z]/-}"; job_answer not-acquired bash32 51; again build 52 success 1; again build 42 failure 1; again build 43 failure 1
  wf_run 52 9; wf_run 43 8; checks 1 1 bash32:cancel:51 build:pass:52; earlier $before; local_gate 0 0; eval "$setup"; run_stage
  if [ "$want" = merged ]; then merged_status "$what"; assert_eq "$what: only bash32 did not start" 0 "$(printf '%s' "$OUT" | field ci | grep -c build)"; continue; fi
  if [ "$want" = unread ]; then not_recorded "$what" "not known: bash32 (its earlier runs cannot be read: "; continue; fi
  stop_case "$what" "$want"
  assert_eq "$what: no fallback" 0 "$(local_runs)"
done 3<<'EOF'
a job of the same attempt failed|build:failure:42||failed: build (another run of that name ended with failure); did not start: bash32
a job of the same attempt timed out|build:timed_out:42||failed: build (another run of that name ended with timed_out)
it failed, and passed in a later attempt|build:failure:42|again build 52|merged
it passed first and failed in a later attempt|build:failure:42|again build 42 failure|failed: build (another run of that name ended with failure)
two failed, and one of them passed in the later attempt|build:failure:42 build:failure:62 build:failure:72|again build 52; again build 62 failure 1; again build 72 failure 2|failed: build (another run
two failed, and only one is in the later attempt|build:failure:42 build:failure:62|again build 52; again build 62 failure 1|failed: build (another run
one of two failed, and one is skipped in the later attempt|build:failure:42 build:success:62 build:skipped:72|again build 52; again build 62 success 1; again build 72 skipped|failed: build (another run
two failed, and both passed in the later attempt|build:failure:42 build:failure:62 build:success:72|again build 52; again build 62 failure 1; again build 72|merged
it failed in an older run of the workflow|build:failure:43||merged
it failed in a newer run of the workflow|build:failure:43|wf_run 43 10|failed: build (another run
two failed in the older run, and the newer one has one|build:failure:43 build:failure:63|again build 63 failure 1|failed: build (another run
it failed in another workflow with the same name|build:failure:43|wf_run 43 8 71|failed: build (another run
it failed in a run for another event|build:failure:43|wf_run 43 8 70 push|failed: build (another run
it failed in a run for another branch|build:failure:43|wf_run 43 8 70 pull_request other|failed: build (another run
the other workflow run cannot be read|build:failure:43|rm "$S/gh/run-603.json"|unread
the workflow run says nothing of its workflow|build:failure:43|echo '{"id": 603}' > "$S/gh/run-603.json"; echo '{"id": 602}' > "$S/gh/run-602.json"|failed: build (another run
the workflow run is of another commit|build:failure:43|sed -i.bak "s/$SHA/0/" "$S/gh/run-603.json"|failed: build (another run
the job that failed cannot be read|build:failure:42|again build 52; rm "$S/gh/job-42.json"|unread
the job that passed cannot be read|build:failure:42|rm "$S/gh/job-52.json"|unread
the job that passed has no attempt|build:failure:42|job_answer ran-and-failed build 52 success "" 'del j["run_attempt"]'|failed: build (another run
the job that passed has another name|build:failure:42|job_answer ran-and-failed other 52 success "" 'j["run_attempt"] = 2'|failed: build (another run
the job that failed is of another repository|build:failure:42|again build 52; echo 'pages[-1]["check_runs"][-1]["details_url"] = "https://github.com/x/y/actions/runs/602/job/42"' > "$S/gh/check-runs.py"|failed: build (another run
the run that failed is of no job|build:failure:42|again build 52; echo 'pages[-1]["check_runs"][-1]["details_url"] = "https://example.test/x"' > "$S/gh/check-runs.py"|failed: build (another run
a job of the same attempt is still running|build::42:in_progress||still waiting after 0 minute(s): pending: build; did not start: bash32
EOF
pr_scenario twin-idle; job_answer not-acquired bash32 51; again build 52 success 1; job_answer not-acquired build 42; checks 1 1 bash32:cancel:51 build:pass:52; earlier build:cancelled:42; run_stage
stop_case "a job of the same attempt never started" "did not start: bash32 (GitHub: $NOT_ACQUIRED), build (GitHub: $NOT_ACQUIRED)"
assert_grep "a job of the same attempt never started: both workflow runs are run again" "gh run rerun 601 --failed --repo o/r; gh run rerun 602 --failed --repo o/r" "$(printf '%s' "$OUT" | field reason)"
local_gate 0 0; rm -f "$S/gh/checks.count"; retry_stage; merged_status "a job of the same attempt never started, local CI passes"
assert_eq "a job of the same attempt never started: the result names it" "['bash32 (did not start; GitHub: $NOT_ACQUIRED)', 'build (did not start; GitHub: $NOT_ACQUIRED)']" "$(printf '%s' "$OUT" | field remote_ci_failed)"
pr_scenario twin-idle-cleared; job_answer not-acquired bash32 51; again build 52; job_answer not-acquired build 42; checks 1 1 bash32:cancel:51 build:pass:52; earlier build:cancelled:42; local_gate 0 0; run_stage
merged_status "a job that never started, and passed in a later attempt"
assert_eq "it passed in a later attempt: it is not named" 0 "$(printf '%s' "$OUT" | field ci | grep -c build)"
# the list of every check run cannot be read, or is not whole: python on its pages
while IFS='|' read -r what change <&3; do
  pr_scenario "history-${what//[^a-z]/-}"; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51 suites:pass:52; earlier suites:success:44; local_gate 0 0
  if [ "$change" = rc ]; then echo 1 > "$S/gh/check-runs.rc"; else echo "$change" > "$S/gh/check-runs.py"; fi; run_stage
  not_recorded "the list of check runs: $what" "not known: bash32 (its earlier runs cannot be read: "
done 3<<'EOF'
gh fails after the first page|rc
fewer runs than its count|pages.pop()
no count|[p.pop("total_count") for p in pages]
no list|pages = [{"total_count": 3}]
empty|pages = [{"total_count": 0, "check_runs": []}]
without the job of the check|pages = [{"total_count": 1, "check_runs": pages[1]["check_runs"]}]
a run of another commit|pages[1]["check_runs"][0]["head_sha"] = "0" * 40
a run without a name|pages[1]["check_runs"][0]["name"] = None
one run twice|pages[1]["check_runs"] = pages[0]["check_runs"][:1]
EOF
pr_scenario history-once; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51 suites:pass:52; local_gate 0 0; echo 1 > "$S/gh/check-runs.rc"; run_stage
rm "$S/gh/check-runs.rc"; rm -f "$S/gh/checks.count"; retry_stage; merged_status "the list of check runs could not be read once, and shows no failure at the next try"
pr_scenario hidden-going; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; earlier bash32::42:in_progress; local_gate 0 0; run_stage
stop_case "an earlier run of the check has not ended" "still waiting after 0 minute(s): pending: bash32; did not start: bash32"
assert_eq "an earlier run has not ended: no failure is recorded" "anytime []" "$(printf '%s' "$OUT" | field rerun) $(state_val 'st.get("ci_failures") or []')"
pr_scenario hidden-failed-and-going; job_answer not-acquired bash32 51; job_answer ran-and-failed bash32 42; checks 1 1 bash32:cancel:51; earlier bash32:failure:42 bash32::43:in_progress; local_gate 0 0; run_stage
stop_case "an earlier run failed, and one that is still going will decide" "pending: bash32; did not start: bash32"
pr_scenario hidden-going-ends; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; earlier bash32:success:42; local_gate 0 0
echo 'open(d + "/looks", "a").write("x"); pages[0]["check_runs"][1].update({"status": "in_progress", "conclusion": None} if len(read("looks")) == 1 else {})' > "$S/gh/check-runs.py"; CI_TIMEOUT=60 run_stage
merged_status "an earlier run that is still going is looked at again, although the newest runs are the same"
pr_scenario hidden-rerun-going; job_answer not-acquired bash32 51; job_answer ran-and-failed suites 42; again suites 52; earlier suites:failure:42; local_gate 0 0
checks 1 8 bash32:cancel:51 suites:pending:52; checks 2 1 bash32:cancel:51 suites:pass:52; CI_TIMEOUT=60 run_stage
merged_status "a check that failed is being run again: its new run decides"
# what this stage recorded itself: the check runs of the first attempt are gone from GitHub's list
seen_scenario() { # name result of the recorded failure
  pr_scenario "$1"; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51 suites:pass:52; local_gate 0 0
  python3 -c 'import json,sys; p=sys.argv[1]; st=json.load(open(p)); st["ci_failures"]=[{"sha": sys.argv[2], "result": sys.argv[3], "at": st["created_at"]}]; json.dump(st, open(p,"w"))' "$C/.claude/.idd/state/idd-all-run-7.json" "$SHA" "$2"
  run_stage; retry_stage --retry yes   # the first call judges the report and stops: this commit failed already
}
for result in "failed: bash32" "failed: a, bash32, b" "failed: bash32 (an earlier run of it ended with failure)"; do
  seen_scenario "seen-${result//[^a-z0-9]/-}" "$result"; stop_case "recorded before: $result" "failed: bash32 (an earlier run of it ended with a failure that this run recorded)"
  assert_eq "recorded before: $result: no fallback" 0 "$(local_runs)"
done
for result in "failed: suites" "failed: bash32-full" "timeout"; do
  seen_scenario "unseen-${result//[^a-z0-9]/-}" "$result"; merged_status "recorded before, not of this check: $result"
done
seen_scenario seen-local-mode "failed: bash32"; ci_gate 0; rm -f "$S/gh/checks.count"; retry_stage --retry yes; merged_status "recorded before, and the mode is local now"
assert_eq "recorded before, and the mode is local now: listed as failed" "['bash32 (an earlier run of it ended with a failure that this run recorded)']" "$(printf '%s' "$OUT" | field remote_ci_failed)"
pr_scenario seen-then-pending; job_answer not-acquired bash32 51; checks 1 8 bash32:cancel:51 suites:pending; checks 2 0 bash32:cancel:51 suites:pass; local_gate 0 0
python3 -c 'import json,sys; p=sys.argv[1]; st=json.load(open(p)); st["ci_failures"]=[{"sha": sys.argv[2], "result": "failed: suites", "at": st["created_at"]}]; json.dump(st, open(p,"w"))' "$C/.claude/.idd/state/idd-all-run-7.json" "$SHA"
run_stage; OUT=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" run --cwd "$C" --repo $REPO --issue $N --ci-timeout 60 --ci-grace 0 --retry yes 2>"$S/err"); RC=$?
merged_status "recorded before, and it is running again: its new result decides"
pr_scenario hidden-changed; job_answer not-acquired bash32 51; job_answer ran-and-failed bash32 42; job_answer not-acquired bash32 54; checks 1 1 bash32:cancel:51; checks 2 1 bash32:cancel:54; local_gate 0 0
(earlier bash32:failure:42; mv "$S/gh/earlier-runs.json" "$S/later.json"); printf 'cp "%s" "%s"\n' "$S/later.json" "$S/gh/earlier-runs.json" > "$S/gh/on-ci-gate-local.sh"; run_stage
stop_case "run again and failed, and again and never started, while the local gate ran" "the remote checks have changed since (failed: bash32 (an earlier run of it ended with failure))"
pr_scenario hidden-local-mode; ci_gate 0; job_answer not-acquired bash32 51; job_answer ran-and-failed bash32 42; checks 1 1 bash32:cancel:51; earlier bash32:failure:42; run_stage
merged_status "local mode: a check that failed before its newest run did not start"
assert_eq "local mode: it is listed as failed" "['bash32 (an earlier run of it ended with failure)']" "$(printf '%s' "$OUT" | field remote_ci_failed)"
# a job whose `needs` never started is skipped: it is named, and is told from the skipped jobs of other workflow runs only
pr_scenario idle-skipped; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51 deploy:skipping:61 other:skipping:52 app:skipping; run_stage
stop_case "a job skipped beside one that never started" "did not start: bash32 (GitHub: $NOT_ACQUIRED); skipped, perhaps because of that: deploy, app; no step of them ran"
local_gate 0 0; rm -f "$S/gh/checks.count"; retry_stage; merged_status "a job skipped beside one that never started, local CI passes"
assert_eq "a skipped job is named in the result" "the remote checks did not start: bash32 (GitHub: $NOT_ACQUIRED); skipped, perhaps because of that: deploy, app; the local CI gate decided in their place and passed" "$(printf '%s' "$OUT" | field ci)"
# spec-example: idd-pr-hitl-modes / GitHub refuses a merge that rests on the local CI gate
# spectra-scenario: idd-pr-hitl-modes / The branch requires a check that never started / GitHub refuses a merge that rests on the local CI gate
pr_scenario idle-refused; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; local_gate 0 0; echo 1 > "$S/gh/merge.rc"; mv "$S/gh/after-merge-1.json" "$S/merged.json"; echo '{"state": "OPEN", "mergeCommit": null}' > "$S/gh/after-merge-1.json"; run_stage
assert_eq "GitHub refuses the merge: stopped, no failure recorded" "stopped refused []" "$(printf '%s' "$OUT" | field status) $(printf '%s' "$OUT" | field merge_attempted) $(state_val 'st.get("ci_failures") or []')"
assert_grep "GitHub refuses the merge: how to run the checks again" "when the branch requires the checks that did not start, run them again: gh run rerun 601 --failed --repo o/r, and run the close stage again" "$(printf '%s' "$OUT" | field reason)"
stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; echo 10 > "$S/gh/ci-gate-status.rc"; echo 1 > "$S/gh/ci-gate-local.rc"; rm "$S/gh/merge.rc" "$S/gh/checks.count"; rm -f "$S/gh/after-merge.count"; mv "$S/merged.json" "$S/gh/after-merge-1.json"; : > "$S/gh/calls.log"; retry_stage
merged_status "the next try uses the pass the gate stored with --mode local"
assert_eq "the next try: the local gate does not run again" 0 "$(local_runs)"
pr_scenario idle-stillopen; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; local_gate 0 0; echo '{"state": "OPEN", "mergeCommit": null}' > "$S/gh/after-merge-1.json"; run_stage
assert_grep "still OPEN after the merge call: how to run the checks again" "run them again: gh run rerun 601 --failed --repo o/r" "$(printf '%s' "$OUT" | field reason)"
pr_scenario idle-stored-other; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; local_gate 0 1; stored_ci "$SHA" pass bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb; run_stage
stop_case "a stored pass of another command does not stand in" "the local CI gate ran in their place and ended with fail"
# what the remote checks say after the local gate ran in their place is read right before the merge
while IFS='|' read -r what rc rows reason <&3; do
  pr_scenario "idle-changed-${what//[^a-z]/-}"; job_answer not-acquired bash32 51; job_answer ran-and-failed bash32 53; checks 1 1 bash32:cancel:51; local_gate 0 0
  checks 2 "$rc" $rows; run_stage
  stop_case "never started, then $what" "$reason"
  assert_grep "never started, then $what: local CI had passed" "decided in their place and passed, but the remote checks have changed since" "$(printf '%s' "$OUT" | field reason)"
  assert_eq "never started, then $what: the stage can run again" anytime "$(printf '%s' "$OUT" | field rerun)"
done 3<<'EOF'
run again and failed|1|bash32:fail:53|(failed: bash32)
run again and still going|8|bash32:pending:54|(pending: bash32)
in an unknown state|1|bash32:stale:54|bash32 (stale)
EOF
pr_scenario idle-changed-unreadable; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; local_gate 0 0; echo 'not json' > "$S/gh/checks-2.json"; run_stage
stop_case "never started, then the checks cannot be read" "(they cannot be read)"
pr_scenario idle-changed-none; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; local_gate 0 0; printf 'rm "%s"\n' "$S/gh/checks-1.json" > "$S/gh/on-ci-gate-local.sh"; run_stage
stop_case "never started, then no check is there any more" "(none is reported any more)"
pr_scenario idle-changed-passed; job_answer not-acquired bash32 51; checks 1 1 bash32:cancel:51; checks 2 0 bash32:pass:54; local_gate 0 0; run_stage
stop_case "never started, then run again and passed" "the remote checks have changed since (did not start then, and reads otherwise now: bash32)"
assert_eq "never started, then run again and passed: the stage can run again, nothing is recorded" "anytime []" "$(printf '%s' "$OUT" | field rerun) $(state_val 'st.get("ci_failures") or []')"
rm -f "$S/gh/checks.count"; mv "$S/gh/checks-2.json" "$S/gh/checks-1.json"; retry_stage; merged_status "the next try reads the remote checks that passed"
pr_scenario idle-changed-needs; job_answer not-acquired setup 51; checks 1 1 setup:cancel:51 tests:skipping:61; checks 2 0 setup:pass:71 tests:skipping:61; local_gate 0 0; run_stage   # `tests` needs `setup` and still reads as in the attempt before
stop_case "run again and passed, and the job that needs it has not started yet" "(did not start then, and reads otherwise now: setup)"
pr_scenario idle-changed-again; job_answer not-acquired bash32 51; job_answer not-acquired bash32 54; checks 1 1 bash32:cancel:51; checks 2 1 bash32:cancel:54; local_gate 0 0; run_stage
stop_case "run again and never started again: another attempt is there" "(did not start then, and reads otherwise now: bash32)"
pr_scenario idle-local-mode; ci_gate 0; job_answer not-acquired bash32 51; job_answer ran-and-failed suites 52; checks 1 1 bash32:cancel:51 suites:fail:52; run_stage
merged_status "local mode: a check that never started and one that failed"
assert_eq "local mode: only the one that never started says so" "['suites', 'bash32 (did not start; GitHub: $NOT_ACQUIRED)']" "$(printf '%s' "$OUT" | field remote_ci_failed)"
assert_eq "local mode: the gate does not run a second time" "1 0" "$(gate_runs) $(local_runs)"
# spec-example: idd-pr-hitl-modes / how long the close stage waits for remote checks
wait_asked() { python3 - "$CS" "$C" "$@" <<'PY'
import importlib.util, sys
sys.argv[0] = "x"
spec = importlib.util.spec_from_file_location("cs", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print(m.remote_wait(sys.argv[2], float(sys.argv[3]) if len(sys.argv) > 3 else None))
PY
}
new_scenario ci-wait; mkdir -p "$C/.claude/.idd"; unset IDD_CI_GATE; export IDD_CLOSE_STAGE_TEST=1
wait_cfg() { printf '%s\n' "$1" > "$C/.claude/.idd/local.json"; }
wait_cfg '{"ci":{"mode":"remote"}}'; assert_eq "no ci.remote_wait_seconds: one hour" 3600.0 "$(wait_asked)"
wait_cfg '{"ci":{"mode":"remote","remote_wait_seconds":5400}}'; assert_eq "ci.remote_wait_seconds 5400" 5400.0 "$(wait_asked)"
assert_eq "--ci-timeout wins over the configuration" 420.0 "$(wait_asked 420)"
stored_ci() { # commit result command-hash [ended-utc] [run id | this | none] → the file the gate leaves beside the run state; the gate now runs the command whose hash is aaa…
  python3 -c '
import json, os, sys, time
path, commit, result, digest, ended, run = sys.argv[1:7]
ended = ended or time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
if run == "this":   # the id of the run whose state init wrote, as the gate reads it when the check starts
    run = json.load(open(os.path.join(os.path.dirname(path), "idd-all-run-7.json")))["run_id"]
json.dump({"commit": commit, "command_sha256": digest, "result": result, "started_utc": ended, "ended_utc": ended,
           "run_ids": [] if run == "none" else [run]}, open(path, "w"))
' "$C/.claude/.idd/state/idd-ci-gate-$SHA.json" "$1" "$2" "$3" "${4:-}" "${5:-this}"
  echo aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa > "$S/gh/ci-gate.hash"
}
gate_runs() { calls_with '"ci-gate", "run"'; }
pr_scenario ci-stored-pass; ci_gate 1; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; run_stage
merged_case "a stored pass for this commit and command"
assert_eq "stored pass: the gate is not run again" "0" "$(gate_runs)"
assert_eq "stored pass: the gate is asked what it would run now" "1" "$(calls_with '"ci-gate", "status", "--cwd"')"
assert_eq "stored pass: the remote checks are read once, as after a local pass" "1" "$(calls_with '"pr", "checks"')"
pr_scenario ci-stored-other-commit; ci_gate 0; stored_ci 0000000000000000000000000000000000000000 pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; run_stage
merged_case "a stored pass that names another commit"; assert_eq "another commit: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-other-command; ci_gate 0; stored_ci "$SHA" pass bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb; run_stage
merged_case "a stored pass of another command"; assert_eq "another command: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-fail; ci_gate 0; stored_ci "$SHA" fail aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; run_stage
merged_case "a stored fail, and the gate now passes"; assert_eq "stored fail: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-fail-still; ci_gate 1; stored_ci "$SHA" fail aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; run_stage
stop_case "a stored fail, and the gate fails again" "guardrail 2 (CI)"
pr_scenario ci-stored-old; ci_gate 0; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa 2020-01-01T00:00:00Z; run_stage
merged_case "a stored pass from before this run began"; assert_eq "from before the run: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-future; ci_gate 0; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa 2999-01-01T00:00:00Z; run_stage
merged_case "a stored pass dated in the future"; assert_eq "future date: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-unparsable; ci_gate 0; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; echo '{not json' > "$C/.claude/.idd/state/idd-ci-gate-$SHA.json"; run_stage
merged_case "a stored result that does not parse"; assert_eq "unparsable: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-link; ci_gate 0; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; mv "$C/.claude/.idd/state/idd-ci-gate-$SHA.json" "$S/elsewhere.json"; ln -s "$S/elsewhere.json" "$C/.claude/.idd/state/idd-ci-gate-$SHA.json"; run_stage
merged_case "a stored result behind a link"; assert_eq "link: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-status-3; ci_gate 3; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; echo 3 > "$S/gh/ci-gate-status.rc"; run_stage
stop_case "a stored pass, but no command is configured now" "guardrail 2 (CI)"; assert_eq "no command now: the gate runs and decides" "1" "$(gate_runs)"
pr_scenario ci-stored-remote-now; ci_gate 10; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; echo 10 > "$S/gh/ci-gate-status.rc"; run_stage
merged_case "a stored pass, but the mode is remote now"; assert_eq "remote now: the gate is run, and the remote checks decide" "1" "$(gate_runs)"
pr_scenario ci-stored-nohash; ci_gate 0; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; rm "$S/gh/ci-gate.hash"; run_stage
merged_case "status prints no hash"; assert_eq "no hash from status: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-unrecorded; ci_gate 0; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; python3 -c '
import json, sys
st = json.load(open(sys.argv[1])); del st["ci_results"]; json.dump(st, open(sys.argv[1], "w"))
' "$C/.claude/.idd/state/idd-all-run-$N.json"; run_stage
merged_case "a run state that does not record where the gate leaves its result"; assert_eq "place not recorded: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-elsewhere; ci_gate 0; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; python3 -c '
import json, sys
st = json.load(open(sys.argv[1])); st["ci_results"] = "/tmp"; json.dump(st, open(sys.argv[1], "w"))
' "$C/.claude/.idd/state/idd-all-run-$N.json"; run_stage
merged_case "a run state that records another place"; assert_eq "another place: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-other-run; ci_gate 0; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa "" 0123456789abcdef; run_stage
merged_case "a stored pass of a check that another run started"; assert_eq "another run's check: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-no-run; ci_gate 0; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa "" none; run_stage
merged_case "a stored pass that names no run"; assert_eq "no run named: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-stored-list; ci_gate 0; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; echo '["pass"]' > "$C/.claude/.idd/state/idd-ci-gate-$SHA.json"; run_stage
merged_case "a stored result that is not an object"; assert_eq "not an object: the gate runs" "1" "$(gate_runs)"
pr_scenario ci-remote-fail; ci_gate 10; echo '[{"name": "test", "bucket": "fail", "event": "pull_request"}]' > "$S/gh/checks-1.json"; run_stage
stop_case "remote mode: a failed check" "failed: test"
pr_scenario edited-report; python3 - "$S/gh/comments.json" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1])); cs[-1]["updated_at"] = "2099-01-01T00:00:00Z"; json.dump(cs, open(sys.argv[1], "w"))
EOF
run_stage; stop_case "a verify report edited after it was posted (r5 #14)" "edited after it was posted"
pr_scenario hidden-report; echo '{"data":{"node":{"isMinimized":true}}}' > "$S/gh/minimized.json"; run_stage
stop_case "a verify report hidden on GitHub" "hidden on GitHub"
pr_scenario bot-before; others_comment ci-bot Bot -999999; echo '{"permission":"none","role_name":"none"}' > "$S/gh/perm-ci-bot.json"; run_stage
merged_case "a bot comment from before the run (bots exempt in the intent check too, r5 #19)"
pr_scenario foreign; git -C "$C" checkout -q main; echo z > "$C/z.txt"; git -C "$C" add z.txt; git -C "$C" commit -q -m "unrelated local work"
git -C "$C" checkout -q idd/7-x; git -C "$C" rebase -q main; SHA=$(git -C "$C" rev-parse HEAD); pr_fixture "$SHA"
rm "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; run_stage
stop_case "a commit on the PR branch that is not this run's (r5 #23)" "not this run's"
pr_scenario quoted-release $'on:
  "push":
    branches: [main]
jobs:
  r:
    runs-on: x
    steps:
      - run: npm publish
'; run_stage
stop_case "a release workflow with a quoted event key (r5 #1)" "publishes on push"
serious_report() { rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$1" "$2"; python3 - "$S/gh/comments.json" "$3" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1]))
if sys.argv[2] == "high": cs[-1]["body_html"] = cs[-1]["body_html"].replace("<td>LOW</td>", "<td>HIGH</td>")
if sys.argv[2] == "gaps": cs[-1]["body_html"] += "<h3>Process Gaps</h3><ul><li>logic reviewer timed out</li></ul>"
if sys.argv[2] == "codex": cs[-1]["body_html"] = cs[-1]["body_html"].replace("<td>x</td>", "<td>cross-model pass incomplete</td>")
json.dump(cs, open(sys.argv[1], "w"))
EOF
}
pr_scenario high-followup; serious_report "**PASS** — 0 blocking, 0 in-scope fix, 1 follow-up" "Follow-up:x" high; run_stage
stop_case "a HIGH finding filed as Follow-up (r6 #1)" "serious finding"
pr_scenario gaps; serious_report "$PASS_LINE" "" gaps; run_stage; stop_case "a Process Gaps section (r6 #1)" "degraded"
pr_scenario nocodex; serious_report "**PASS** — 0 blocking, 0 in-scope fix, 1 follow-up" "Follow-up:x" codex; run_stage
stop_case "a missing cross-model pass (r6 #8)" "degraded"
# spec-example: idd-pr-hitl-modes / what the close stage does with the Round check line
round_report() { rm -f "$S/gh/comments.json"; ROUND_CHECK="$1" verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; run_stage; }
pr_scenario round-covered; round_report "Round check: cross-model completed; severity 1 / 1 covered"; merged_case "the cross-model seat completed and the severities were compared"
pr_scenario round-failed; round_report "Round check: cross-model not completed (exit 1); severity 1 / 1 covered"; stop_case "6 / 6 reviewers, and the cross-model call failed" "degraded"
pr_scenario round-severity; round_report "Round check: cross-model completed; severity not checked (no FINDING line from codex)"; stop_case "the severities were not compared" "were not compared"
pr_scenario round-none; round_report ""; stop_case "no Round check line" "no readable 'Round check:' line"
pr_scenario on-merge $'on:\n  pull_request:\n    types: [closed]\njobs:\n  r:\n    steps:\n      - run: npm publish\n'; run_stage
stop_case "a release on PR close (r6 #6)" "publishes on push"
pr_scenario nested $'on: push\njobs:\n  r:\n    steps:\n      - uses: ./.github/actions/up\n'; mkdir -p "$C/.github/actions/up" "$C/scripts"
printf 'runs:\n  steps:\n    - run: bash scripts/up.sh\n' > "$C/.github/actions/up/action.yml"; echo 'twine upload dist/*' > "$C/scripts/up.sh"
git -C "$C" add .github scripts; git -C "$C" stash -q; git -C "$C" checkout -q main; git -C "$C" stash pop -q; git -C "$C" commit -q -m actions; git -C "$C" push -q origin main; git -C "$C" checkout -q idd/7-x; git -C "$C" rebase -q main; SHA=$(git -C "$C" rev-parse HEAD); pr_fixture "$SHA"
rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; run_stage
stop_case "workflow to action to script (r6 #2)" "twine upload"
pr_scenario script-change $'on: push\njobs:\n  r:\n    steps:\n      - run: bash scripts/b.sh\n'; mkdir -p "$C/scripts"; echo 'npm publish' > "$C/scripts/b.sh"; git -C "$C" add scripts; work_commit "b (#7)"; pr_fixture "$SHA"
rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; run_stage
stop_case "a change adds publishing to a script a push workflow runs (r6 #13)" "publishes on push"
pr_scenario quoted-decision; diag_fixture diag-layerv; python3 - "$S/gh/comments.json" <<'EOF'
import json, sys
cs = json.load(open(sys.argv[1]))
cs.insert(1, {"id": 90, "html_url": "u", "user": {"login": "me", "type": "User"}, "author_association": "OWNER", "created_at": "2026-02-01T00:00:00Z", "updated_at": "2026-02-01T00:00:00Z", "body": "notes: the marker is <!-- idd:comment type=decision --> here", "body_html": "<p>notes</p>"})
json.dump(cs, open(sys.argv[1], "w"))
EOF
run_stage; stop_case "a quoted decision marker does not answer a record (r6 #15)" "skipped confirmation"
pr_scenario remote-release $'on: push
jobs:
  r:
    uses: someorg/shared/.github/workflows/release.yml@main
'; run_stage
stop_case "a push workflow that calls a workflow in another repository" "another repository"
pr_scenario moved-during-ci; cat > "$S/gh/on-checks.sh" <<EOF
cd "$WORK" && rm -rf mdc && git clone -q "$S/o/r.git" mdc && cd mdc && echo y > h.txt && git add h.txt && git -c user.name=t -c user.email=t@e commit -q -m other && git push -q origin main
EOF
run_stage; stop_case "the default branch moved during the CI wait (r4 #1)" "behind"
pr_scenario slash; init_state PR
IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C/" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")" >/dev/null 2>&1   # Phase 4 judged it
OUT=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" run --cwd "$C/" --repo $REPO --issue $N --ci-timeout 0.5 --ci-grace 0 2>"$S/err"); RC=$?
merged_case "--cwd with a trailing slash (r4 #43)"
pr_scenario crash; OUT=$(IDD_GH=/nonexistent/gh FAKE_GH_DIR="$S/gh" python3 "$CS" run --cwd "$C" --repo $REPO --issue $N 2>/dev/null); RC=$?
assert_eq "gh missing: stopped, not a traceback" "stopped" "$(printf '%s' "$OUT" | field status)"
assert_exit "gh missing: exit" 3 "$RC"

# spec-example: idd-pr-hitl-modes / merging a round by the maintainer's decision
accept_case() { # name severity "verdict" "rows" [stop mode] → a judged round that is not clean, with a Decision after it; REP is the report's id (#641)
  pr_scenario "$1"; rm "$S/gh/comments.json"; SEV="$2" verify_comment me "$SHA" "$(base_of "$SHA")" "$3" "$4"; init_state PR PR no no unattended "${5:-none}"
  REP=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[-1]["id"])' "$S/gh/comments.json"); gate_run; next_run; approve "$REP" "$SHA"
}
approve() { # report commit [quote] [extra html] — a Decision comment after the report; with a report it carries the Merge decision line
  python3 - "$S/gh/comments.json" "$1" "$2" "${3-合併這一份}" "${4:-}" "${WITHOUT:-}" <<'EOF'
import html, json, sys, time
p, rep, sha, quote, extra, more = sys.argv[1:7]; more = more and " " + more   # what follows the commit in that line (#890)
cs = json.load(open(p)); t = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 90000))
line = f"**Merge decision**: merge verify report `{rep}` of commit `{sha}`{more}" if rep else ""
shown = f"<p><strong>Merge decision</strong>: merge verify report <code>{rep}</code> of commit <code>{sha}</code>{more}</p>" if rep else ""
cs.append({"id": 900 + len(cs), "node_id": "IC_d", "html_url": "https://example.test/d", "user": {"login": "me", "type": "User"},
           "author_association": "OWNER", "created_at": t, "updated_at": t,
           "body": f"## 🎯 Decision\n\n> **Original** (2026-12-20)：\n> 「{quote}」\n\n### 決定\nmerge it\n\n{line}\n\n{extra}\n",
           "body_html": f"<h2>🎯 Decision</h2>\n<blockquote>\n<p><strong>Original</strong> (2026-12-20)：<br>\n「{html.escape(quote)}」</p>\n</blockquote>\n<h3>決定</h3>\n<p>merge it</p>\n{shown}\n{extra}"})
json.dump(cs, open(p, "w"))
EOF
}
redo() { python3 -c 'import json,sys; p=sys.argv[1]; c=json.load(open(p)); json.dump(c[:-1], open(p,"w"))' "$S/gh/comments.json"; approve "$@"; }   # another Decision in its place
in_ci() { printf 'python3 - "%s" <<"X"\nimport json, sys\np = sys.argv[1]; cs = json.load(open(p)); %s\njson.dump(cs, open(p, "w"))\nX\n' "$S/gh/comments.json" "$1" > "$S/gh/on-checks.sh"; }   # python on the comments, while the CI wait goes on
accept_run() { retry_stage --accept-report "${1:-$REP}" --max-severity "${2:-MEDIUM}"; }
F1="**FAIL** — 1 blocking"
accept_case accept-medium MEDIUM "$F1" "Blocking:error path"; retry_stage; stop_case "without the flag the round is not merged" "next gave a fix answer"
accept_run; merged_status "a round with one MEDIUM finding, by decision"
assert_eq "the result names the report, the limit and what was set aside" "$REP MEDIUM 2" "$(printf '%s' "$OUT" | python3 -c 'import json,sys; d=json.load(sys.stdin)["merged_by_decision"]; print(d["report"], d["max_severity"], len(d["set_aside"]))')"
assert_output_grep "the squash message says it was a decision" "by the maintainer's decision" "$S/gh/calls.log"
assert_output_grep "… and which rules were set aside" "the fix answer" "$S/gh/calls.log"
accept_case accept-stopmode MEDIUM "$F1" "Blocking:error path" exhaustive-blocking; accept_run; merged_status "with a stop mode that answered fix, by decision"
accept_case accept-high HIGH "$F1" "Blocking:data loss"; accept_run; stop_case "a HIGH finding is above the limit" "above MEDIUM"
accept_case accept-low-limit MEDIUM "$F1" "Blocking:error path"; accept_run "$REP" LOW; stop_case "a MEDIUM finding is above LOW" "above LOW"
accept_case accept-other MEDIUM "$F1" "Blocking:error path"; accept_run 999; stop_case "a report that is not on the issue" "is not on the issue"
accept_case accept-older MEDIUM "$F1" "Blocking:error path"; SEV=MEDIUM verify_comment me "$SHA" "$(base_of "$SHA")" "$F1" "Blocking:another"; gate_run; accept_run; stop_case "a report that is not the newest" "is not the newest verify report"
accept_case accept-rejected MEDIUM "**FAIL** — 1 blocking, 1 rejected" "Blocking:a;Rejected:b"; accept_run; stop_case "a Rejected finding is not set aside" "Rejected"
COVER="1 / 2" accept_case accept-coverage MEDIUM "$F1" "Blocking:error path"; accept_run; merged_status "an incomplete coverage line, by decision"
accept_case accept-ci MEDIUM "$F1" "Blocking:error path"; ci_gate 1; accept_run; stop_case "CI is not set aside" "guardrail 2"
accept_case accept-nodecision MEDIUM "$F1" "Blocking:error path"; python3 -c 'import json,sys; p=sys.argv[1]; c=json.load(open(p)); json.dump(c[:-1], open(p,"w"))' "$S/gh/comments.json"; accept_run
stop_case "no Decision after the report" "no Decision comment"
# spec-example: idd-pr-hitl-modes / which Decision comment approves the merge
accept_case accept-unrelated MEDIUM "$F1" "Blocking:error path"; redo "" ""; accept_run; stop_case "a Decision about something else is no approval" "0 'Merge decision' lines"
accept_case accept-other-report MEDIUM "$F1" "Blocking:error path"; redo 999 "$SHA"; accept_run; stop_case "an approval of another report" "names report 999"
accept_case accept-other-commit MEDIUM "$F1" "Blocking:error path"; redo "$REP" "$(git -C "$C" rev-parse main)"; accept_run; stop_case "an approval of another commit" "names commit"
accept_case accept-short-commit MEDIUM "$F1" "Blocking:error path"; redo "$REP" "$(git -C "$C" rev-parse --short=12 HEAD)"; accept_run; stop_case "an approval with a short commit" "does not read"
accept_case accept-by-url MEDIUM "$F1" "Blocking:error path"; redo "https://example.test/c$REP" "$SHA"; accept_run; merged_status "an approval that names the report by its address"
accept_case accept-noquote MEDIUM "$F1" "Blocking:error path"; redo "$REP" "$SHA" ""; accept_run; stop_case "an approval that quotes nobody" "quotes no words"
accept_case accept-two-lines MEDIUM "$F1" "Blocking:error path"; redo "$REP" "$SHA" "yes" "<p><strong>Merge decision</strong>: do not merge</p>"; accept_run; stop_case "two Merge decision lines" "2 'Merge decision' lines"
accept_case accept-later-decision MEDIUM "$F1" "Blocking:error path"; approve "" ""; accept_run; stop_case "a later Decision takes the approval's place" "0 'Merge decision' lines"
accept_case accept-edited MEDIUM "$F1" "Blocking:error path"; python3 -c 'import json,sys; p=sys.argv[1]; c=json.load(open(p)); c[-1]["updated_at"]="2099-01-01T00:00:00Z"; json.dump(c, open(p,"w"))' "$S/gh/comments.json"; accept_run; stop_case "an approval that was edited" "was edited"
# spectra-scenario: idd-pr-hitl-modes / A verify loop that does not settle / whose Decision approves the merge
decided_by() { python3 -c 'import json,sys; p=sys.argv[1]; c=json.load(open(p)); c[-1]["user"]={"login": sys.argv[2], "type": sys.argv[3]}; c[-1]["author_association"]=sys.argv[4]; json.dump(c, open(p,"w"))' "$S/gh/comments.json" "$@"; }   # login type association → the author of the last comment, the Decision
accept_case accept-app MEDIUM "$F1" "Blocking:error path"; decided_by "app[bot]" Bot NONE; accept_run; stop_case "a Decision by a GitHub App" "is not by a person"
accept_case accept-app-writer MEDIUM "$F1" "Blocking:error path"; decided_by "app[bot]" Bot COLLABORATOR; accept_run; stop_case "… also by one that may write" "is not by a person"
accept_case accept-app-me MEDIUM "$F1" "Blocking:error path"; decided_by me Bot OWNER; accept_run; stop_case "… also by the account of the run, when that is an App" "is not by a person"
accept_case accept-app-later MEDIUM "$F1" "Blocking:error path"; approve "" ""; decided_by "app[bot]" Bot NONE; accept_run; stop_case "a later Decision by an App: the approval before it does not stand" "is not by a person"
accept_case accept-app-ci MEDIUM "$F1" "Blocking:error path"; in_ci 'cs[-1].update(user={"login": "app[bot]", "type": "Bot"})'; accept_run; stop_case "whose it is, is asked again right before the merge" "is not by a person"
accept_case accept-operator MEDIUM "$F1" "Blocking:error path"; decided_by me User NONE; accept_run; merged_status "a Decision by the account of the run, whatever its association"
accept_case accept-stranger MEDIUM "$F1" "Blocking:error path"; decided_by outsider User NONE; accept_run; stop_case "a Decision by an account without write access" "outsider"
accept_case accept-who MEDIUM "$F1" "Blocking:error path"
RULED=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 - "$CS" <<'EOF'
import importlib.util, sys
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("cs", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
def ask(login, kind, assoc):
    try:
        m.check_decider({"login": login, "type": kind, "assoc": assoc, "html_url": "u"}); return "yes"
    except m.Stop:
        return "no"
print(*[ask(*a) for a in (("mate", "User", "MEMBER"), ("mate", "User", "COLLABORATOR"), ("ME", "User", "NONE"), ("mate", "User", "CONTRIBUTOR"),
                          ("mate", "User", None), (None, None, "NONE"), ("mate", None, "MEMBER"), ("mate", "Bot", "MEMBER"))])
EOF
); assert_eq "who decides: an account of a person that may write, or that the run uses" "yes yes yes no no no no no" "$RULED"
accept_case accept-gone MEDIUM "$F1" "Blocking:error path"; in_ci 'cs.pop()'; accept_run; stop_case "the approval is deleted during the CI wait" "no Decision comment"
accept_case accept-changed MEDIUM "$F1" "Blocking:error path"; in_ci 'cs[-1].update(updated_at="2099-01-01T00:00:00Z")'; accept_run; stop_case "the approval is edited during the CI wait" "was edited"
accept_case accept-withdrawn MEDIUM "$F1" "Blocking:error path"; in_ci 'cs.append(dict(cs[-1], id=990, body_html=cs[-1]["body_html"].replace("<strong>Merge decision</strong>", "x")))'; accept_run; stop_case "a later Decision withdraws it during the CI wait" "0 'Merge decision' lines"
accept_case accept-line MEDIUM "$F1" "Blocking:error path"
LINE=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" approval-line --repo $REPO --issue $N --report "$REP" 2>/dev/null); assert_exit "approval-line: exit" 0 $?
assert_eq "approval-line prints the line for the report and the commit it reviewed" "**Merge decision**: merge verify report \`$REP\` of commit \`$SHA\`" "$LINE"
IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" approval-line --repo $REPO --issue $N --report 1 > /dev/null 2>&1; assert_exit "approval-line: a comment that is no verify report" 3 $?
accept_case accept-unattended MEDIUM "$F1" "Blocking:error path"; bash -c '. "$1/../../lib/unattended-state.sh"; mark_unattended "$2" test' _ "$HERE" "$C"; accept_run
stop_case "an unattended run cannot use it" "unattended"
accept_case accept-reviewers MEDIUM "$F1" "Blocking:error path"; edit_last_but_one() { python3 - "$S/gh/comments.json" "$1" "$2" <<'PY'
import json, sys
p, old, new = sys.argv[1:4]; cs = json.load(open(p))
for k in ("body", "body_html"): cs[-2][k] = cs[-2][k].replace(old, new)
json.dump(cs, open(p, "w"))
PY
}
edit_last_but_one "6 / 6 reviewers" "5 / 6 reviewers"; accept_run; stop_case "a degraded verify is not set aside" "degraded"
# spectra-scenario: idd-pr-hitl-modes / The cross-model seat is missing because its quota was used up / a decision that goes without the cross-model seat
seat_case() { # name severity "verdict" "rows" [stop mode] → as accept_case, for a round without the cross-model seat (#890). GAPS: its Process Gaps items, `|` between two; RECORD: none, or a change to the record; WITHOUT: the end of the decision's line
  pr_scenario "$1"; rm "$S/gh/comments.json"
  SEV="$2" REVIEWERS="${REVIEWERS:-5 / 6}" ROUND_CHECK="Round check: cross-model not run (${WHY:-its quota is used up}); severity ${SEVERITY:-0 / 0 covered}" verify_comment me "$SHA" "$(base_of "$SHA")" "$3" "$4"
  REP=$(seat_gap "${GAPS:-$ONLY_GAP; it resets at 2026-12-26 09:00+0800}"); init_state PR PR no no unattended "${5:-none}"
  [ -z "${QUOTA:-}" ] || change_run 'd["cross_model_quota"] = True'
  seat_record "${RECORD:-}"; gate_run; next_run; WITHOUT="${WITHOUT-$SEATLESS}" approve "$REP" "$SHA"
}
change_run() { python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); exec(sys.argv[2]); json.dump(d, open(p,"w"))' "$C/.claude/.idd/state/idd-all-run-$N.json" "$1"; }   # python on the run state
seat_gap() { # items of a Process Gaps section → at the end of the newest report; prints its id
  python3 - "$S/gh/comments.json" "$1" <<'EOF'
import json, sys
p, gap = sys.argv[1:3]; cs = json.load(open(p)); c = cs[-1]
c["body"] += "\n### Process Gaps\n" + "".join(f"- {g}\n" for g in gap.split("|"))
c["body_html"] += '<h3 dir="auto">Process Gaps</h3>\n<ul dir="auto">\n' + "".join(f"<li>{g}</li>\n" for g in gap.split("|")) + "</ul>\n"
json.dump(cs, open(p, "w")); print(c["id"])
EOF
}
seat_record() { # none, or python that changes `r` → the record verify-round.py check leaves for the newest report
  [ "$1" != none ] || return 0
  python3 - "$S/gh/comments.json" "$C" "$SHA" "$HERE/../../lib" "$1" <<'EOF'
import json, sys
p, cwd, sha, lib, change = sys.argv[1:6]; sys.path.insert(0, lib); import quotaseat as q
q.write(q.folder(cwd), sha, json.load(open(p))[-1]["body"], "cross-model probe: the quota is used up; it resets at 2026-12-26 09:00+0800")
at = q.path_of(q.folder(cwd), sha, json.load(open(p))[-1]["body"]); r = json.load(open(at)); exec(change); json.dump(r, open(at, "w"))
EOF
}
seat_reads() { # old new → the report behind the last comment says `new`, and the record is of that text: the gate has to refuse it
  python3 - "$S/gh/comments.json" "$C" "$SHA" "$HERE/../../lib" "$1" "$2" <<'EOF'
import json, sys
p, cwd, sha, lib, old, new = sys.argv[1:7]; sys.path.insert(0, lib); import quotaseat as q
cs = json.load(open(p)); assert old in cs[-2]["body_html"]
for k in ("body", "body_html"): cs[-2][k] = cs[-2][k].replace(old, new)
json.dump(cs, open(p, "w")); q.write(q.folder(cwd), sha, cs[-2]["body"], "cross-model probe: the quota is used up")
EOF
}
seat_file() { ls "$C/.claude/.idd/state/verify-quota-seat-$SHA"-*.json; }   # the record: one in these scenarios
approval_line() { LINE=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" approval-line --repo $REPO --issue $N --report "$REP" "$@" 2>"$S/err"); RC=$?; }
set_aside() { printf '%s' "$OUT" | python3 -c 'import json,sys; d=json.load(sys.stdin)["merged_by_decision"]; print(len(d["set_aside"]), d["set_aside"][0], "|", d["without_cross_model"])'; }
no_seat_way() { assert_eq "$1: the way to merge without the seat is not named" 0 "$(printf '%s' "$OUT" | field reason | grep -c "may decide to merge without that seat")"; }
# spec-example: idd-pr-hitl-modes / which stop names the way to merge without the seat
# spectra-scenario: idd-pr-hitl-modes / The stop names the decision / which stop names the way to merge without the seat
seat_case seat-clean LOW "$PASS_LINE" ""; retry_stage; stop_case "no cross-model seat, and nobody decided" "degraded"
assert_grep "no cross-model seat, and nobody decided: the reason names the way" "$SEAT_WAY" "$(printf '%s' "$OUT" | field reason)"
accept_run "$REP" LOW; merged_status "a clean round without the cross-model seat, by a decision that says so"
assert_eq "the result names that one gap, with the answer of the probe" "1 the missing cross-model seat (its quota was used up) | cross-model probe: the quota is used up; it resets at 2026-12-26 09:00+0800" "$(set_aside)"
assert_output_grep "the squash message says so" "No cross-model reviewer took part in that verify: its quota was used up." "$S/gh/calls.log"
assert_output_grep "… and names the rule" "Rules set aside: the missing cross-model seat (its quota was used up)." "$S/gh/calls.log"
QUOTA=1 seat_case seat-quota-run LOW "$PASS_LINE" ""; retry_stage; stop_case "the quota was used up as the run started, and nobody decided" "$SEAT_WAY"
accept_run; merged_status "… also when the quota was used up as the run started"
QUOTA=1 REVIEWERS="4 / 6" seat_case seat-quota-more LOW "$PASS_LINE" ""; retry_stage; stop_case "… and a Claude seat is missing too" "does not merge by itself"; no_seat_way "a Claude seat is missing too"
seat_case seat-mode LOW "$PASS_LINE" "" exhaustive-all; retry_stage; stop_case "no cross-model seat, with a stop mode" "$SEAT_WAY"
seat_case seat-third-round LOW "$PASS_LINE" ""; change_run 'a = d["attempts"]; d["attempts"] = [dict(a[0], sha="0" * 40), dict(a[0], sha="1" * 40)] + a'
retry_stage; stop_case "a third round, nobody decided" "degraded"; accept_run; merged_status "the third round is the clean one"
assert_eq "… and the limit of two rounds is the other rule set aside" 2 "$(set_aside | cut -d' ' -f1)"
seat_case seat-medium MEDIUM "**FAIL** — 1 blocking" "Blocking:error path" exhaustive-blocking; accept_run; merged_status "a MEDIUM finding as well, with a stop mode"
WITHOUT="" seat_case seat-unsaid LOW "$PASS_LINE" ""; accept_run; stop_case "a decision that does not name the missing seat" "does not say that the merge goes without it"
WITHOUT="without the security reviewer" seat_case seat-other-words LOW "$PASS_LINE" ""; accept_run; stop_case "a decision that names another seat" "does not read"
RECORD=none seat_case seat-norecord LOW "$PASS_LINE" ""; accept_run; stop_case "only the report says that the quota was used up" "left no record for commit"
RECORD='r["report_sha256"] = q.digest("another")' seat_case seat-other-text LOW "$PASS_LINE" ""; accept_run; stop_case "a record of another report" "about another text"
RECORD='r["head"] = "0" * 40' seat_case seat-other-head LOW "$PASS_LINE" ""; accept_run; stop_case "a record that names another commit" "does not say that the seat is missing"
RECORD='r["reason"] = "declined by the user"' seat_case seat-other-reason LOW "$PASS_LINE" ""; accept_run; stop_case "a record with another reason" "does not say that the seat is missing"
RECORD='r = []' seat_case seat-list LOW "$PASS_LINE" ""; accept_run; stop_case "a record that is no object" "does not say that the seat is missing"
seat_case seat-link LOW "$PASS_LINE" ""; R=$(seat_file); mv "$R" "$S/r.json"; ln -s "$S/r.json" "$R"; accept_run; stop_case "a link in the place of the record" "cannot be read"
seat_case seat-gone LOW "$PASS_LINE" ""; printf 'rm "%s"\n' "$(seat_file)" > "$S/gh/on-checks.sh"; accept_run; stop_case "the record goes during the CI wait" "left no record for commit"
GAPS="$ONLY_GAP|security: Agent failed → coordinator fallback" seat_case seat-and-claude LOW "$PASS_LINE" ""; accept_run; stop_case "a Claude seat is missing as well" "shows another gap"
GAPS="$ONLY_GAP; security: coordinator fallback" seat_case seat-one-item LOW "$PASS_LINE" ""; accept_run; stop_case "… named in the same item" "shows another gap"
seat_case seat-tail LOW "$PASS_LINE" ""; seat_reads "reviewers completed" "reviewers completed (logic failed twice; the coordinator reviewed it)"; accept_run; stop_case "… only words after the count say so" "shows another gap"
seat_case seat-engine LOW "$PASS_LINE" ""; seat_reads "5 / 6 reviewers" "logic: Agent failed, coordinator fallback<br>5 / 6 reviewers"; accept_run; stop_case "… only a line below Engine says so" "shows another gap"
REVIEWERS="4 / 6" seat_case seat-four LOW "$PASS_LINE" ""; accept_run; stop_case "… only the reviewers line says so" "shows another gap"
WHY="declined by the user" seat_case seat-declined LOW "$PASS_LINE" ""; accept_run; stop_case "the seat was declined, its quota was not used up" "does not say that this seat is missing for its quota"
GAPS="$ONLY_GAP|security: Agent failed" seat_case seat-way-other LOW "$PASS_LINE" ""; retry_stage; stop_case "two gaps, and nobody decided" "degraded"; no_seat_way "two gaps"
QUOTA=1 seat_case seat-way-rejected LOW "**PASS** — 0 blocking, 1 rejected" "Rejected:b"; retry_stage; stop_case "a Rejected finding, and nobody decided" "does not merge by itself"; no_seat_way "a Rejected finding"
QUOTA=1 seat_case seat-way-high HIGH "**FAIL** — 1 blocking" "Blocking:b"; retry_stage; stop_case "a serious finding, and nobody decided" "does not merge by itself"; no_seat_way "a serious finding"
QUOTA=1 seat_case seat-way-medium MEDIUM "**FAIL** — 1 blocking" "Blocking:b"; retry_stage; stop_case "a MEDIUM Blocking finding is left, and nobody decided" "does not merge by itself"; no_seat_way "a MEDIUM Blocking finding is left"
QUOTA=1 seat_case seat-way-scope MEDIUM "**PASS** — 0 blocking, 1 in-scope fix" "In-scope fix:b"; retry_stage; stop_case "a MEDIUM In-scope fix finding is left, and nobody decided" "does not merge by itself"; no_seat_way "a MEDIUM In-scope fix finding is left"
QUOTA=1 COVER="1 / 2" seat_case seat-way-coverage LOW "$LEFT" "In-scope fix:b"; retry_stage; stop_case "the coverage is not complete, and nobody decided" "does not merge by itself"; no_seat_way "the coverage is not complete"
QUOTA=1 SEVERITY="not checked (no FINDING line from logic)" seat_case seat-way-severity LOW "$PASS_LINE" ""; retry_stage; stop_case "the severities were not compared, and nobody decided" "does not merge by itself"; no_seat_way "the severities were not compared"
QUOTA=1 seat_case seat-way-low LOW "**PASS** — 0 blocking, 1 in-scope fix" "In-scope fix:b"; retry_stage; stop_case "a LOW In-scope fix finding, which no merge of a run without a stop mode waits for" "$SEAT_WAY"
QUOTA=1 seat_case seat-way-mode-low LOW "**PASS** — 0 blocking, 1 in-scope fix" "In-scope fix:b" exhaustive-all; retry_stage; stop_case "the same with a stop mode" "does not merge by itself"; no_seat_way "a LOW In-scope fix finding with a stop mode"
seat_case seat-way-runs LOW "$PASS_LINE" ""
assert_eq "the way is named for a run that can take it only: PR, direct-commit, an issue of a rest run" "yes no no" "$(python3 -c '
import importlib.util, sys
spec = importlib.util.spec_from_file_location("close_stage", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
runs = {"path": "PR", "rest_root": None}, {"path": "direct-commit", "rest_root": None}, {"path": "PR", "rest_root": "/r"}
print(*("yes" if m.seat_way(st, {"only_quota_gap": True, "max_severity": "LOW", "status": "clean", "coverage_complete": True, "severity_checked": True}) else "no" for st in runs))' "$CS")"
seat_case seat-rejected LOW "**PASS** — 0 blocking, 1 rejected" "Rejected:b"; accept_run; stop_case "a Rejected finding still stops it" "Rejected"
seat_case seat-high HIGH "**PASS** — 0 blocking, 1 follow-up" "Follow-up:b"; accept_run; stop_case "a serious Follow-up still stops it" "above MEDIUM"
SEVERITY="not checked (no FINDING line from logic)" seat_case seat-severity LOW "$PASS_LINE" ""; accept_run; stop_case "severities that were not compared still stop it" "were not compared"
seat_case seat-ci LOW "$PASS_LINE" ""; ci_gate 1; accept_run; stop_case "a failure of CI still stops it" "guardrail 2"
seat_case seat-older LOW "$PASS_LINE" ""; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; gate_run; accept_run; stop_case "a newer report still stops it" "is not the newest verify report"
seat_case seat-other-person LOW "$PASS_LINE" ""; in_ci 'cs.append(dict(cs[-1], id=990, user={"login": "mate", "type": "User"}, body="wait", body_html="<p>wait</p>"))'; accept_run; stop_case "another person's comment still stops it" "mate"
seat_case seat-unattended LOW "$PASS_LINE" ""; approval_line --without-cross-model yes --cwd "$C"
assert_eq "approval-line prints the line that goes without the seat" "**Merge decision**: merge verify report \`$REP\` of commit \`$SHA\` $SEATLESS" "$LINE"
CLAUDE_CODE_REMOTE=true approval_line --without-cross-model yes --cwd "$C"
assert_exit "a cloud session gets no such line: run does not merge there" 3 "$RC"; assert_eq "… nothing is printed" "" "$LINE"; assert_output_grep "… and it says why" "stops at verified" "$S/err"
approval_line; assert_eq "… and the other line without the flag" "**Merge decision**: merge verify report \`$REP\` of commit \`$SHA\`" "$LINE"
approval_line --without-cross-model yes; assert_exit "… --cwd is needed" 64 "$RC"
approval_line --cwd "$C"; assert_exit "… and means nothing alone" 64 "$RC"
approval_line --without-cross-model no --cwd "$C"; assert_exit "… the flag has one value" 64 "$RC"
bash -c '. "$1/../../lib/unattended-state.sh"; mark_unattended "$2" test' _ "$HERE" "$C"; approval_line --without-cross-model yes --cwd "$C"
assert_exit "an unattended run gets no such line" 3 "$RC"; assert_eq "… nothing is printed" "" "$LINE"; assert_output_grep "… and it says why" "only a person decides" "$S/err"
accept_run; stop_case "an unattended run cannot merge without the seat" "unattended"
bash -c '. "$1/../../lib/unattended-state.sh"; clear_unattended "$2"' _ "$HERE" "$C"; rm "$(seat_file)"
approval_line --without-cross-model yes --cwd "$C"; assert_exit "no record: no line" 3 "$RC"; assert_output_grep "… and it says why" "left no record for commit" "$S/err"
# the report goes through verify-round.py as in a round, and is posted as that program left it
pr_scenario seat-both-programs; rm "$S/gh/comments.json"; REVIEWERS="5 / 6" ROUND_CHECK="" verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; REP=$(seat_gap "$ONLY_GAP"); init_state PR; mkdir -p "$S/bin" "$S/home"
cat > "$S/bin/gh" <<'EOF'
#!/usr/bin/env bash
for a in "$@"; do case "$a" in text=@*) f="${a#text=@}" ;; esac; done
python3 -c 'import sys; from markdown_it import MarkdownIt; print(MarkdownIt("commonmark", {"breaks": True}).enable("table").render(open(sys.argv[1], encoding="utf-8").read()))' "$f"
EOF
cat > "$S/bin/codex-call" <<'EOF'
#!/bin/sh
echo 'error: HTTP 429: {"type": "usage_limit_reached"}' >&2; exit 1
EOF
chmod +x "$S/bin/gh" "$S/bin/codex-call"; RUN="$C/.claude/.idd/state"
round() { HOME="$S/home" XDG_CACHE_HOME="" PATH="$S/bin:$PATH" python3 "$HERE/../../verify-round.py" "$@"; }
V=$(round new --issue 7 --cwd "$C"); printf 'NO FINDINGS\n' | tee "$V/findings_requirements.md" "$V/findings_logic.md" "$V/findings_security.md" "$V/findings_regression.md" "$V/findings_devils-advocate.md" > /dev/null
round probe --dir "$V" --codex-call "$S/bin/codex-call" > /dev/null; assert_exit "the probe: the quota is used up" 10 $?; round seat --dir "$V" --skipped quota > /dev/null
python3 -c 'import json,sys; open(sys.argv[2],"w").write(json.load(open(sys.argv[1]))[-1]["body"])' "$S/gh/comments.json" "$V/master.md"
round check --dir "$V" --report "$V/master.md" --repo o/r --cwd "$C" --expect-sha "$SHA" --expect-base "$(base_of "$SHA")" > "$S/checked" 2>&1; assert_exit "verify-round.py check passes the report" 0 $?
assert_eq "… and leaves the record" 1 "$(ls "$RUN" | grep -cE "^verify-quota-seat-$SHA-[0-9a-f]{64}\.json$")"
"$S/bin/gh" "text=@$V/master.md" > "$S/report.html"
python3 -c 'import json,sys; p=sys.argv[1]; c=json.load(open(p)); c[-1].update(body=open(sys.argv[2]).read().rstrip("\n"), body_html=open(sys.argv[3]).read()); json.dump(c, open(p,"w"))' "$S/gh/comments.json" "$V/master.md" "$S/report.html"
round remove --dir "$V" > /dev/null; gate_run; next_run; approval_line --without-cross-model yes --cwd "$C"; assert_exit "approval-line takes that record" 0 "$RC"
WITHOUT="$SEATLESS" approve "$REP" "$SHA"; accept_run; merged_status "the report and the record as verify-round.py left them"
pr_scenario accept-usage; accept_run 5 HIGH; assert_exit "HIGH is not a limit that can be given" 64 "$RC"; retry_stage --accept-report 5; assert_exit "--accept-report needs --max-severity" 64 "$RC"

echo "close-stage: direct-commit mode"
direct_scenario() { new_scenario "$1"; work_commit "fix: thing (#7)"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; init_state direct-commit; }
direct_scenario dhappy; run_stage
assert_eq "direct: pushed" "pushed" "$(printf '%s' "$OUT" | field status)"
assert_eq "direct: the remote has the verified commit" "$SHA" "$(git -C "$S/o/r.git" rev-parse main)"
assert_eq "direct: the CI gate ran on the verified commit" "1" "$(calls_with "\"ci-gate\", \"run\", \"--commit\", \"$SHA\"")"
new_scenario setting-direct; set_first '{"auto_merge": false}' direct-commit; BASE=$(git -C "$S/o/r.git" rev-parse main); run_stage; stop_case "direct: the repository leaves pushes to a person" "repository setting — auto_merge is false in .claude/.idd/repo.json on origin/main: not pushing"
assert_eq "direct: the repository leaves pushes to a person: nothing was pushed" "$BASE" "$(git -C "$S/o/r.git" rev-parse main)"
new_scenario setting-direct-failed; setting_failed "direct: the setting and a failed verify" direct-commit
direct_scenario setting-direct-ci; printf '%s\n' ". '$S/hook.sh'" > "$S/gh/on-ci-gate.sh"
{ printf 'S=%q\n' "$S"; declare -f merge_setting; echo "merge_setting '{\"auto_merge\": false}'"; } > "$S/hook.sh"; run_stage; stop_case "direct: set while CI ran" "repository setting — auto_merge is false"
direct_scenario dci-pass; echo 0 > "$S/gh/ci-gate.rc"; run_stage
assert_eq "direct: local CI passes: pushed" "pushed" "$(printf '%s' "$OUT" | field status)"
direct_scenario dci-stored-pass; echo 1 > "$S/gh/ci-gate.rc"; stored_ci "$SHA" pass aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; run_stage
assert_eq "direct: a stored pass for this commit and command: pushed" "pushed" "$(printf '%s' "$OUT" | field status)"
assert_eq "direct: stored pass: the gate is not run again" "0" "$(calls_with '"ci-gate", "run"')"
direct_scenario dci-stored-other; echo 1 > "$S/gh/ci-gate.rc"; stored_ci "$SHA" pass bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb; run_stage
assert_eq "direct: a stored pass of another command: the gate runs and stops the push" "stopped" "$(printf '%s' "$OUT" | field status)"
for rc in 1 2 3 4 7; do
  direct_scenario "dci-$rc"; BASE=$(git -C "$S/o/r.git" rev-parse main); echo "$rc" > "$S/gh/ci-gate.rc"; run_stage
  assert_eq "direct: local CI gate exits $rc: stopped" "stopped" "$(printf '%s' "$OUT" | field status)"
  assert_grep "direct: local CI gate exits $rc: reason" "guardrail 2 (CI)" "$(printf '%s' "$OUT" | field reason)"
  assert_eq "direct: local CI gate exits $rc: nothing was pushed" "$BASE" "$(git -C "$S/o/r.git" rev-parse main)"
done
direct_scenario dbranch; git -C "$C" checkout -q -b wip/foo; run_stage
assert_eq "direct: not on the default branch: stopped" "stopped" "$(printf '%s' "$OUT" | field status)"
assert_grep "direct: not on the default branch: reason" "wip/foo" "$(printf '%s' "$OUT" | field reason)"
# spec-example: idd-pr-hitl-modes / a direct push and the rules of the default branch
no_push() { assert_eq "$1: nothing was pushed" "$BASE_MAIN" "$(git -C "$S/o/r.git" rev-parse main)"; }
rules_case() { # name file content expected-reason ('' = pushed) [protected] — one direct-commit run under that rule (#464)
  direct_scenario "$1"; BASE_MAIN=$(git -C "$S/o/r.git" rev-parse main); printf '%s' "$3" > "$S/gh/$2"; echo "${5:-false}" > "$S/gh/protected"; run_stage
  if [ -n "$4" ]; then stop_case "$1" "$4"; no_push "$1"; else assert_eq "$1: pushed" pushed "$(printf '%s' "$OUT" | field status)"; fi
}
direct_scenario rules-none; run_stage; assert_eq "no rule on the default branch: pushed" pushed "$(printf '%s' "$OUT" | field status)"
assert_eq "the rules of the branch are read, and again right before the push" 2 "$(calls_with 'rules/branches/main')"
for row in 'rules-pr|rules.json|[{"type":"pull_request"}]|pull_request' 'rules-checks|rules.json|[{"type":"deletion"},{"type":"required_status_checks"}]|required_status_checks' \
  'rules-unknown|rules.json|[{"type":"something_new"}]|something_new' 'rules-harmless|rules.json|[{"type":"deletion"},{"type":"non_fast_forward"}]|' 'rules-notalist|rules.json|{}|could not read' \
  'rules-unreadable|rules.err|gh: Server Error (HTTP 502)|could not read' 'rules-free-plan|rules.err|gh: Upgrade to GitHub Pro or make this repository public to enable this feature. (HTTP 403)|' \
  'classic-pr|protection.json|{"required_pull_request_reviews":{"x":1},"enforce_admins":{"enabled":false}}|required_pull_request_reviews|true' \
  'classic-checks|protection.json|{"required_status_checks":{"contexts":["ci"]}}|required_status_checks|true' \
  'classic-open|protection.json|{"enforce_admins":{"enabled":true},"allow_force_pushes":{"enabled":false},"required_signatures":{"enabled":false}}||true' \
  'classic-unreadable|protection.err|gh: Not Found (HTTP 404)|could not read|true' 'classic-none|rules.json|[]||true'; do
  IFS='|' read -r a b c d e <<< "$row"; rules_case "$a" "$b" "$c" "$d" "$e"
done
direct_scenario rules-page-2; BASE_MAIN=$(git -C "$S/o/r.git" rev-parse main); echo '[{"type":"pull_request"}]' > "$S/gh/rules-2.json"; run_stage; stop_case "a rule on the second page" "pull_request"; no_push "a rule on the second page"
direct_scenario rules-page-2-err; BASE_MAIN=$(git -C "$S/o/r.git" rev-parse main); echo 'gh: Server Error (HTTP 502)' > "$S/gh/rules-2.err"; run_stage; stop_case "the second page cannot be read" "could not read"; no_push "the second page cannot be read"
direct_scenario rules-late; BASE_MAIN=$(git -C "$S/o/r.git" rev-parse main); echo '[{"type":"pull_request"}]' > "$S/gh/rules-from-2.json"; run_stage; stop_case "a rule added while the checks ran" "pull_request"; no_push "a rule added while the checks ran"
direct_scenario dforeign; BASE=$(git -C "$S/o/r.git" rev-parse main); work_commit "unrelated work"
rm "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; run_stage
assert_grep "direct: a commit that is not this issue's: reason" "not this run's" "$(printf '%s' "$OUT" | field reason)"
assert_eq "direct: nothing was pushed" "$BASE" "$(git -C "$S/o/r.git" rev-parse main)"
direct_scenario dtrap; BASE=$(git -C "$S/o/r.git" rev-parse main); work_commit "fix: #7 the thing"
rm "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; run_stage
assert_grep "direct: a trap commit: reason" "close keyword" "$(printf '%s' "$OUT" | field reason)"
assert_eq "direct: a trap commit: nothing was pushed" "$BASE" "$(git -C "$S/o/r.git" rev-parse main)"
direct_scenario dstale; work_commit "more (#7)"; run_stage
assert_grep "direct: the report reviewed an older commit: reason" "Reviewed" "$(printf '%s' "$OUT" | field reason)"
direct_scenario dorigin; git -C "$C" remote set-url origin "$S/elsewhere/x.git"; run_stage
assert_grep "direct: origin is another repo: reason" "origin" "$(printf '%s' "$OUT" | field reason)"
direct_scenario dhost; git -C "$C" remote set-url origin "https://gitlab.example/o/r.git"; run_stage
assert_grep "direct: same owner/repo on another host: reason" "not github.com/o/r" "$(printf '%s' "$OUT" | field reason)"
direct_scenario dpushurl; BASE=$(git -C "$S/o/r.git" rev-parse main); git -C "$C" remote set-url --push origin "$S/elsewhere/o2/r2.git"; run_stage
assert_grep "direct: a push URL that points elsewhere: reason" "not github.com/o/r" "$(printf '%s' "$OUT" | field reason)"
assert_eq "direct: a push URL that points elsewhere: nothing pushed" "$BASE" "$(git -C "$S/o/r.git" rev-parse main)"
direct_scenario dsecondpush; BASE=$(git -C "$S/o/r.git" rev-parse main)
git -C "$C" remote set-url --push origin "$S/o/r.git"; git -C "$C" remote set-url --add --push origin "$S/elsewhere/o2/r2.git"; run_stage
assert_grep "direct: a second push URL that points elsewhere (r4 #33): reason" "not github.com/o/r" "$(printf '%s' "$OUT" | field reason)"
assert_eq "direct: a second push URL: nothing pushed" "$BASE" "$(git -C "$S/o/r.git" rev-parse main)"
for cred in "https://user:SECRET@example.test/o/r.git" "SECRET@example.test:o/r.git"; do   # fix round 2 of #644: run gives no user or password either
  direct_scenario "dcred-${#cred}"; git -C "$C" remote set-url origin "$cred"; run_stage
  refute_grep "run: origin with a user part (${#cred} characters): the reason does not carry it" "SECRET" "$(printf '%s' "$OUT" | field reason)"
  assert_grep "run: origin with a user part (${#cred} characters): the reason names the host" "example.test" "$(printf '%s' "$OUT" | field reason)"
done
direct_scenario demptyuser; git -C "$C" remote set-url origin "https://@github.com/o/r.git"; run_stage
assert_grep "direct: an origin URL with empty userinfo passes the origin check (r4 #19)" "git fetch failed" "$(printf '%s' "$OUT" | field reason)"
direct_scenario drejected; rm "$S/gh/comments.json"
verify_comment me "$SHA" "$(base_of "$SHA")" "**PASS** — 0 blocking, 0 in-scope fix, 0 follow-up, 1 rejected" "Rejected:claims X"; run_stage
assert_grep "direct: a Rejected finding stops the push" "Rejected" "$(printf '%s' "$OUT" | field reason)"

echo "close-stage: confirm-close"
confirm() { OUT=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" confirm-close --cwd "$C" --repo $REPO --issue $N); RC=$?; }
summary_comment() { # login heading-line
  python3 - "$S/gh/comments.json" "$1" "$2" <<'EOF'
import json, sys, time
path, login, head = sys.argv[1:4]
cs = json.load(open(path))
cs.append({"id": 99, "html_url": "https://example.test/summary", "user": {"login": login}, "author_association": "OWNER",
           "created_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 60)), "body": head + "\n\n### Problem\nx\n"})
json.dump(cs, open(path, "w"))
EOF
}
pr_scenario cc-ok; run_stage; summary_comment me "## Closing Summary"; confirm
assert_eq "confirm: a summary by this account after the merge" "closed" "$(printf '%s' "$OUT" | field status)"
assert_exit "confirm: exit" 0 "$RC"
pr_scenario cc-mention; run_stage; summary_comment me "I still owe the closing summary"; confirm
assert_exit "confirm: a prose mention is not a summary" 3 "$RC"
pr_scenario cc-other; run_stage; summary_comment someone "## Closing Summary"; confirm
assert_exit "confirm: a summary by another account is not this run's" 3 "$RC"
pr_scenario cc-open; run_stage; summary_comment me "## Closing Summary"; echo OPEN > "$S/gh/issue-state"; confirm
assert_exit "confirm: the issue is still open" 3 "$RC"
pr_scenario cc-stopped; init_state PR PR yes no; run_stage; summary_comment me "## Closing Summary"; confirm
assert_exit "confirm: nothing was merged" 3 "$RC"

echo "close-stage: gate, init and usage"
pr_scenario gate
G=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")"); RC=$?
assert_eq "gate: clean" "clean" "$(printf '%s' "$G" | field status)"
assert_exit "gate: exit" 0 "$RC"
assert_grep "gate: names the report" "https://example.test/c" "$(printf '%s' "$G" | field verify_url)"
G=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue 70 --sha "$SHA"); RC=$?
assert_exit "gate: a report for #7 is not a report for #70" 2 "$RC"
G=$(IDD_GH=/nonexistent/gh python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA"); RC=$?
assert_exit "gate: gh missing is unparseable, not 'not clean'" 2 "$RC"
python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha abc >/dev/null 2>&1; assert_exit "gate: a short sha is a usage error" 64 $?
python3 "$CS" run --cwd "$C" --repo "not a repo" --issue $N >/dev/null 2>&1; assert_exit "run: a malformed repo is a usage error" 64 $?
python3 "$CS" run --cwd "$C" --repo $REPO --issue $N --ci-timeout nan >/dev/null 2>&1; assert_exit "run: a non-finite timeout is a usage error" 64 $?
python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch b --default main --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none >/dev/null 2>&1
assert_exit "init: a missing --review is a usage error, not 'no'" 64 $?
python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch b --default main --review "" --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none >/dev/null 2>&1
assert_exit "init: an empty --review (a lost variable) is a usage error" 64 $?
python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path sideways --requested-path PR --interaction unattended --branch b --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none >/dev/null 2>&1
assert_exit "init: an unknown path is a usage error" 64 $?
BEFORE=$(wc -l < "$S/gh/calls.log")
IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" IDD_CLOSE_STAGE_TEST=0 PATH=/nonexistent python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" >/dev/null 2>&1
assert_eq "test seams are ignored unless IDD_CLOSE_STAGE_TEST=1 (the fake gh is not called)" "$BEFORE" "$(wc -l < "$S/gh/calls.log")"
python3 "$CS" reset --cwd "$C" --issue $N; assert_exit "reset: exit" 0 $?
assert_file_absent "reset: removes the run state" "$C/.claude/.idd/state/idd-all-run-7.json"
python3 "$CS" bogus >/dev/null 2>&1; assert_exit "an unknown subcommand is a usage error" 64 $?

echo "close-stage: pr-check (may the run open its pull request without asking)"
# spec-example: idd-pr-hitl-modes / pr-check by title, body and default branch
prc() { # uses $S $C $TITLE $BODY → PRC (the JSON line), RC
  printf '%s' "$TITLE" > "$S/title.txt"; printf '%s' "$BODY" > "$S/body.txt"
  PRC=$(python3 "$CS" pr-check --cwd "$C" --default main --title-file "$S/title.txt" --body-file "$S/body.txt" 2>/dev/null); RC=$?
}
codeowners() { # path [push] — commit the file on the current branch; push main unless told not to
  mkdir -p "$C/$(dirname "$1")"; echo '* @someone' > "$C/$1"; git -C "$C" add "$1"; git -C "$C" commit -q -m "codeowners"
  [ "${2:-push}" = push ] && git -C "$C" push -q origin main
}
# plain_pr stays on one line ending in }: run_parallel.py then puts it in every block's prelude
plain_pr() { TITLE="docs: say hello (#7)"; BODY=$'Refs #7\n\n## Summary\nhello'; }
new_scenario prc-plain; plain_pr; prc
assert_eq "pr-check: no mention, no CODEOWNERS → open" open "$(printf '%s' "$PRC" | field status)"
assert_exit "pr-check: open exits 0" 0 "$RC"
for where in .github/CODEOWNERS CODEOWNERS docs/CODEOWNERS; do
  new_scenario "prc-co-$(printf '%s' "$where" | tr -c 'A-Za-z' '-')"; codeowners "$where"; git -C "$C" checkout -q -b idd/7-x; work_commit "x (#7)"; plain_pr; prc
  assert_eq "pr-check: $where on the default branch → ask" ask "$(printf '%s' "$PRC" | field status)"
  assert_exit "pr-check: $where → exit 3" 3 "$RC"
  assert_grep "pr-check: the reason names $where" "$where" "$(printf '%s' "$PRC" | field reason)"
done
new_scenario prc-co-branch-only; git -C "$C" checkout -q -b idd/7-x; codeowners .github/CODEOWNERS nopush; plain_pr; prc
assert_eq "pr-check: a CODEOWNERS only on the run's branch does not count (the default branch decides)" open "$(printf '%s' "$PRC" | field status)"
new_scenario prc-mention; plain_pr; BODY=$'Refs #7\n\nthanks @someone'; prc
assert_eq "pr-check: a mention in the body → ask" ask "$(printf '%s' "$PRC" | field status)"
assert_grep "pr-check: the reason says it is a mention" "mentions an account" "$(printf '%s' "$PRC" | field reason)"
new_scenario prc-mention-title; plain_pr; TITLE="docs: for @someone (#7)"; prc
assert_eq "pr-check: a mention in the title → ask" ask "$(printf '%s' "$PRC" | field status)"
new_scenario prc-email; plain_pr; BODY=$'Refs #7\n\nmail t@example.test and `pkg@1.2`'; prc
assert_eq "pr-check: an e-mail address and a version pin are not mentions" open "$(printf '%s' "$PRC" | field status)"
new_scenario prc-trap; plain_pr; TITLE="fix #7"; prc
assert_eq "pr-check: a close keyword next to the issue number → ask" ask "$(printf '%s' "$PRC" | field status)"
assert_grep "pr-check: the reason says it is a close keyword" "close keyword" "$(printf '%s' "$PRC" | field reason)"
new_scenario prc-noref; git -C "$C" update-ref -d refs/remotes/origin/main; git -C "$C" remote set-url origin "$S/gone.git"; plain_pr; prc
assert_eq "pr-check: the default branch cannot be read → ask" ask "$(printf '%s' "$PRC" | field status)"
assert_exit "pr-check: unreadable default branch → exit 3" 3 "$RC"
new_scenario prc-usage; printf 'b' > "$S/body.txt"
python3 "$CS" pr-check --cwd "$C" --default main --title-file "$S/absent.txt" --body-file "$S/body.txt" >/dev/null 2>&1
assert_exit "pr-check: a missing title file is a usage error" 64 $?
python3 "$CS" pr-check --cwd "$C" --default "-x" --title-file "$S/body.txt" --body-file "$S/body.txt" >/dev/null 2>&1
assert_exit "pr-check: a default branch that starts with a dash is a usage error" 64 $?

echo "close-stage: round 8 — the direct path reads again after the local CI gate"
# spec-example: idd-pr-hitl-modes / what the direct path reads again after the local CI gate
direct_scenario dci-teammate; ci_gate 0; cp "$S/gh/comments.json" "$S/gh/before.json"; others_comment teammate User 5
mv "$S/gh/comments.json" "$S/gh/after.json"; mv "$S/gh/before.json" "$S/gh/comments.json"
printf '%s\n' "cp '$S/gh/after.json' '$S/gh/comments.json'" > "$S/gh/on-ci-gate.sh"; run_stage
assert_eq "direct: a teammate's comment during the local CI gate stops the push" "stopped" "$(printf '%s' "$OUT" | field status)"
assert_grep "direct: the stop names the comment" "after the run started" "$(printf '%s' "$OUT" | field reason)"
assert_true "direct: nothing was pushed" '[ "$(git -C "$S/o/r.git" rev-parse main)" != "$SHA" ]'
direct_scenario dci-fail-report; ci_gate 0; cp "$S/gh/comments.json" "$S/gh/before.json"
verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 1 blocking" "" "## Verify: #7 — round 2"
mv "$S/gh/comments.json" "$S/gh/after.json"; mv "$S/gh/before.json" "$S/gh/comments.json"
printf '%s\n' "cp '$S/gh/after.json' '$S/gh/comments.json'" > "$S/gh/on-ci-gate.sh"; run_stage
assert_eq "direct: a FAIL report posted during the local CI gate stops the push" "stopped" "$(printf '%s' "$OUT" | field status)"
assert_grep "direct: the stop is the verify gate" "verify gate" "$(printf '%s' "$OUT" | field reason)"
assert_true "direct: nothing was pushed after the FAIL report" '[ "$(git -C "$S/o/r.git" rev-parse main)" != "$SHA" ]'
direct_scenario dci-quiet; ci_gate 0; run_stage
assert_eq "direct: a quiet local CI gate still ends in a push" "pushed" "$(printf '%s' "$OUT" | field status)"

echo "close-stage: round 8 — gh pr checks exits 1 when a check failed"
pr_scenario rc1; ci_gate 0; echo '[{"name": "lint", "bucket": "fail", "event": "pull_request"}]' > "$S/gh/checks-1.json"; echo 1 > "$S/gh/checks.rc"; run_stage
assert_eq "local pass, gh exits 1 for a failed remote check: merged" "merged" "$(printf '%s' "$OUT" | field status)"
assert_eq "local pass, gh exits 1: the failed check is named" "['lint']" "$(printf '%s' "$OUT" | field remote_ci_failed)"

pr_scenario rc1-remote; echo '[{"name": "lint", "bucket": "fail", "event": "pull_request"}]' > "$S/gh/checks-1.json"; echo 1 > "$S/gh/checks.rc"; run_stage
stop_case "remote mode, gh exits 1 for a failed check: the stop names the check" "failed: lint"

echo "close-stage: round 8 — pr-check"
for m in '_@someone_' 'see -@someone' 'x.@someone' '&#64;someone' '&#x40;someone' '&commat;someone' '(@someone)'; do
  new_scenario "prc-m-$(printf '%s' "$m" | cksum | cut -d' ' -f1)"; plain_pr; BODY="Refs #7 $m"; prc
  assert_eq "pr-check: '$m' counts as a mention → ask" ask "$(printf '%s' "$PRC" | field status)"
done
new_scenario prc-empty-title; plain_pr; TITLE=""; prc
assert_eq "pr-check: an empty title → ask" ask "$(printf '%s' "$PRC" | field status)"
assert_grep "pr-check: the reason says the title is empty" "title is empty" "$(printf '%s' "$PRC" | field reason)"
new_scenario prc-stale; git clone -q "$S/o/r.git" "$S/other"; mkdir -p "$S/other/.github"; echo '* @someone' > "$S/other/.github/CODEOWNERS"
git -C "$S/other" add .github; git -C "$S/other" commit -q -m codeowners; git -C "$S/other" push -q origin main; git -C "$C" checkout -q -b idd/7-x; work_commit "x (#7)"; plain_pr; prc
assert_eq "pr-check: a CODEOWNERS pushed after the clone was made is seen (the check fetches) → ask" ask "$(printf '%s' "$PRC" | field status)"
new_scenario prc-nofetch; git -C "$C" remote set-url origin "$S/gone.git"; plain_pr; prc
assert_eq "pr-check: the default branch cannot be fetched → ask" ask "$(printf '%s' "$PRC" | field status)"
assert_grep "pr-check: the reason says the fetch failed" "could not fetch" "$(printf '%s' "$PRC" | field reason)"

echo "close-stage: stop modes (#595)"
# write_rounds mode interaction review "b,i,l;b,i,l" [last-gate-status] [attempts] [rejected-in-last-round]
# — a run-state with a stop mode and rounds. Each round gets report id 100+k and a 40-hex sha; last_gate repeats the
# newest round unless a status is given; attempts (one per commit the gate judged) default to one per round.
# CHAIN=yes makes it a sub-run of a chain.
write_rounds() {
  mkdir -p "$C/.claude/.idd/state"
  python3 - "$C/.claude/.idd/state/idd-all-run-7.json" "$@" <<'EOF'
import json, sys, time
path, mode, inter, review, spec = sys.argv[1:6]
status = sys.argv[6] if len(sys.argv) > 6 else "not_clean"
n_attempts = int(sys.argv[7]) if len(sys.argv) > 7 and sys.argv[7] else None
rejected = int(sys.argv[8]) if len(sys.argv) > 8 else 0
at = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
rounds = []
for k, triple in enumerate([t for t in spec.split(";") if t], 1):
    b, i, l = (int(x) for x in triple.split(","))
    rounds.append({"round": k, "sha": f"{k:040x}", "blocking": b, "in_scope": i, "low_in_scope": l,
                   "rejected": rejected if k == len(spec.split(";")) else 0,
                   "status": status if k == len(spec.split(";")) else "not_clean",
                   "report_id": 100 + k, "at": at})
# #607: the gate records whether the coverage and reviewers lines are complete; the last round takes COV / REVW
# (true, false, or none to leave the field out, as a round recorded before #607), earlier rounds are complete
import os
for r in rounds:
    r["coverage_complete"] = r["reviewers_complete"] = True
if rounds:
    for key, env in (("coverage_complete", "COV"), ("reviewers_complete", "REVW")):
        v = os.environ.get(env, "true")
        if v == "none":
            rounds[-1].pop(key)
        else:
            rounds[-1][key] = v == "true"
st = {"repo": "o/r", "issue": 7, "path": "PR", "requested_path": "PR", "interaction": inter, "branch": "idd/7-x",
      "default": "main", "review": review == "yes", "in_chain": os.environ.get("CHAIN") == "yes", "created_at": at,
      "verify_stop": None if mode == "none" else mode, "rounds": rounds,
      "attempts": [{"sha": f"{k:040x}", "at": at} for k in range(1, (n_attempts if n_attempts is not None else len(rounds)) + 1)],
      "last_gate": {"status": status, "report_id": rounds[-1]["report_id"] if rounds else None,
                    "sha": rounds[-1]["sha"] if rounds else None, "at": at}}
# #607 r1: the gate's latest read carries the two lines as well — the last round's, unless LAST_COV / LAST_REVW
# (true or false) say the same report read again gave something else
if rounds:
    for key, env in (("coverage_complete", "LAST_COV"), ("reviewers_complete", "LAST_REVW")):
        v = os.environ.get(env)
        if v == "none":     # a latest read written by a gate from before #607
            continue
        st["last_gate"][key] = rounds[-1].get(key) if v is None else v == "true"
json.dump(st, open(path, "w"))
EOF
}
next_run() { NX=$(python3 "$CS" next --cwd "$C" --repo $REPO --issue $N 2>"$S/err"); RC=$?; }
nx() { printf '%s' "$NX" | field "$1"; }
edit_last_report() { # old new — the newest comment, as if its author edited it (body and GitHub's rendering)
  python3 - "$S/gh/comments.json" "$1" "$2" <<'EOF'
import json, sys
path, old, new = sys.argv[1:4]
cs = json.load(open(path))
assert old in cs[-1]["body"], old
for key in ("body", "body_html"):
    cs[-1][key] = cs[-1][key].replace(old, new)
json.dump(cs, open(path, "w"))
EOF
}
round_to_fix() { printf '%s' "$NX" | python3 -c 'import json,sys; print(" ".join(str(r["to_fix"]) for r in json.load(sys.stdin)["rounds"]))'; }
rounds_len() { python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1])).get("rounds") or []))' "$C/.claude/.idd/state/idd-all-run-7.json"; }
gate_run() { G=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")"); RC=$?; }

# spec: early stops when the count stops falling and merges with no Blocking
new_scenario stop-early-converges; write_rounds early unattended no "0,6,0;0,4,0;0,4,0"; next_run
assert_eq "early 6,4,4: stop" stop "$(nx decision)"
assert_eq "early 6,4,4: merge" True "$(nx merge)"
assert_grep "early 6,4,4: the reason names 4 → 4" "4 → 4" "$(nx reason)"
assert_exit "early 6,4,4: next decided" 0 "$RC"
write_rounds early unattended no "0,6,0;0,4,0"; next_run
assert_eq "early 6,4: the count fell, fix again" fix "$(nx decision)"
write_rounds early unattended no "0,3,0"; next_run
assert_eq "early round 1 with findings: fix" fix "$(nx decision)"
write_rounds early unattended no "0,2,2"; next_run
assert_eq "early: only LOW in-scope findings is nothing to fix → stop" stop "$(nx decision)"
assert_eq "early: only LOW in-scope findings → merge" True "$(nx merge)"

# spec: early stops with Blocking and does not merge
new_scenario stop-early-blocking; write_rounds early unattended no "1,2,0;1,2,0"; next_run
assert_eq "early 3,3 with 1 Blocking: stop" stop "$(nx decision)"
assert_eq "early 3,3 with 1 Blocking: no merge" False "$(nx merge)"

# spec-example: idd-pr-hitl-modes / an incomplete coverage line counts as one Blocking finding
new_scenario stop-coverage-gap
COV=false write_rounds exhaustive-blocking unattended no "0,2,0"; next_run
assert_eq "exhaustive-blocking, 0 Blocking, coverage incomplete: fix" fix "$(nx decision)"
assert_grep "… the reason names the coverage line" "coverage line" "$(nx reason)"
assert_eq "… its to-fix count is 3 (the gap counts as one Blocking finding)" 3 "$(nx to_fix)"
COV=false write_rounds early unattended no "0,1,1"; next_run
assert_eq "early, nothing else to fix, coverage incomplete: fix" fix "$(nx decision)"
assert_eq "… its to-fix count is 1" 1 "$(nx to_fix)"
COV=false write_rounds exhaustive-all unattended no "0,0,0"; next_run
assert_eq "exhaustive-all, no finding, coverage incomplete: fix" fix "$(nx decision)"
COV=true write_rounds exhaustive-blocking unattended no "0,2,0;0,2,0"; next_run
assert_eq "exhaustive-blocking, coverage complete in round 2: stop" stop "$(nx decision)"
assert_eq "… and merge" True "$(nx merge)"
COV=false write_rounds exhaustive-blocking unattended no "1,0,0;1,0,0;0,0,0"; next_run
assert_eq "exhaustive-blocking 1 → 1 → 0 with coverage incomplete (1 → 1 → 1): stop" stop "$(nx decision)"
assert_eq "… without a merge" False "$(nx merge)"
assert_grep "… the reason gives the counts with the gap" "(1 → 1 → 1)" "$(nx reason)"
assert_eq "… each round's to-fix count" "1 1 1" "$(round_to_fix)"
COV=false write_rounds early unattended no "0,1,0;0,0,0"; next_run
assert_eq "early 1 → 1 (coverage gap counted): the count did not fall, stop" stop "$(nx decision)"
assert_eq "… without a merge, the gap counts as Blocking" False "$(nx merge)"
assert_grep "… the reason gives the counts with the gap" "(1 → 1)" "$(nx reason)"
assert_eq "… each round's to-fix count" "1 1" "$(round_to_fix)"
COV=false write_rounds none unattended no "0,2,0"; next_run
assert_eq "no stop mode, coverage incomplete: the round's to-fix count stays 2 (#607 r1)" 2 "$(round_to_fix)"
COV=true LAST_COV=false write_rounds exhaustive-blocking unattended no "0,0,0"; next_run
assert_eq "the same report read again with an incomplete coverage line: fix" fix "$(nx decision)"
assert_grep "… the reason names the coverage line" "coverage line" "$(nx reason)"
COV=true LAST_COV=none write_rounds exhaustive-blocking unattended no "0,0,0"; next_run
assert_eq "a latest read that records no coverage line (#607 r2): not complete, fix" fix "$(nx decision)"
REVW=true LAST_REVW=none write_rounds exhaustive-blocking unattended no "0,0,0"; next_run
assert_eq "a latest read that records no reviewers line: stop" stop "$(nx decision)"
assert_eq "… without a merge" False "$(nx merge)"
COV=none write_rounds exhaustive-blocking unattended no "0,0,0"; next_run
assert_eq "a round recorded before #607 (no coverage field): counted as incomplete" fix "$(nx decision)"
# #607 r10: the round's missing field alone is enough, also when the latest read records the line complete
COV=none LAST_COV=true write_rounds exhaustive-blocking unattended no "0,0,0"; next_run
assert_eq "… also when the latest read records the coverage line complete" fix "$(nx decision)"
REVW=none LAST_REVW=true write_rounds exhaustive-blocking unattended no "0,0,0"; next_run
assert_eq "a round recorded before #607 (no reviewers field), the latest read complete: stop" stop "$(nx decision)"
assert_eq "… without a merge" False "$(nx merge)"

# spec-example: idd-pr-hitl-modes / an incomplete reviewers line stops without a merge
new_scenario stop-reviewers-gap
REVW=false write_rounds exhaustive-blocking unattended no "0,0,0"; next_run
assert_eq "exhaustive-blocking, 0 Blocking, reviewers incomplete: stop" stop "$(nx decision)"
assert_eq "… without a merge" False "$(nx merge)"
assert_grep "… the reason names the reviewers line" "reviewers line" "$(nx reason)"
REVW=false write_rounds exhaustive-blocking unattended no "2,0,0"; next_run
assert_eq "reviewers incomplete with Blocking left: fix as before" fix "$(nx decision)"
REVW=true LAST_REVW=false write_rounds exhaustive-blocking unattended no "0,0,0"; next_run
assert_eq "the same report read again with an incomplete reviewers line: stop" stop "$(nx decision)"
assert_eq "… without a merge" False "$(nx merge)"

# spec-example: idd-pr-hitl-modes / the gate carries the coverage and reviewers lines to next
pr_scenario stop-gate-coverage; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; COVER="1 / 2" verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run; next_run
assert_eq "gate reads 1 / 2 requirements addressed, 0 Blocking: next answers fix" fix "$(nx decision)"
assert_grep "… naming the coverage line" "coverage line" "$(nx reason)"
verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE" "" "## Verify: #7 — round 2"; gate_run; next_run
assert_eq "round 2 reads a complete coverage line: stop" stop "$(nx decision)"
assert_eq "… with a merge" True "$(nx merge)"
pr_scenario stop-gate-reviewers; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; REVIEWERS="4 / 5" verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run; next_run
assert_eq "gate reads 4 / 5 reviewers completed, 0 Blocking: stop" stop "$(nx decision)"
assert_eq "… without a merge" False "$(nx merge)"
assert_grep "… because the verify was degraded" "degraded verify" "$(nx reason)"
pr_scenario stop-gate-reread; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run
edit_last_report "1 / 1 requirements addressed" "1 / 2 requirements addressed"; gate_run; next_run
assert_eq "the same report edited to 1 / 2 and read again: still one round" 1 "$(rounds_len)"
assert_eq "… and next answers fix, not a merge" fix "$(nx decision)"
# #607 r2: the other way round — the round recorded incomplete, the latest read complete: the round still counts
pr_scenario stop-gate-reread-up; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; COVER="1 / 2" verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run
edit_last_report "1 / 2 requirements addressed" "1 / 1 requirements addressed"; gate_run; next_run
assert_eq "a report edited from 1 / 2 to 1 / 1 and read again: still one round" 1 "$(rounds_len)"
assert_eq "… and the round's incomplete coverage still counts: fix" fix "$(nx decision)"
pr_scenario stop-gate-reread-revw-up; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; REVIEWERS="4 / 5" verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run
edit_last_report "4 / 5 reviewers completed" "6 / 6 reviewers completed"; gate_run; next_run
assert_eq "reviewers edited from 4 / 5 to 6 / 6 and read again: stop" stop "$(nx decision)"
assert_eq "… without a merge (the round was a degraded verify)" False "$(nx merge)"
# #607 r3: a line found incomplete on a re-read stays incomplete in that round, also once the next round is recorded
pr_scenario stop-gate-reread-later; init_state PR PR no no unattended early
rm -f "$S/gh/comments.json"; SEV=MEDIUM verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a"; gate_run
edit_last_report "1 / 1 requirements addressed" "1 / 2 requirements addressed"; gate_run; next_run
assert_eq "early round 1 read again with 1 / 2: fix" fix "$(nx decision)"
assert_eq "… its to-fix count is 2" 2 "$(nx to_fix)"
assert_eq "… and the round record keeps the line incomplete" False "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["rounds"][0].get("coverage_complete"))' "$C/.claude/.idd/state/idd-all-run-7.json")"
SEV=MEDIUM verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a" "## Verify: #7 — round 2"; gate_run; next_run
assert_eq "round 2 complete with the same MEDIUM: the count fell (2 → 1), fix" fix "$(nx decision)"
assert_eq "… each round's to-fix count" "2 1" "$(round_to_fix)"
# #607 r2: the gate writes the latest read's reviewers line
pr_scenario stop-gate-reread-revw-down; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run
edit_last_report "6 / 6 reviewers completed" "4 / 5 reviewers completed"; gate_run; next_run
assert_eq "reviewers edited from 6 / 6 to 4 / 5 and read again: still one round" 1 "$(rounds_len)"
assert_eq "… stop" stop "$(nx decision)"
assert_eq "… without a merge" False "$(nx merge)"
assert_grep "… because the verify was degraded" "degraded verify" "$(nx reason)"
# #607 r4: the round record keeps the reviewers line incomplete, also after a later read replaces the latest read
round1() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["rounds"][0].get(sys.argv[2]))' "$C/.claude/.idd/state/idd-all-run-7.json" "$1"; }
assert_eq "… and round 1 records the reviewers line incomplete" False "$(round1 reviewers_complete)"
verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover" "## Verify: #7 — round 2"; gate_run
assert_eq "… still after round 2 replaced the latest read" False "$(round1 reviewers_complete)"
assert_eq "… round 2 was recorded, and the latest read is its report" "2 yes" "$(rounds_len) $(python3 -c 'import json,sys; st = json.load(open(sys.argv[1])); print("yes" if st["last_gate"]["report_id"] == st["rounds"][-1]["report_id"] else "no")' "$C/.claude/.idd/state/idd-all-run-7.json")"   # #607 r11

# #607 r4: a latest read written by a gate from before #607 (no coverage field) is what next answered from; when the
# gate replaces it, round 1 keeps it incomplete, so early compares 2 → 1 (fix), not 1 → 1 (stop and merge)
pr_scenario stop-gate-old-last-read; init_state PR PR no no unattended early
rm -f "$S/gh/comments.json"; SEV=MEDIUM verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a"; gate_run
python3 - "$C/.claude/.idd/state/idd-all-run-7.json" <<'EOF'
import json, sys        # the latest read as a gate from before #607 writes it: without the two lines
st = json.load(open(sys.argv[1]))
for key in ("coverage_complete", "reviewers_complete"):
    st["last_gate"].pop(key, None)
json.dump(st, open(sys.argv[1], "w"))
EOF
next_run
assert_eq "an old gate's latest read (no coverage line): round 1 counts 2, fix" fix "$(nx decision)"
SEV=MEDIUM verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a" "## Verify: #7 — round 2"; gate_run; next_run
assert_eq "… round 2 complete with the same MEDIUM: 2 → 1, fix" fix "$(nx decision)"
assert_eq "… each round's to-fix count" "2 1" "$(round_to_fix)"
assert_eq "… and round 1 records the coverage line incomplete" False "$(round1 coverage_complete)"
assert_eq "… and the reviewers line too" False "$(round1 reviewers_complete)"      # #607 r7
# #607 r11: the same report read again replaces a latest read from a gate before #607 (neither line): round 1 keeps
# both lines incomplete, so next does not merge
pr_scenario stop-gate-old-last-reread; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run
python3 - "$C/.claude/.idd/state/idd-all-run-7.json" <<'EOF'
import json, sys        # the latest read as a gate from before #607 writes it: without the two lines
st = json.load(open(sys.argv[1]))
for key in ("coverage_complete", "reviewers_complete"):
    st["last_gate"].pop(key, None)
json.dump(st, open(sys.argv[1], "w"))
EOF
gate_run; next_run
assert_eq "an old gate's latest read, then the same report read again: still one round" 1 "$(rounds_len)"
assert_eq "… round 1 keeps both lines incomplete" "False False" "$(round1 coverage_complete) $(round1 reviewers_complete)"
assert_eq "… and next does not merge" False "$(nx merge)"
# #607 r5: the same report read again as unparseable says nothing about either line: the round keeps both, and once
# the report reads as before, next merges again
pr_scenario stop-gate-reread-unparseable; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; gate_run; next_run
assert_eq "a complete PASS report: stop" stop "$(nx decision)"
assert_eq "… with a merge" True "$(nx merge)"
edit_last_report "1 / 1 requirements addressed" "1 / 2 requirements addressed"; gate_run; next_run
assert_eq "the same report read again as unparseable (a PASS with 1 / 2): still one round" 1 "$(rounds_len)"
assert_eq "… next does not merge" False "$(nx merge)"
assert_eq "… round 1 keeps its coverage line complete" True "$(round1 coverage_complete)"
assert_eq "… and its reviewers line" True "$(round1 reviewers_complete)"
edit_last_report "1 / 2 requirements addressed" "1 / 1 requirements addressed"; gate_run; next_run
assert_eq "read once more as before: stop" stop "$(nx decision)"
assert_eq "… with a merge again" True "$(nx merge)"
# #607 r6: what the gate writes to the latest read, checked directly: incomplete, then complete once the same report
# reads complete, while round 1 keeps both lines incomplete
lastgate() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["last_gate"].get(sys.argv[2]))' "$C/.claude/.idd/state/idd-all-run-7.json" "$1"; }
pr_scenario stop-gate-last-read-up; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; COVER="1 / 2" REVIEWERS="4 / 5" verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run
assert_eq "a report with 1 / 2 and 4 / 5: the latest read records both lines incomplete" "False False" "$(lastgate coverage_complete) $(lastgate reviewers_complete)"
assert_eq "… and so does round 1, from this first read on" "False False" "$(round1 coverage_complete) $(round1 reviewers_complete)"   # #607 r9
edit_last_report "1 / 2 requirements addressed" "1 / 1 requirements addressed"
edit_last_report "4 / 5 reviewers completed" "6 / 6 reviewers completed"; gate_run
assert_eq "… edited to 1 / 1 and 6 / 6 and read again: the latest read records both complete" "True True" "$(lastgate coverage_complete) $(lastgate reviewers_complete)"
assert_eq "… while round 1 keeps both incomplete" "False False" "$(round1 coverage_complete) $(round1 reviewers_complete)"
# #607 r6: the same report read again with other counts adds no round and leaves the round's counts as they were
pr_scenario stop-gate-reread-counts; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run
edit_last_report "0 blocking, 1 in-scope fix" "1 blocking, 0 in-scope fix"
edit_last_report "In-scope fix" "Blocking"; gate_run
assert_eq "the same report read again with its finding now Blocking: still one round" 1 "$(rounds_len)"
assert_eq "… the gate reads 1 Blocking" 1 "$(printf '%s' "$G" | python3 -c 'import json,sys; print(json.load(sys.stdin)["blocking"])')"
assert_eq "… while round 1 keeps 0 Blocking and 1 In-scope fix" "0 1" "$(round1 blocking) $(round1 in_scope)"
# #607 r7: and its LOW count: the gate reads none now, round 1 keeps its 1
assert_eq "… the gate reads no LOW In-scope fix, while round 1 keeps its 1" "0 1" "$(printf '%s' "$G" | python3 -c 'import json,sys; print(json.load(sys.stdin)["low_in_scope"])') $(round1 low_in_scope)"
# #607 r8: the same report read again with a Rejected finding added (and its coverage line now 1 / 2): next stops
# without a merge, as for any latest result that holds a Rejected finding, instead of answering fix for the gap
add_rejected_row() { python3 - "$S/gh/comments.json" <<'EOF'
import json, sys
p = sys.argv[1]
cs = json.load(open(p))
c = cs[-1]
old, new = "0 blocking, 1 in-scope fix", "0 blocking, 1 in-scope fix, 0 follow-up, 1 rejected"
c["body"] = c["body"].replace(old, new).rstrip("\n") + "\n| 2 | LOW | claims X | codex | Rejected |\n"
c["body_html"] = c["body_html"].replace(old, new).replace(
    "</tbody>", "<tr><td>2</td><td>LOW</td><td>claims X</td><td>codex</td><td>Rejected</td></tr>\n</tbody>")
json.dump(cs, open(p, "w"))
EOF
}
pr_scenario stop-gate-reread-rejected; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run; next_run
assert_eq "a report with 0 Blocking and complete lines: stop with a merge" "stop True" "$(nx decision) $(nx merge)"
edit_last_report "1 / 1 requirements addressed" "1 / 2 requirements addressed"; add_rejected_row; gate_run; next_run
assert_eq "… read again with a Rejected finding added: the gate reads it" 1 "$(printf '%s' "$G" | python3 -c 'import json,sys; print(json.load(sys.stdin)["rejected"])')"
assert_eq "… and the latest gate result keeps the count, 1" 1 "$(lastgate rejected)"     # #607 r9
assert_eq "… next stops without a merge" "stop False" "$(nx decision) $(nx merge)"
assert_grep "… because of the Rejected finding" "Rejected" "$(nx reason)"
# #607 r8: three reports in a row, each with 0 Blocking and an incomplete coverage line: each counts one Blocking
# finding, so exhaustive-blocking answers fix, fix, then stops without a merge (1 -> 1 -> 1)
pr_scenario stop-gate-three-gaps; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"
COVER="1 / 2" verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run; next_run
assert_eq "three reports with a coverage gap: round 1 fix" fix "$(nx decision)"
COVER="1 / 2" verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover" "## Verify: #7 — round 2"; gate_run; next_run
assert_eq "… round 2 fix" fix "$(nx decision)"
COVER="1 / 2" verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover" "## Verify: #7 — round 3"; gate_run; next_run
assert_eq "… round 3 stops without a merge" "stop False" "$(nx decision) $(nx merge)"
assert_grep "… because Blocking did not fall (1 → 1 → 1)" "(1 → 1 → 1)" "$(nx reason)"
# #607 r10: a report whose two lines differ (coverage complete, reviewers 4 / 5): each record keeps each line as read
pr_scenario stop-gate-mixed-lines; init_state PR PR no no unattended exhaustive-blocking
rm -f "$S/gh/comments.json"; REVIEWERS="4 / 5" verify_comment me "$SHA" "$(base_of "$SHA")" "$LEFT" "In-scope fix:a LOW leftover"; gate_run
assert_eq "coverage complete and reviewers 4 / 5: the latest read records True False" "True False" "$(lastgate coverage_complete) $(lastgate reviewers_complete)"
assert_eq "… and so does round 1" "True False" "$(round1 coverage_complete) $(round1 reviewers_complete)"

# spec: exhaustive-blocking reaches zero Blocking
new_scenario stop-exb-zero; write_rounds exhaustive-blocking unattended no "2,0,0;1,0,0;0,3,0"; next_run
assert_eq "exhaustive-blocking 2,1,0: stop" stop "$(nx decision)"
assert_eq "exhaustive-blocking 2,1,0: merge with In-scope fix left" True "$(nx merge)"

# spec: exhaustive-blocking stops when Blocking does not fall twice
new_scenario stop-exb-stuck; write_rounds exhaustive-blocking unattended no "2,0,0;2,0,0"; next_run
assert_eq "exhaustive-blocking 2,2: one round without progress, fix again" fix "$(nx decision)"
write_rounds exhaustive-blocking unattended no "2,0,0;2,0,0;2,0,0"; next_run
assert_eq "exhaustive-blocking 2,2,2: stop" stop "$(nx decision)"
assert_eq "exhaustive-blocking 2,2,2: no merge" False "$(nx merge)"
write_rounds exhaustive-blocking unattended no "3,0,0;2,0,0;2,0,0"; next_run
assert_eq "exhaustive-blocking 3,2,2: only one round without progress, fix again" fix "$(nx decision)"

# spec: exhaustive-all keeps going until nothing is left
new_scenario stop-exall; write_rounds exhaustive-all unattended no "3,3,0;2,3,0;1,2,0;1,1,0;0,1,0;0,1,1"; next_run
assert_eq "exhaustive-all round 6 with one LOW in-scope finding: fix" fix "$(nx decision)"
write_rounds exhaustive-all unattended no "3,3,0;2,3,0;1,2,0;1,1,0;0,1,0;0,1,1;0,0,0"; next_run
assert_eq "exhaustive-all round 7 at zero: stop" stop "$(nx decision)"
assert_eq "exhaustive-all round 7 at zero: merge" True "$(nx merge)"
write_rounds exhaustive-all unattended no "5,0,0;5,0,0;5,0,0;5,0,0"; next_run
assert_eq "exhaustive-all has no round limit and no progress rule" fix "$(nx decision)"

# spec: a direct-commit run with a stop mode fixes on its own
new_scenario stop-attended; write_rounds early attended no "1,0,0"; next_run
assert_eq "attended early with 1 Blocking in round 1: fix" fix "$(nx decision)"

# stop modes: what stops every mode, and runs that never merge
new_scenario stop-edges; write_rounds exhaustive-all unattended no "1,0,0" unparseable; next_run
assert_eq "an unparseable latest gate stops" stop "$(nx decision)"
assert_eq "an unparseable latest gate does not merge" False "$(nx merge)"
write_rounds early unattended yes "0,3,3"; next_run
assert_eq "--review with early, nothing to fix: stop" stop "$(nx decision)"
assert_eq "--review never merges" False "$(nx merge)"
# spec-example: idd-pr-hitl-modes / next for a run that never merges, without a stop mode
write_rounds none unattended yes "0,17,6"; next_run   # #654
assert_eq "--review, no stop mode, round 1 with 0 Blocking: stop" stop "$(nx decision)"
assert_eq "--review, no stop mode, 0 Blocking: no merge" False "$(nx merge)"
assert_grep "--review, no stop mode, 0 Blocking: the reason says what such a run fixes" "fixes Blocking findings only" "$(nx reason)"
assert_eq "--review, no stop mode: to_fix counts Blocking only" 0 "$(round_to_fix)"
assert_eq "--review, no stop mode, 0 Blocking: no fix answer is recorded" "None" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("fix_answers"))' "$C/.claude/.idd/state/idd-all-run-7.json")"
write_rounds none unattended yes "2,3,0"; next_run
assert_eq "--review, no stop mode, round 1 with 2 Blocking: fix" fix "$(nx decision)"
assert_eq "--review, no stop mode, 2 Blocking and 3 in scope: to_fix is 2" 2 "$(round_to_fix)"
write_rounds none unattended yes "0,0,0" unparseable; next_run
assert_eq "--review, no stop mode, an unparseable round 1: rounds are left" fix "$(nx decision)"
# spec-example: idd-pr-hitl-modes / next when a finding needs a decision
need_decision() { python3 - "$C/.claude/.idd/state/idd-all-run-7.json" "${1:-both}" <<'PY'
import json, sys
p = sys.argv[1]; st = json.load(open(p)); rows = [{"row": "3", "finding": "widens the Decision"}]
if sys.argv[2] in ("both", "round"): st["rounds"][-1].update(needs_decision=1, needs_decision_rows=rows)
if sys.argv[2] in ("both", "last"): st["last_gate"].update(needs_decision=1, needs_decision_rows=rows)
json.dump(st, open(p, "w"))
PY
}
for mode in none early exhaustive-blocking exhaustive-all; do   # #676
  new_scenario "needs-decision-$mode"; write_rounds $mode unattended no "2,3,0"; need_decision; next_run
  assert_eq "$mode, round 1 with a Needs decision row: stop" stop "$(nx decision)"
  assert_eq "$mode, a Needs decision row: no merge" False "$(nx merge)"
  assert_grep "$mode, a Needs decision row: the reason names it" "row 3 (widens the Decision)" "$(nx reason)"
  assert_eq "$mode, a Needs decision row: decided" True "$(nx decided)"
done
new_scenario needs-decision-reread; write_rounds none unattended no "2,3,0"; need_decision last; next_run
assert_eq "a Needs decision row found on a later read of the same report: stop" stop "$(nx decision)"
pr_scenario needs-decision-run; rm "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 0 blocking, 0 in-scope fix, 1 needs decision" "Needs decision:how wide"; init_state PR PR no no unattended early
gate_run; next_run; assert_grep "the gate records the row for next" "row 1 (how wide)" "$(nx reason)"; run_stage
stop_case "a report with a Needs decision row" "maintainer's decision"
new_scenario next-none; next_run
assert_exit "next without a run state cannot decide" 3 "$RC"
assert_eq "next without a run state answers stop" stop "$(nx decision)"
assert_eq "next without a run state does not merge" False "$(nx merge)"
write_rounds none unattended no "0,3,0"; next_run
assert_eq "no stop mode, unattended round 1: fix" fix "$(nx decision)"
write_rounds none unattended no "0,3,0;0,2,0"; next_run
assert_eq "no stop mode, unattended round 2: stop (two-round limit)" stop "$(nx decision)"
write_rounds none attended no "0,3,0"; next_run
assert_eq "no stop mode, attended round 1: stop" stop "$(nx decision)"
write_rounds none unattended no "1,0,0" unparseable; next_run
assert_eq "no stop mode, unparseable in round 1 of 2: rounds are left (Phase 4 reads the report itself)" fix "$(nx decision)"
assert_eq "no stop mode, unparseable: the answer still carries the round limit" 2 "$(nx limit)"
assert_eq "no stop mode, unparseable: and the round" 1 "$(nx round)"
write_rounds none unattended no "0,3,0" unparseable 2; next_run
assert_eq "no stop mode: a second attempt whose report was missing still counts → stop" stop "$(nx decision)"
assert_eq "no stop mode: the missing report's attempt is round 2" 2 "$(nx round)"
write_rounds none unattended no "1,0,0" not_clean "" 1; next_run
assert_eq "no stop mode, round 1 with a Rejected finding: fix as before #595" fix "$(nx decision)"
assert_eq "no stop mode, round 1 with a Rejected finding: the answer carries the limit" 2 "$(nx limit)"
write_rounds none unattended no "0,0,0" clean 3; next_run
assert_eq "no stop mode, a clean third round: no merge" False "$(nx merge)"
write_rounds early unattended no "0,3,0" not_clean "" 1; next_run
assert_eq "early, a round with a Rejected finding: stop" stop "$(nx decision)"
assert_eq "early, a round with a Rejected finding: no merge" False "$(nx merge)"
write_rounds early unattended no "0,6,0;0,4,0"; next_run
assert_eq "next lists the to-fix count of each round" "6 4" "$(printf '%s' "$NX" | python3 -c 'import json,sys; print(" ".join(str(r["to_fix"]) for r in json.load(sys.stdin)["rounds"]))')"

# spec-example: idd-pr-hitl-modes / the gate writes its answer without following a symbolic link
pr_scenario gate-answer-file; init_state PR PR no no unattended exhaustive-blocking
GF="$C/.claude/.idd/state/idd-all-gate-7.json"
# #623 r23: every gate run of this Example, those run as a command included, goes through a stand-in for
# close-stage.py that refuses a change of working directory and writes down, for each run, whether the gate kept it
WATCH="$S/watched-close-stage.py"; export WATCHED_CS="$CS" WATCH_LOG="$S/watch.log"; : > "$WATCH_LOG"
cat > "$WATCH" <<'EOF'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("close_stage", os.environ["WATCHED_CS"])
cs = importlib.util.module_from_spec(spec); spec.loader.exec_module(cs)
moved, started = [], os.stat(".")
def refuse_move(kind):
    def refused(*a, **k):
        moved.append(kind)
        raise OSError(1, "the gate must not change its working directory")
    return refused
os.chdir, os.fchdir = refuse_move("chdir"), refuse_move("fchdir")
try:
    rc = cs.main(sys.argv[1:])
except BaseException:
    rc = 98
ended = os.stat(".")
bad = bool(moved) or (ended.st_dev, ended.st_ino) != (started.st_dev, started.st_ino)
with open(os.environ["WATCH_LOG"], "a") as fh:
    fh.write(("MOVED " if bad else "kept ") + "command " + " ".join(sys.argv[1:2]) + "\n")
sys.exit(97 if bad else rc)
EOF
CS="$WATCH"
gate_run
G0=$G; RC0=$RC                      # #623 r1: what the gate answers without the flag
assert_eq "gate without --write-answer leaves no gate file" no "$([ -e "$GF" ] && echo yes || echo no)"
gate_write() { G=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")" --write-answer yes 2>"$S/gerr"); RC=$?; }
gate_write
assert_eq "gate --write-answer: the file holds the gate's answer" "$G" "$(cat "$GF")"
assert_eq "… readable by the owner only" 600 "$(python3 -c 'import os,sys; print(format(os.stat(sys.argv[1]).st_mode & 0o777, "o"))' "$GF")"
# #623 r2: the state directory itself a symbolic link: nothing is written through it, and stdout does not change
rm -f "$GF"; mv "$C/.claude/.idd/state" "$S/real-state"; ln -s "$S/real-state" "$C/.claude/.idd/state"
gate_run; GL0=$G; RCL0=$RC
gate_write
assert_eq "a linked state directory: the gate answers as without the flag" "$GL0" "$G"
assert_eq "… with the same exit code" "$RCL0" "$RC"
assert_eq "… writes no gate file through the link" no "$([ -e "$S/real-state/idd-all-gate-7.json" ] && echo yes || echo no)"
assert_grep "… and warns" "answer was not written" "$(cat "$S/gerr")"
assert_grep "… that the previous answer may still be there" "may still be there" "$(cat "$S/gerr")"      # #623 r3
rm "$C/.claude/.idd/state"; mv "$S/real-state" "$C/.claude/.idd/state"
rm -f "$GF"; echo original > "$S/elsewhere"; ln -s "$S/elsewhere" "$GF"
gate_write
assert_eq "a symlink at the gate file: what it points to is unchanged" original "$(cat "$S/elsewhere")"
assert_grep "… the gate warns" "answer was not written" "$(cat "$S/gerr")"
assert_eq "… and answers on stdout exactly as without the flag" "$G0" "$G"
assert_eq "… with the same exit code" "$RC0" "$RC"
# #623 r23: a directory at the name is not replaced by the move: the write fails with its warning, the directory stays
rm -f "$GF"; mkdir "$GF"
gate_write
assert_eq "a directory at the gate file: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_grep "… the gate warns" "answer was not written" "$(cat "$S/gerr")"
assert_eq "… the directory stays" yes "$([ -d "$GF" ] && echo yes || echo no)"
assert_eq "… and no temporary file is left" 0 "$(ls "$C/.claude/.idd/state" | grep -c '\.tmp$')"
rmdir "$GF"
# #623 r4: refused arguments write no answer, but leave no previous one to be read; stdout as without the flag
rm -f "$GF"; printf '{"old": true}\n' > "$GF"
GB0=$(python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "" 2>/dev/null); RCB0=$?
assert_eq "refused arguments without the flag leave the previous answer alone" yes "$([ -e "$GF" ] && echo yes || echo no)"
GB=$(python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "" --write-answer yes 2>/dev/null); RCB=$?
assert_eq "refused arguments with the flag: same stdout" "$GB0" "$GB"
assert_eq "… same exit code" "$RCB0" "$RCB"
assert_eq "… and the previous answer is gone" no "$([ -e "$GF" ] && echo yes || echo no)"
# #623 r5: a value that reads like the flag is not the flag: `--repo --write-answer` is refused, nothing is cleared
rm -f "$GF"; printf '{"old": true}\n' > "$GF"
python3 "$CS" gate --cwd "$C" --issue $N --repo --write-answer yes --sha "$SHA" >/dev/null 2>&1
assert_eq "a value that reads like --write-answer: the previous answer stays as it was" '{"old": true}' "$(cat "$GF" 2>/dev/null)"
# … and --write-answer given twice with the same value still clears it
rm -f "$GF"; printf '{"old": true}\n' > "$GF"
python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "" --write-answer yes --write-answer yes >/dev/null 2>&1
assert_eq "--write-answer twice with the same value: the previous answer is gone" no "$([ -e "$GF" ] && echo yes || echo no)"
# #623 r5: an ancestor that can be passed through but not listed does not stop the gate where the platform can open
# a directory for search only; r6: where it cannot, the gate warns and writes nothing, and an account that lists the
# directory anyway (root) proves nothing either way
SEARCH_OPEN=$(python3 -c 'import os; print("yes" if getattr(os, "O_PATH", 0) or getattr(os, "O_SEARCH", 0) else "no")')
rm -f "$GF"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o111)' "$(dirname "$C")"
LISTED=no; ls "$(dirname "$C")" >/dev/null 2>&1 && LISTED=yes
gate_write
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$(dirname "$C")"
if [ "$LISTED" = yes ]; then
  assert_eq "a search-only ancestor: not tested (this account lists the directory anyway)" skipped skipped
elif [ "$SEARCH_OPEN" = yes ]; then
  assert_eq "a search-only ancestor: the gate file is written" yes "$([ -f "$GF" ] && echo yes || echo no)"
else
  assert_eq "a search-only ancestor without a search-only open: no gate file" no "$([ -e "$GF" ] && echo yes || echo no)"
  assert_grep "… and the gate warns" "answer was not written" "$(cat "$S/gerr")"
fi
# #623 r4: 0600 whatever the umask, also one that takes the owner's read away
rm -f "$GF"; ( umask 477; IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")" --write-answer yes >/dev/null 2>&1 )
assert_eq "under umask 477 the gate file is still 600" 600 "$(python3 -c 'import os,sys; print(format(os.stat(sys.argv[1]).st_mode & 0o777, "o"))' "$GF")"
python3 - "$C/.claude/.idd/state" <<'EOF'
import os, sys            # give back the owner's bits other files lost under that umask
for f in os.listdir(sys.argv[1]):
    p = os.path.join(sys.argv[1], f)
    if os.path.isfile(p) and not os.path.islink(p):
        os.chmod(p, 0o600)
EOF
# Through the gate command itself (#623 r1): os.replace fails, then also os.unlink of the old answer
gate_failing() {
  IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 - "${WATCHED_CS:-$CS}" "$1" "$C" $REPO $N "$SHA" "$(base_of "$SHA")" <<'EOF'
import importlib.util, io, os, sys, contextlib
spec = importlib.util.spec_from_file_location("cs", sys.argv[1]); cs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cs)
how, cwd, repo, n, sha, base = sys.argv[2:]
real_replace, real_unlink = os.replace, os.unlink
SD = os.path.join(os.path.realpath(cwd), ".claude", ".idd", "state")
def sd(p):      # #623 r21: the gate names its files relative to the open state directory and stays where it was
    return os.path.join(SD, os.fsdecode(p))     # started, so what a case puts there itself goes by that path
def gate_file(path):                # only the gate's answer fails: the round record is written as usual
    return os.path.basename(str(path)) == f"idd-all-gate-{n}.json"
def refuse(src, dst, *a, **k):
    if gate_file(dst):
        if os.environ.get("OLD_AT_MOVE"):   # r20: an earlier answer at the name when the move fails, after the gate
            with open(sd(dst), "w") as fh:   # cleared the one there before the report: the cleanup after the failure
                fh.write('{"old": true}\n')  # has to deal with it
        raise OSError(28, "disk full")
    return real_replace(src, dst, *a, **k)
os.replace = refuse
if how in ("no-unlink", "neither"):
    def no_unlink(path, *a, **k):
        if gate_file(path):
            raise PermissionError(13, "read-only directory")
        return real_unlink(path, *a, **k)
    os.unlink = no_unlink
if how == "neither":
    def no_truncate(*a, **k):
        raise OSError(30, "read-only file system")
    os.ftruncate = no_truncate
if how in ("swap-tmp", "swap-tmp-link", "swap-tmp-dir", "swap-tmp-full-dir"):   # #623 r11: another entry put at
    # the temporary name just before the move; r13 a link, r14 a directory (empty, or holding a file)
    def swap_then_replace(src, dst, *a, **k):
        if gate_file(dst) and how in ("swap-tmp-dir", "swap-tmp-full-dir"):
            real_unlink(sd(src))
            os.mkdir(sd(src))
            if how == "swap-tmp-full-dir":
                open(os.path.join(sd(src), "inside"), "w").close()
            return real_replace(src, dst, *a, **k)
        if gate_file(dst):
            if how == "swap-tmp-link":      # r13: a symbolic link to a file outside, not a regular file
                os.symlink(os.environ["TWIN"], sd("swap.tmp"))
            else:
                with open(sd("swap.tmp"), "w") as fh:
                    fh.write('{"other": true}\n')
            os.rename(sd("swap.tmp"), sd(src))
        return real_replace(src, dst, *a, **k)
    os.replace = swap_then_replace
if how == "record" or os.environ.get("RECORD"):   # #623 r11, r13: every step on a gate file name, with its directory
    # r13: with another case (a failed move), the steps that remove or empty the earlier answer are recorded as well
    import atexit, json
    steps = []
    def recorded(kind, real):       # r12: every name the step is given (both ends of a move) and any dir_fd
        def step(*a, **k):
            names = [os.fsdecode(x) for x in a if isinstance(x, (str, bytes, os.PathLike))]
            if any("idd-all-gate-" in n for n in names):
                fds = {key: [os.fstat(v).st_dev, os.fstat(v).st_ino] for key, v in k.items()
                       if key.endswith("dir_fd") and v is not None}
                flags = a[1] if kind == "open" and len(a) > 1 and isinstance(a[1], int) else None
                steps.append([kind, names, os.getcwd(), fds, flags])     # r15: and the flags of an open
            return real(*a, **k)
        return step
    os.open, os.lstat = recorded("open", os.open), recorded("lstat", os.lstat)
    os.replace = recorded("replace", real_replace if how == "record" else os.replace)
    os.rmdir = recorded("rmdir", os.rmdir)          # r17: a directory the move put at the name
    os.unlink = recorded("unlink", real_unlink if how == "record" else os.unlink)
    atexit.register(lambda: open(os.environ["RECORD"], "w").write(json.dumps(steps)))
if how == "swap-tmp-link-stuck":   # #623 r16: a link swapped in, and the name cannot be removed afterwards
    def swap_link_then_replace(src, dst, *a, **k):
        if gate_file(dst):
            os.symlink(os.environ["TWIN"], sd("swap.tmp"))
            os.rename(sd("swap.tmp"), sd(src))
        return real_replace(src, dst, *a, **k)
    os.replace = swap_link_then_replace
    def no_unlink_link(path, *a, **k):
        if gate_file(path):
            raise PermissionError(13, "Permission denied")
        return real_unlink(path, *a, **k)
    os.unlink = no_unlink_link
if how == "swap-tmp-stuck-swapped":   # #623 r17: as swap-tmp-stuck, and another file is put at the name between the
    # gate's removal and its emptying: the emptying must compare against what the gate saw, and leave this one alone
    def swap_then_replace_s(src, dst, *a, **k):
        if gate_file(dst):
            with open(sd("swap.tmp"), "w") as fh:
                fh.write('{"other": true}\n')
            os.rename(sd("swap.tmp"), sd(src))
        return real_replace(src, dst, *a, **k)
    os.replace = swap_then_replace_s
    refused = []
    def no_unlink_then_swap(path, *a, **k):
        if gate_file(path):
            if not refused:
                with open(sd("second.tmp"), "w") as fh:
                    fh.write('{"second": true}\n')
                os.rename(sd("second.tmp"), sd(path))
            refused.append(path)
            raise PermissionError(13, "Permission denied")
        return real_unlink(path, *a, **k)
    os.unlink = no_unlink_then_swap
if how == "swap-tmp-stuck-once":   # #623 r18: as swap-tmp-stuck-swapped, but only the first removal is refused: a
    # second removal by name would take the file put there in between
    def swap_then_replace_o(src, dst, *a, **k):
        if gate_file(dst):
            with open(sd("swap.tmp"), "w") as fh:
                fh.write('{"other": true}\n')
            os.rename(sd("swap.tmp"), sd(src))
        return real_replace(src, dst, *a, **k)
    os.replace = swap_then_replace_o
    refused_once = []
    def no_unlink_once(path, *a, **k):
        if gate_file(path) and not refused_once:
            with open(sd("second.tmp"), "w") as fh:
                fh.write('{"second": true}\n')
            os.rename(sd("second.tmp"), sd(path))
            refused_once.append(path)
            raise PermissionError(13, "Permission denied")
        return real_unlink(path, *a, **k)
    os.unlink = no_unlink_once
if how == "swap-tmp-stuck":   # #623 r15: a regular file swapped in at the temporary name, and the name cannot be
    # removed afterwards: the checked emptying still runs
    def swap_then_replace(src, dst, *a, **k):
        if gate_file(dst):
            with open(sd("swap.tmp"), "w") as fh:
                fh.write('{"other": true}\n')
            os.rename(sd("swap.tmp"), sd(src))
        return real_replace(src, dst, *a, **k)
    os.replace = swap_then_replace
    def no_unlink_here(path, *a, **k):
        if gate_file(path):
            raise PermissionError(13, "read-only directory")
        return real_unlink(path, *a, **k)
    os.unlink = no_unlink_here
if how == "no-lstat":   # #623 r11: the move fails, and the earlier answer's state cannot be read
    real_lstat = os.lstat
    def no_lstat(path, *a, **k):
        if gate_file(path):
            raise PermissionError(13, "permission denied")
        return real_lstat(path, *a, **k)
    os.lstat = no_lstat
if how in ("no-first-lstat", "look-after-move", "look-after-move-link", "look-after-move-stuck", "look-after-move-blind"):
    # #639: only a look at the name inside the write fails: the one before the move (no-first-lstat), with a link there that
    # nothing may replace, or the first one after a move that succeeded (look-after-move…), which left there: the gate's
    # own file; a link (-link); a link that cannot be removed (-stuck); something no look can tell (-blind)
    import traceback
    real_lstat_m, looks, moved_in = os.lstat, [], []
    def lstat_failing(path, *a, **k):
        if how == "look-after-move-blind" and moved_in and str(path).startswith(f"idd-all-gate-{n}.json."):
            raise PermissionError(13, "permission denied")      # every look: the one for the temporary file as well
        if gate_file(path) and any(f.name == "write_gate_answer" for f in traceback.extract_stack()):
            looks.append(path)
            if how == "no-first-lstat" and len(looks) == 1:
                os.symlink(os.environ["TWIN"], sd(path))    # what was there "before the check"
                raise PermissionError(13, "permission denied")
            if how != "no-first-lstat" and moved_in and (how == "look-after-move-blind" or len(looks) == moved_in[0] + 1):
                raise PermissionError(13, "permission denied")
        return real_lstat_m(path, *a, **k)
    os.lstat = lstat_failing
    def move_counting(src, dst, *a, **k):
        if gate_file(dst) and how in ("look-after-move-link", "look-after-move-stuck"):
            os.symlink(os.environ["TWIN"], sd("swap.tmp"))
            os.rename(sd("swap.tmp"), sd(src))
        real_replace(src, dst, *a, **k)
        if gate_file(dst):
            moved_in.append(len(looks))
    os.replace = move_counting
    if how == "look-after-move-stuck":
        def no_unlink_after(path, *a, **k):
            if gate_file(path):
                raise PermissionError(13, "read-only directory")
            return real_unlink(path, *a, **k)
        os.unlink = no_unlink_after
if how == "no-dir-fd":  # #623 r21: a platform that cannot do these steps relative to an open directory (before
    os.supports_dir_fd = set()      # r21, r11: the state directory opened but not entered): nothing is written or removed
if how in ("no-O_NOFOLLOW", "no-O_NONBLOCK", "no-O_DIRECTORY"):    # #623 r22: a platform without one of the flags the
    delattr(os, how[3:])            # guarded opens need: nothing is written or removed there either
if how == "link-after-check":   # #623 r10: a symbolic link put at the name right after the check finds none there
    import traceback
    def replace_seeing_the_name(src, dst, *a, **k):     # the write itself does not fail here; r22: what is at the
        if gate_file(dst):                              # name at the moment of the move is written down
            sys.stderr.write("HARNESS: at the move the name is "
                             + ("the planted link\n" if os.path.islink(sd(dst)) else "not a link\n"))
        return real_replace(src, dst, *a, **k)
    os.replace = replace_seeing_the_name
    real_lstat_c, planted = os.lstat, []
    def check_then_plant(path, *a, **k):    # r21: the check is the write's first look at the name (an lstat relative
        try:                                # to the state directory); the look that clears the earlier answer before
            return real_lstat_c(path, *a, **k)      # the report is read is not it
        finally:
            if gate_file(path) and not planted \
                    and any(f.name == "write_gate_answer" for f in traceback.extract_stack()):
                planted.append(path)
                if not os.path.lexists(sd(path)):
                    os.symlink(os.environ["TWIN"], sd(path))
    os.lstat = check_then_plant
if how == "swapped-removed":   # #623 r8: another file, linked outside, put at the name; then the unlink succeeds
    def swap_then_remove(path, *a, **k):
        if gate_file(path):
            os.link(os.environ["TWIN"], sd("swap.tmp"))
            os.rename(sd("swap.tmp"), sd(path))
        return real_unlink(path, *a, **k)
    os.unlink = swap_then_remove
renamed = []
if how == "cwd-renamed":   # #623 r20, r21: --cwd relative to the directory the gate was started in, which is
    # renamed while the gate clears the previous answer before reading the report: the gate is still in it
    os.replace = real_replace           # the write itself does not fail here
    xdir = os.path.join(os.path.dirname(cwd), "xcwd")
    os.mkdir(xdir); os.chdir(xdir); cwd = os.path.relpath(cwd, xdir)
    real_clear = cs.clear_old_gate_answer
    def clear_then_rename(*a, **k):
        if not renamed:
            renamed.append(xdir + ".moved"); os.rename(xdir, renamed[0])
        return real_clear(*a, **k)
    cs.clear_old_gate_answer = clear_then_rename
if how == "close-fails":   # #623 r23: the state directory's descriptor is closed, and the close reports an error
    os.replace = real_replace           # the write itself does not fail here
    real_open_dir, real_close, state_fds = cs.open_state_dir, os.close, []
    def open_dir_noted(c):
        fd = real_open_dir(c)
        state_fds.append(fd)
        return fd
    cs.open_state_dir = open_dir_noted
    def close_reporting(fd):
        if fd in state_fds:
            state_fds.remove(fd)
            real_close(fd)
            raise OSError(5, "Input/output error")
        return real_close(fd)
    os.close = close_reporting
interrupted = []
if how == "interrupted":   # #623 r19: the gate ends before its write (an interrupt, as a signal would)
    def interrupt(*a, **k):
        interrupted.append(1)
        raise KeyboardInterrupt
    cs.judge_report = interrupt
if how == "swapped":       # #623 r7: the unlink fails after another file was put at the name
    def swap_then_refuse(path, *a, **k):
        if gate_file(path):
            with open(sd("swap.tmp"), "w") as fh:
                fh.write('{"other": true}\n')
            os.rename(sd("swap.tmp"), sd(path))
            raise PermissionError(13, "read-only directory")
        return real_unlink(path, *a, **k)
    os.unlink = swap_then_refuse
# #623 r21: the gate never changes its working directory, in any case of this harness: a call that would is
# refused and fails the case, and so does ending in another directory than the one it started in
real_chdir, moved, started = os.chdir, [], os.stat(".")
def refuse_move(kind):
    def refused(*a, **k):
        moved.append(kind)
        raise OSError(1, "the gate must not change its working directory")
    return refused
os.chdir, os.fchdir = refuse_move("chdir"), refuse_move("fchdir")
out, err = io.StringIO(), io.StringIO()
ended_by = None
try:
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        rc = cs.cmd_gate(["--cwd", cwd, "--repo", repo, "--issue", n, "--sha", sha, "--base", base, "--write-answer", "yes"])
except BaseException as exc:    # r22: a gate that ends by an exception gets the same checks as one that returns
    ended_by, rc = exc, 98
sys.stdout.write(out.getvalue()); sys.stderr.write(err.getvalue())
ended = os.stat(".")
if moved or (ended.st_dev, ended.st_ino) != (started.st_dev, started.st_ino):
    sys.stderr.write(f"HARNESS: the gate changed its working directory ({', '.join(moved) or 'it ended elsewhere'})\n")
    rc = 97
elif ended_by is not None:
    if how == "interrupted" and isinstance(ended_by, KeyboardInterrupt) and interrupted:
        sys.stderr.write("HARNESS: the gate ended by the case's interrupt, while reading the report\n")
        rc = 130    # as the interpreter ends on an interrupt
    else:           # anything else is this harness's failure or the gate's, not the case's expected end
        sys.stderr.write(f"HARNESS: the gate ended by {ended_by.__class__.__name__}: {ended_by}\n")
with open(os.environ["WATCH_LOG"], "a") as fh:      # r23: one line for each run, with those of the command runs
    fh.write(("MOVED " if rc == 97 else "kept ") + "harness " + how + "\n")
if renamed:                             # r20: the directory made for the cwd-renamed case goes
    real_chdir("/"); os.rmdir(renamed[0])
sys.exit(rc)
EOF
}
rm -f "$GF"; printf '{"old": true}\n' > "$GF"
G=$(OLD_AT_MOVE=1 gate_failing replace 2>"$S/gerr"); RC=$?
assert_eq "a failed write: the gate answers on stdout exactly as without the flag" "$G0" "$G"
assert_eq "… with the same exit code" "$RC0" "$RC"
assert_grep "… and warns" "answer was not written" "$(cat "$S/gerr")"
assert_eq "a failed write removes the previous answer" no "$([ -e "$GF" ] && echo yes || echo no)"
printf '{"old": true}\n' > "$GF"
G=$(OLD_AT_MOVE=1 gate_failing no-unlink 2>"$S/gerr"); RC=$?
assert_eq "a failed write that cannot remove the previous answer: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… and the previous answer is emptied, so append reads none" 0 "$(wc -c < "$GF" | tr -d ' ')"
assert_grep "… it warns that the answer was not written" "answer was not written" "$(cat "$S/gerr")"
assert_eq "… and not that the previous one is still there" 0 "$(grep -c 'may still be there' "$S/gerr")"
printf '{"old": true}\n' > "$GF"
G=$(OLD_AT_MOVE=1 gate_failing neither 2>"$S/gerr"); RC=$?
assert_eq "neither removed nor emptied: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_grep "… and the warning says the previous answer may still be there" "may still be there" "$(cat "$S/gerr")"
assert_eq "… in the warning about the failed write itself" 1 "$(grep -c 'answer was not written.*may still be there' "$S/gerr")"
rm -f "$GF"; printf '{"old": true}\n' > "$GF"
G=$(gate_failing swapped 2>"$S/gerr"); RC=$?
assert_eq "another file put at the name before emptying: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… the other file is not emptied" '{"other": true}' "$(cat "$GF")"
assert_grep "… and the warning says the previous answer may still be there" "may still be there" "$(cat "$S/gerr")"
rm -f "$GF" "$S/outside"; printf '{"old": true}\n' > "$GF"; printf '{"outside": true}\n' > "$S/outside"
G=$(TWIN="$S/outside" gate_failing swapped-removed 2>"$S/gerr"); RC=$?
assert_eq "a file put at the name before a removal that succeeds: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… the name is gone" no "$([ -e "$GF" ] && echo yes || echo no)"
assert_eq "… and the path outside keeps its content" '{"outside": true}' "$(cat "$S/outside")"
rm -f "$S/outside"
# #623 r10: a link put at the name after the check is replaced by the move, not written through
rm -f "$GF" "$S/outside"; printf '{"outside": true}\n' > "$S/outside"
G=$(TWIN="$S/outside" gate_failing link-after-check 2>"$S/gerr"); RC=$?
assert_eq "a link put at the name after the check: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… the name is a regular file, not the link" yes "$([ -f "$GF" ] && [ ! -L "$GF" ] && echo yes || echo no)"
assert_eq "… holding this round's answer" "$G" "$(cat "$GF")"
assert_eq "… readable by the owner only" 600 "$(python3 -c 'import os,sys; print(format(os.stat(sys.argv[1]).st_mode & 0o777, "o"))' "$GF")"
assert_eq "… the file the link led to keeps its content" '{"outside": true}' "$(cat "$S/outside")"
assert_eq "… and no temporary file is left" 0 "$(ls "$C/.claude/.idd/state" | grep -c '\.tmp$')"
assert_eq "… and the gate does not warn" 0 "$(grep -c 'answer was not written' "$S/gerr")"
assert_eq "… and the name was that link at the moment of the move" 1 "$(grep -c 'HARNESS: at the move the name is the planted link' "$S/gerr")"   # r21, r22
rm -f "$S/outside"
# #623 r11: another file put at the temporary name just before the move is not published as this round's answer
rm -f "$GF"
G=$(gate_failing swap-tmp 2>"$S/gerr"); RC=$?
assert_eq "another file at the temporary name: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_grep "… the gate warns" "answer was not written" "$(cat "$S/gerr")"
assert_eq "… and leaves no file at the name" no "$([ -e "$GF" ] && echo yes || echo no)"
# #623 r11: every step of a write names its file relative to the state directory and runs in it
rm -f "$GF" "$S/steps.json"
G=$(RECORD="$S/steps.json" gate_failing record 2>"$S/gerr"); RC=$?
assert_eq "a recorded write: same stdout" "$G0" "$G"
assert_eq "… the gate file holds the answer" "$G" "$(cat "$GF")"
# The program is written to a file first (#532): bash 3.2 reads the quote in a comment of a here-document inside
# $(...) as the start of a string, and the whole scenario did not parse.
cat > "$S/placed.py" <<'EOF'
import json, os, sys
steps, state = json.load(open(sys.argv[1])), os.path.realpath(sys.argv[2])
here = os.stat(state)
kinds = {s[0] for s in steps}
made = [s for s in steps if s[0] == "open" and s[1][0].endswith(".tmp")]   # r15: made exclusively
def placed(s):  # r21: a name without a directory, the state directory's descriptor for each end, not run inside it
    want = {"src_dir_fd", "dst_dir_fd"} if s[0] == "replace" else {"dir_fd"}
    return (all("/" not in n for n in s[1]) and set(s[3]) == want and os.path.realpath(s[2]) != state
            and all(v == [here.st_dev, here.st_ino] for v in s[3].values()))
good = ({"open", "lstat", "replace"} <= kinds and any(s[0] == "replace" and len(s[1]) == 2 for s in steps)
        and bool(made) and all(s[4] is not None and s[4] & os.O_CREAT and s[4] & os.O_EXCL for s in made)
        and all(placed(s) for s in steps))
print("ok" if good else steps)
EOF
assert_eq "… every step names its file without a directory and is given the state directory's descriptor, the gate staying where it was started" ok "$(python3 "$S/placed.py" "$S/steps.json" "$C/.claude/.idd/state")"
# #623 r13: a symbolic link put at the temporary name before the move is removed, not left to block later gates
rm -f "$GF" "$S/outside"; printf '{"outside": true}\n' > "$S/outside"
G=$(TWIN="$S/outside" gate_failing swap-tmp-link 2>"$S/gerr"); RC=$?
assert_eq "a link at the temporary name: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_grep "… the gate warns" "answer was not written" "$(cat "$S/gerr")"
assert_eq "… nothing is left at the name, not even a link" no "$([ -e "$GF" ] || [ -L "$GF" ] && echo yes || echo no)"
assert_eq "… and the file the link led to keeps its content" '{"outside": true}' "$(cat "$S/outside")"
rm -f "$S/outside"
# #623 r14: an empty directory put at the temporary name is removed; one holding a file stays, and the gate says the
# previous answer may still be there
rm -rf "$GF"
G=$(gate_failing swap-tmp-dir 2>"$S/gerr"); RC=$?
assert_eq "an empty directory at the temporary name: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… nothing is left at the name" no "$([ -e "$GF" ] || [ -L "$GF" ] && echo yes || echo no)"
assert_grep "… and the gate warns that the answer was not written" "answer was not written" "$(cat "$S/gerr")"   # r15
# #623 r16: a link swapped in, at a name that cannot be removed afterwards: it stays, and the warning names it and why
rm -f "$GF" "$S/outside"; printf '{"outside": true}\n' > "$S/outside"
G=$(TWIN="$S/outside" gate_failing swap-tmp-link-stuck 2>"$S/gerr"); RC=$?
assert_eq "a link at the temporary name that cannot be removed: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… the link stays" yes "$([ -L "$GF" ] && echo yes || echo no)"
assert_grep "… the warning says the previous answer may still be there" "may still be there" "$(cat "$S/gerr")"
assert_grep "… names the link that could not be removed" "a symbolic link that could not be removed" "$(cat "$S/gerr")"
assert_grep "… and why" "Permission denied" "$(cat "$S/gerr")"
assert_eq "… and the file it leads to keeps its content" '{"outside": true}' "$(cat "$S/outside")"
rm -f "$GF" "$S/outside"
# #623 r15: a regular file swapped in, at a name that cannot be removed afterwards: it is emptied, as an earlier answer
rm -rf "$GF"
G=$(gate_failing swap-tmp-stuck 2>"$S/gerr"); RC=$?
assert_eq "a file at the temporary name that cannot be removed: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… it is emptied, so append reads no answer" 0 "$(wc -c < "$GF" | tr -d ' ')"
assert_grep "… and the gate warns that the answer was not written" "answer was not written" "$(cat "$S/gerr")"
rm -f "$GF"
rm -rf "$GF"
G=$(gate_failing swap-tmp-full-dir 2>"$S/gerr"); RC=$?
assert_eq "a directory holding a file at the temporary name: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… it stays, as it is" yes "$([ -d "$GF" ] && [ -e "$GF/inside" ] && echo yes || echo no)"
assert_grep "… and the warning says the previous answer may still be there" "may still be there" "$(cat "$S/gerr")"
assert_grep "… naming why it could not be removed" "Directory not empty" "$(cat "$S/gerr")"     # r16
rm -rf "$GF"
# #623 r13: the steps that remove the earlier answer after a failed move, and those that empty it when it cannot be
# removed, name it relative to the state directory and run in it
steps_after_move() { python3 - "$S/steps.json" "$1" <<'EOF'
import json, sys        # r20: a step of this kind on the gate file name after the (failed) move into that name
steps, kind = json.load(open(sys.argv[1])), sys.argv[2]
moves = [i for i, s in enumerate(steps) if s[0] == "replace" and "idd-all-gate-7.json" in s[1]]
after = [i for i, s in enumerate(steps) if s[0] == kind and s[1] == ["idd-all-gate-7.json"] and moves and i > moves[0]]
print("ok" if after else steps)
EOF
}
steps_ok() { python3 - "$S/steps.json" "$C/.claude/.idd/state" "$1" <<'EOF'
import json, os, sys
steps, state, kind = json.load(open(sys.argv[1])), os.path.realpath(sys.argv[2]), sys.argv[3]
here = os.stat(state)
def placed(s):  # r21: a name without a directory, the state directory's descriptor for each end, not run inside it
    want = {"src_dir_fd", "dst_dir_fd"} if s[0] == "replace" else {"dir_fd"}
    return (all("/" not in n for n in s[1]) and set(s[3]) == want and os.path.realpath(s[2]) != state
            and all(v == [here.st_dev, here.st_ino] for v in s[3].values()))
good = any(s[0] == kind and s[1] == ["idd-all-gate-7.json"] for s in steps) and all(placed(s) for s in steps)
print("ok" if good else steps)
EOF
}
rm -f "$GF" "$S/steps.json"; printf '{"old": true}\n' > "$GF"
G=$(OLD_AT_MOVE=1 RECORD="$S/steps.json" gate_failing replace 2>"$S/gerr"); RC=$?
assert_eq "a failed move recorded: the earlier answer is removed" no "$([ -e "$GF" ] && echo yes || echo no)"
assert_eq "… by a removal relative to the state directory's descriptor" ok "$(steps_ok unlink)"
assert_eq "… after the failed move" ok "$(steps_after_move unlink)"
rm -f "$GF" "$S/steps.json"; printf '{"old": true}\n' > "$GF"
G=$(OLD_AT_MOVE=1 RECORD="$S/steps.json" gate_failing no-unlink 2>"$S/gerr"); RC=$?
assert_eq "… and when it cannot be removed, it is emptied" 0 "$(wc -c < "$GF" | tr -d ' ')"
assert_eq "… by a reopening relative to the state directory's descriptor" ok "$(steps_ok open)"
assert_eq "… after the failed move" ok "$(steps_after_move open)"
# #623 r17: the removal of an empty directory the move put at the name is relative to the state directory too
rm -rf "$GF" "$S/steps.json"
G=$(RECORD="$S/steps.json" gate_failing swap-tmp-dir 2>"$S/gerr"); RC=$?
assert_eq "an empty directory at the name, recorded: it is removed" no "$([ -e "$GF" ] && echo yes || echo no)"
assert_eq "… by an rmdir relative to the state directory's descriptor" ok "$(steps_ok rmdir)"
rm -rf "$GF" "$S/steps.json"
# #623 r17: a file put at the name after the gate saw what the move left there is not emptied
G=$(gate_failing swap-tmp-stuck-swapped 2>"$S/gerr"); RC=$?
assert_eq "a file put at the name between the gate's removal and its emptying: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… that file is left as it is" '{"second": true}' "$(cat "$GF")"
assert_grep "… and the warning says the previous answer may still be there" "may still be there" "$(cat "$S/gerr")"
rm -f "$GF"
# #623 r18: the same, but the name could be removed a second time: the gate does not remove it by name again
G=$(gate_failing swap-tmp-stuck-once 2>"$S/gerr"); RC=$?
assert_eq "the name removable the second time: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… the file put there in between is left as it is" '{"second": true}' "$(cat "$GF" 2>/dev/null)"
assert_grep "… and the warning gives why the first removal failed" "not removed: Permission denied" "$(cat "$S/gerr")"
rm -f "$GF"
rm -f "$GF" "$S/steps.json"
# spectra-scenario: idd-pr-hitl-modes / one look at the answer file fails / a look at the name that fails
rm -f "$GF" "$S/outside"; printf '{"outside": true}\n' > "$S/outside"
G=$(TWIN="$S/outside" gate_failing no-first-lstat 2>"$S/gerr"); RC=$?
assert_eq "the look before the write fails: same stdout and exit code" "$G0|$RC0" "$G|$RC"
assert_grep "… it warns that the answer was not written" "answer was not written" "$(cat "$S/gerr")"
assert_true "… and the link that was there is not replaced" '[ -L "$GF" ]'
assert_eq "… nor written through" '{"outside": true}' "$(cat "$S/outside")"
assert_eq "… and no temporary file is left" 0 "$(ls "$C/.claude/.idd/state" | grep -c 'gate-7.json\..*tmp')"
rm -f "$GF"; G=$(TWIN="$S/outside" gate_failing look-after-move 2>"$S/gerr"); RC=$?
assert_eq "the first look after the move fails: same stdout and exit code" "$G0|$RC0" "$G|$RC"
assert_grep "… it warns that the name could not be looked at after the move" "could not be looked at after the move" "$(cat "$S/gerr")"
assert_eq "… and leaves nothing at the name" no "$([ -e "$GF" ] || [ -L "$GF" ] && echo yes || echo no)"
rm -f "$GF"; G=$(TWIN="$S/outside" gate_failing look-after-move-link 2>"$S/gerr"); RC=$?
assert_eq "the first look after the move fails, with a link at the name: same stdout and exit code" "$G0|$RC0" "$G|$RC"
assert_eq "… the link is removed" no "$([ -L "$GF" ] && echo yes || echo no)"
assert_eq "… and what it led to is as it was" '{"outside": true}' "$(cat "$S/outside")"
rm -f "$GF"; G=$(TWIN="$S/outside" gate_failing look-after-move-stuck 2>"$S/gerr"); RC=$?
assert_eq "… with a link that cannot be removed: same stdout and exit code" "$G0|$RC0" "$G|$RC"
assert_grep "… the warning names the link and why it stays" "idd-all-gate-7.json is a symbolic link that could not be removed (read-only directory)" "$(cat "$S/gerr")"
rm -f "$GF"; G=$(TWIN="$S/outside" gate_failing look-after-move-blind 2>"$S/gerr"); RC=$?
assert_eq "no look after the move works: same stdout and exit code" "$G0|$RC0" "$G|$RC"
assert_grep "… and the warning says the previous answer may still be there" "may still be there" "$(cat "$S/gerr")"
assert_grep "… and why the look failed" "PermissionError: [Errno 13] permission denied" "$(cat "$S/gerr")"
refute_grep "… not that the temporary file, which was moved, is not there" "FileNotFoundError" "$(cat "$S/gerr")"
rm -f "$GF"
# #623 r19: a gate that ends before its write (interrupted) leaves no earlier answer for the next block
rm -f "$GF"; printf '{"old": true}\n' > "$GF"
G=$(gate_failing interrupted 2>"$S/gerr"); RC=$?
assert_eq "a gate interrupted before its write: it ends by that interrupt" 130 "$RC"
assert_eq "… raised where the case raises it, the working directory unchanged" 1 "$(grep -c "HARNESS: the gate ended by the case's interrupt" "$S/gerr")"   # r22
assert_eq "… and the earlier answer is gone" no "$([ -e "$GF" ] && echo yes || echo no)"
# #623 r20, r21: --cwd relative to the directory the gate was started in, renamed while the previous answer is
# cleared: the gate never left that directory, so it answers as without the flag and writes that answer
rm -f "$GF"; printf '{"old": true}\n' > "$GF"
G=$(gate_failing cwd-renamed 2>"$S/gerr"); RC=$?
assert_eq "--cwd relative to a directory renamed during the clear: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… and the gate file holds that answer" "$G" "$(cat "$GF" 2>/dev/null)"
assert_eq "… and the gate did not change its working directory" 0 "$(grep -c 'HARNESS' "$S/gerr")"
# #623 r23: the state directory's descriptor fails to close, when the earlier answer is cleared and when this one is
# written: only warnings
rm -f "$GF"
G=$(gate_failing close-fails 2>"$S/gerr"); RC=$?
assert_eq "the state directory's descriptor not closing: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… the gate file holds that answer" "$G" "$(cat "$GF" 2>/dev/null)"
assert_eq "… and the gate warns both times" 2 "$(grep -c 'could not be closed' "$S/gerr")"
rm -f "$GF"
# #623 r11: the move fails and the earlier answer's state cannot be read; then (r21) the platform cannot do the steps
# relative to an open directory
rm -f "$GF"; printf '{"old": true}\n' > "$GF"
G=$(gate_failing no-lstat 2>"$S/gerr"); RC=$?
assert_eq "the earlier answer's state unreadable: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_grep "… and the warning says it may still be there" "may still be there" "$(cat "$S/gerr")"
assert_eq "… the earlier answer is as it was" '{"old": true}' "$(cat "$GF")"
rm -f "$GF"; printf '{"old": true}\n' > "$GF"
G=$(gate_failing no-dir-fd 2>"$S/gerr"); RC=$?
assert_eq "no steps relative to an open directory on this platform: same stdout" "$G0" "$G"
assert_eq "… same exit code" "$RC0" "$RC"
assert_grep "… and the warning says it may still be there" "may still be there" "$(cat "$S/gerr")"
assert_eq "… the earlier answer is as it was" '{"old": true}' "$(cat "$GF")"
without_flag() {    # #623 r22: a platform without a flag the guarded opens need (a function: a top-level loop
  rm -f "$GF"; printf '{"old": true}\n' > "$GF"     # would start a new scenario for run_parallel.py)
  G=$(gate_failing "no-$1" 2>"$S/gerr"); RC=$?
  assert_eq "a platform without $1: same stdout" "$G0" "$G"
  assert_eq "… same exit code" "$RC0" "$RC"
  assert_grep "… and the warning says it may still be there" "may still be there" "$(cat "$S/gerr")"
  assert_eq "… the earlier answer is as it was" '{"old": true}' "$(cat "$GF")"
  assert_eq "… and no temporary file is made" 0 "$(ls "$C/.claude/.idd/state" | grep -c '\.tmp$')"
}
without_flag O_NOFOLLOW; without_flag O_NONBLOCK; without_flag O_DIRECTORY
rm -f "$GF"
rm -f "$GF" "$S/twin"; printf '{"old": true}\n' > "$GF"; ln "$GF" "$S/twin"
G=$(gate_failing no-unlink 2>"$S/gerr"); RC=$?
assert_eq "a hard-linked previous answer: same stdout" "$G0" "$G"           # #623 r3
assert_eq "… same exit code" "$RC0" "$RC"
assert_eq "… not emptied: the other path keeps its content" '{"old": true}' "$(cat "$S/twin")"
assert_grep "… and the warning says it may still be there" "may still be there" "$(cat "$S/gerr")"
rm -f "$GF" "$S/twin"
assert_eq "… and leaves no temporary file" 0 "$(ls "$C/.claude/.idd/state" | grep -c '^idd-all-gate-7.json\..*\.tmp$')"
# #623 r23: no gate run of this Example changed its working directory or tried to, and every one of them was watched:
# the runs as a command (the counts change with the cases above)
assert_eq "no gate run of this Example changed its working directory" 0 "$(grep -c '^MOVED' "$WATCH_LOG")"
assert_eq "… the gate runs as a command were watched" 12 "$(grep -c '^kept command gate$' "$WATCH_LOG")"
assert_eq "… and the runs through the failing stand-ins" 32 "$(grep -c '^kept harness ' "$WATCH_LOG")"
CS="$WATCHED_CS"
# spectra-scenario: idd-pr-hitl-modes / the answer file goes with the run / reset and init remove the answer file
gate_file_of() { echo "$C/.claude/.idd/state/idd-all-gate-7.json"; }
pr_scenario gate-file-goes; printf '{"old": true}\n' > "$(gate_file_of)"
python3 "$CS" reset --cwd "$C" --issue $N; assert_exit "reset with the gate's answer there: exit 0" 0 $?
assert_eq "reset: the run and the gate's answer are gone" "no no" "$([ -e "$C/.claude/.idd/state/idd-all-run-7.json" ] && echo yes || echo no) $([ -e "$(gate_file_of)" ] && echo yes || echo no)"
pr_scenario gate-file-goes-kept; printf '{"old": true}\n' > "$(gate_file_of)"
python3 "$CS" reset --cwd "$C" --issue $N --keep-stopped yes 2>/dev/null; assert_exit "reset --keep-stopped of a stopped run: exit 0" 0 $?
assert_eq "reset --keep-stopped: the run stays, the gate's answer is gone" "yes no" "$([ -e "$C/.claude/.idd/state/idd-all-run-7.json" ] && echo yes || echo no) $([ -e "$(gate_file_of)" ] && echo yes || echo no)"
pr_scenario gate-file-late; P="$S/pause"   # the gate writes its answer after the first look of reset, before it has the lock
IDD_RESET_PAUSE="$P" python3 "$CS" reset --cwd "$C" --issue $N 2> "$S/err" & RP=$!
wait_for "$P.checked"; printf '{"late": true}\n' > "$(gate_file_of)"; : > "$P.go"; wait "$RP"; assert_exit "reset, an answer written after its first look: exit 0" 0 $?
assert_eq "reset, an answer written after its first look: the run and that answer are gone" "no no" "$([ -e "$C/.claude/.idd/state/idd-all-run-7.json" ] && echo yes || echo no) $([ -e "$(gate_file_of)" ] && echo yes || echo no)"
pr_scenario gate-file-other-run; printf '{"old": true}\n' > "$(gate_file_of)"
python3 "$CS" reset --cwd "$C" --issue $N --run-id fedcba9876543210 2>/dev/null; assert_exit "reset for another run: exit 4" 4 $?
assert_true "reset for another run: the gate's answer stays" '[ -e "$(gate_file_of)" ]'
init_state PR PR no no unattended; assert_true "init over an earlier run: its gate's answer is gone" '[ ! -e "$(gate_file_of)" ]'
new_scenario gate-file-nothing; python3 "$CS" reset --cwd "$C" --issue $N; assert_exit "reset with nothing there: exit 0" 0 $?
assert_true "reset with nothing there: no state folder is made" '[ ! -e "$C/.claude/.idd/state" ]'

# spec: the same report read twice is one round
pr_scenario stop-gate-rounds; init_state PR PR no no unattended early
gate_run; gate_run
assert_eq "gate: the same report read twice is one round" 1 "$(rounds_len)"
assert_eq "gate: prints the round number" 1 "$(printf '%s' "$G" | field round)"
verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; gate_run
assert_eq "gate: a new report is a new round" 2 "$(rounds_len)"
gate_run
assert_eq "gate: reading round 2's report again keeps 2 rounds" 2 "$(rounds_len)"
attempts_len() { python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1])).get("attempts") or []))' "$C/.claude/.idd/state/idd-all-run-7.json"; }
assert_eq "gate: a new report on the same commit is a new attempt (a fix pass that made no commit counts)" 2 "$(attempts_len)"

# spec: flag over config, and values outside the three (the init half; the skill resolves flag and config)
new_scenario stop-init
python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch b --default main --review no --in-chain no --merged-branch delete --rest-root none --rest-token none >/dev/null 2>&1
assert_exit "init: a missing --stop is a usage error" 64 $?
python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch b --default main --review no --in-chain no --stop fast --merged-branch delete --rest-root none --rest-token none >/dev/null 2>&1
assert_exit "init: --stop fast is a usage error" 64 $?
  for m in none early exhaustive-blocking exhaustive-all; do   # indented: run_parallel.py starts a new scenario at a top-level for
  python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch b --default main --review no --in-chain no --stop "$m" --merged-branch delete --rest-root none --rest-token none >/dev/null
  assert_eq "init: --stop $m is recorded" "$([ "$m" = none ] && echo None || echo "$m")" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("verify_stop", "<missing>"))' "$C/.claude/.idd/state/idd-all-run-7.json")"
  done

# spec: a stop-mode run merges a reviewed commit that is not clean
new_scenario stop-merge-notclean; git -C "$C" checkout -q -b idd/7-x; work_commit "feat: thing (#7)"; pr_fixture "$SHA"
verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 0 blocking, 1 in-scope fix" "In-scope fix:a LOW leftover"
init_state PR PR no no unattended early; gate_run; run_stage
assert_eq "early, a FAIL round with nothing to fix: merged" merged "$(printf '%s' "$OUT" | field status)"
assert_exit "early, a FAIL round with nothing to fix: exit" 0 "$RC"

new_scenario stop-merge-nomode; git -C "$C" checkout -q -b idd/7-x; work_commit "feat: thing (#7)"; pr_fixture "$SHA"
verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 0 blocking, 1 in-scope fix" "In-scope fix:a LOW leftover"
init_state PR; gate_run; run_stage
stop_case "no stop mode, the same FAIL round" "verify gate"

new_scenario stop-merge-blocking; git -C "$C" checkout -q -b idd/7-x; work_commit "feat: thing (#7)"; pr_fixture "$SHA"
verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 1 blocking" "Blocking:a real problem"
init_state PR PR no no unattended early; gate_run; run_stage
stop_case "early, a round with Blocking" "stop mode early"

new_scenario stop-merge-stale; git -C "$C" checkout -q -b idd/7-x; work_commit "feat: thing (#7)"; pr_fixture "$SHA"
verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 0 blocking, 1 in-scope fix" "In-scope fix:a LOW leftover"
init_state PR PR no no unattended early; gate_run
verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 0 blocking, 1 in-scope fix" "In-scope fix:a LOW leftover"; NO_PREGATE=1 run_stage
stop_case "early, a report the round record has not seen" "not the round"

# two rounds of one PR: round 1 on the first commit, round 2 on a fix commit
two_rounds() { # name mode "verdict1" "rows1" "verdict2" "rows2"
  new_scenario "$1"; git -C "$C" checkout -q -b idd/7-x; work_commit "feat: thing (#7)"; pr_fixture "$SHA"
  init_state PR PR no no unattended "$2"
  verify_comment me "$SHA" "$(base_of "$SHA")" "$3" "$4"; gate_run
  work_commit "fix: address verify finding (#7)"; pr_fixture "$SHA"
  verify_comment me "$SHA" "$(base_of "$SHA")" "$5" "$6"; gate_run
}
# spec: early stops when the count stops falling and merges with no Blocking (the run itself, findings above LOW)
SEV=MEDIUM two_rounds stop-run-early-flat early "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:a;In-scope fix:b" \
  "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:c;In-scope fix:d"; run_stage
assert_eq "early 2 → 2 with MEDIUM findings: the run merges the reviewed commit" merged "$(printf '%s' "$OUT" | field status)"
assert_output_grep "early: the squash body names the stop mode" "after stop mode early" "$S/gh/calls.log"
# spec: exhaustive-blocking reaches zero Blocking (the run itself)
SEV=MEDIUM two_rounds stop-run-exb exhaustive-blocking "**FAIL** — 1 blocking, 3 in-scope fix" "Blocking:x;In-scope fix:a;In-scope fix:b;In-scope fix:c" \
  "**FAIL** — 0 blocking, 3 in-scope fix" "In-scope fix:a;In-scope fix:b;In-scope fix:c"; run_stage
assert_eq "exhaustive-blocking at 0 Blocking with 3 MEDIUM left: merged" merged "$(printf '%s' "$OUT" | field status)"
# spec: a stop-mode merge passes the clean merge's coverage and reviewers checks
COVER="3 / 5" SEV=MEDIUM two_rounds stop-run-cover early "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:a;In-scope fix:b" \
  "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:c;In-scope fix:d"; run_stage
stop_case "early, coverage 3 / 5" "coverage line"
REVIEWERS="" SEV=MEDIUM two_rounds stop-run-noreviewers early "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:a;In-scope fix:b" \
  "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:c;In-scope fix:d"; run_stage
stop_case "early, no reviewers line" "reviewers line"
# no stop mode: a report the round record never saw does not merge
pr_scenario stop-nomode-unseen; gate_run; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; NO_PREGATE=1 run_stage
stop_case "no stop mode, a newer report Phase 4 never judged" "never judged"
# gate: a broken round record fails the gate closed
pr_scenario stop-gate-broken; echo '{"repo": "o/r", "issue": 7, "rounds": "x"}' > "$C/.claude/.idd/state/idd-all-run-7.json"; gate_run
assert_exit "gate: a round record that is not a list is unparseable" 2 "$RC"
assert_eq "gate: … and says so" unparseable "$(printf '%s' "$G" | field status)"

# spec (fix round 1): a result already answered with fix stops the loop
new_scenario stop-fix-answered; write_rounds early unattended no "0,3,0"; next_run
assert_eq "early round 1 with 3 to fix: fix" fix "$(nx decision)"
next_run
assert_eq "the same result asked again (no new report, no new commit): stop" stop "$(nx decision)"
assert_eq "the same result asked again: no merge" False "$(nx merge)"
assert_grep "the same result asked again: the reason says so" "no new report or commit" "$(nx reason)"
write_rounds none unattended no "0,3,0"; next_run; next_run
assert_eq "no stop mode: the same result asked again also stops" stop "$(nx decision)"
# spec (fix round 1): a serious In-scope finding left unfixed is not merged
SEV=HIGH two_rounds stop-run-high early "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:a;In-scope fix:b" \
  "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:c;In-scope fix:d"; run_stage
stop_case "early, two HIGH In-scope fix findings left" "HIGH"
# … and the close stage checks it itself: a round record without high_in_scope (next cannot see it) still stops
SEV=HIGH two_rounds stop-run-high-cs early "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:a;In-scope fix:b" \
  "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:c;In-scope fix:d"
python3 - "$C/.claude/.idd/state/idd-all-run-7.json" <<'PY'
import json, sys
p = sys.argv[1]; st = json.load(open(p))
for r in st["rounds"]:
    r.pop("high_in_scope", None)
json.dump(st, open(p, "w"))
PY
NO_PREGATE=1 run_stage
stop_case "early, HIGH In-scope fix left and not in the round record" "CRITICAL, HIGH, P0 or P1"
# verify r2 #1: a stop-mode merge checks that the report it re-reads has the counts the round record holds
SEV=MEDIUM two_rounds stop-run-counts exhaustive-all "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:a;In-scope fix:b" \
  "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:c;In-scope fix:d"
python3 - "$C/.claude/.idd/state/idd-all-run-7.json" <<'PY'
import json, sys
p = sys.argv[1]; st = json.load(open(p)); st["rounds"][-1]["in_scope"] = 0; json.dump(st, open(p, "w"))
PY
NO_PREGATE=1 run_stage
stop_case "exhaustive-all, a round record whose counts differ from the report" "does not match"
# verify r2 #2: without a stop mode, a round with no report on the same commit is still a round
new_scenario stop-nomode-noreport; git -C "$C" checkout -q -b idd/7-x; work_commit "feat: thing (#7)"; pr_fixture "$SHA"
init_state PR PR no no unattended none
verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 1 blocking" "Blocking:x"; gate_run; next_run
assert_eq "no stop mode, round 1 with a Blocking finding: fix" fix "$(nx decision)"
# round 2's newest verify comment is a PR-mode pointer: the gate reads no report id (the same as a failed fetch)
verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE" "" "## Verify (via PR #9) — round 2"; gate_run
assert_eq "no stop mode: round 2 without a branch-mode report has no report id" "<missing>" "$(printf '%s' "$G" | field comment_id)"
assert_eq "no stop mode: a second round with no report on the same commit is a second attempt" 2 "$(attempts_len)"
next_run
assert_eq "no stop mode: … and the two-round limit stops the loop" stop "$(nx decision)"
# verify r2 #3: a result next answered with fix is not merged when it later reads clean
new_scenario stop-nomode-laterclean; git -C "$C" checkout -q -b idd/7-x; work_commit "feat: thing (#7)"; pr_fixture "$SHA"
init_state PR PR no no unattended none
verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"
python3 - "$S/gh/comments.json" "$S/html.stash" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); open(sys.argv[2], "w").write(d[-1].pop("body_html")); json.dump(d, open(sys.argv[1], "w"))
PY
gate_run; next_run
assert_eq "no stop mode, round 1 unreadable (no rendered HTML): fix" fix "$(nx decision)"
python3 - "$S/gh/comments.json" "$S/html.stash" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d[-1]["body_html"] = open(sys.argv[2]).read(); json.dump(d, open(sys.argv[1], "w"))
PY
gate_run; next_run
assert_eq "the same report read as clean after a fix answer: stop" stop "$(nx decision)"
assert_eq "the same report read as clean after a fix answer: no merge" False "$(nx merge)"
NO_PREGATE=1 run_stage
stop_case "no stop mode, a clean report next already answered with fix" "fix answer"
# verify r3 #1: Phase 5 reads the gate without writing the round record; a report Phase 4 never judged does not merge
SEV=MEDIUM two_rounds stop-run-readonly early "**FAIL** — 1 blocking, 2 in-scope fix" "Blocking:x;In-scope fix:a;In-scope fix:b" \
  "**FAIL** — 1 blocking, 2 in-scope fix" "Blocking:x;In-scope fix:c;In-scope fix:d"; next_run
assert_eq "early 3 → 3 with a Blocking finding: stop" stop "$(nx decision)"
SEV=MEDIUM verify_comment me "$SHA" "$(base_of "$SHA")" "**FAIL** — 0 blocking, 2 in-scope fix" "In-scope fix:e;In-scope fix:f" "## Verify: #7 — round 3"
G=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")" --read-only yes); RC=$?
assert_eq "gate --read-only: judges the newest report" not_clean "$(printf '%s' "$G" | field status)"
assert_eq "gate --read-only: writes no round" 2 "$(rounds_len)"
NX=$(python3 "$CS" next --cwd "$C" --repo $REPO --issue $N --read-only yes 2>"$S/err"); RC=$?
assert_eq "next --read-only: Phase 4's answer stands" stop "$(nx decision)"
NO_PREGATE=1 run_stage
stop_case "early, a report posted after Phase 4 stopped" "not the round"
# verify r3 #2: without a stop mode, a record with fewer attempts than rounds does not merge
pr_scenario stop-nomode-noattempts; gate_run
python3 - "$C/.claude/.idd/state/idd-all-run-7.json" <<'PY'
import json, sys
p = sys.argv[1]; st = json.load(open(p)); last = st["rounds"][-1]
st["rounds"] = [dict(last, round=1, report_id=-1), dict(last, round=2, report_id=-2), dict(last, round=3)]
st.pop("attempts"); json.dump(st, open(p, "w"))
PY
NO_PREGATE=1 run_stage
stop_case "no stop mode, three rounds and no attempts recorded" "inconsistent"
# verify r3 #3: before any gate result is recorded, next cannot decide
new_scenario stop-nomode-nogate; init_state PR PR no no unattended none; next_run
assert_eq "no stop mode, nothing recorded yet: stop" stop "$(nx decision)"
assert_exit "no stop mode, nothing recorded yet: undecided" 3 "$RC"
# spec: exhaustive-all in a chain counts Blocking only
new_scenario stop-exall-chain; CHAIN=yes write_rounds exhaustive-all unattended no "0,2,0"; next_run
assert_eq "exhaustive-all --in-chain, 0 Blocking: stop" stop "$(nx decision)"
assert_eq "exhaustive-all --in-chain: no merge" False "$(nx merge)"
assert_grep "exhaustive-all --in-chain: the reason says no Blocking" "no Blocking" "$(nx reason)"
# #886: --review says who merges, a stop mode says how deep to fix
# spectra-scenario: idd-pr-hitl-modes / A stop mode decides how deep a --review run fixes / what a run that never merges fixes
depth() { # review in-chain mode rounds → "<decision> <merge> <to-fix count of each round>"
  CHAIN="$2" write_rounds "$3" unattended "$1" "$4"; next_run; printf '%s %s %s' "$(nx decision)" "$(nx merge)" "$(round_to_fix)"
}
new_scenario stop-review-depth
assert_eq "--review, exhaustive-all, 2 In-scope fix left: fix" "fix False 2" "$(depth yes no exhaustive-all "0,2,0")"
assert_eq "--review, exhaustive-all, one LOW In-scope fix left: fix" "fix False 0" "$(depth yes no exhaustive-all "0,1,1")"
assert_eq "--review, exhaustive-all, nothing left: stop, no merge" "stop False 2 0" "$(depth yes no exhaustive-all "0,2,0;0,0,0")"
assert_grep "… and the reason says so" "leaves no finding" "$(depth yes no exhaustive-all "0,2,0;0,0,0" > /dev/null; nx reason)"
assert_eq "--review, early, the to-fix count can still fall: fix" "fix False 2" "$(depth yes no early "0,3,1")"
assert_eq "--review, early, the to-fix count did not fall: stop, no merge" "stop False 3 3" "$(depth yes no early "0,3,0;0,3,0")"
assert_eq "--review, exhaustive-blocking, a Blocking finding: fix, In-scope fix counted" "fix False 4" "$(depth yes no exhaustive-blocking "1,3,0")"
assert_eq "--review, exhaustive-blocking, no Blocking finding: stop, no merge" "stop False 3" "$(depth yes no exhaustive-blocking "0,3,0")"
assert_eq "--review, no stop mode: Blocking only" "stop False 0" "$(depth yes no none "0,3,0")"
assert_eq "--review, no stop mode, the round limit holds" "stop False 1 1" "$(depth yes no none "1,3,0;1,3,0")"
  for mode in none early exhaustive-blocking exhaustive-all; do   # indented: run_parallel.py starts a new scenario at a top-level for
    assert_eq "--in-chain, $mode: Blocking only" "stop False 0" "$(depth no yes $mode "0,3,0")"
    assert_eq "--review --in-chain, $mode: Blocking only" "stop False 0" "$(depth yes yes $mode "0,3,0")"
  done
# the depth changes nothing about the merge: a --review run that fixed everything is still left for a person
pr_scenario stop-review-all-run; init_state PR PR yes no unattended exhaustive-all; gate_run; next_run
assert_eq "--review, exhaustive-all, a clean report: stop, no merge" "stop False" "$(nx decision) $(nx merge)"
run_stage
stop_case "--review, exhaustive-all, a clean report: the close stage" "--review: the run stays at verified"
# spec (fix round 1): an empty round record does not merge
pr_scenario stop-nomode-empty; NO_PREGATE=1 run_stage
stop_case "no stop mode, an empty round record" "never judged"

# spec (Clean verify leads to merge and close): a stop-mode run is not stopped by its own length
age_state() { # created-hours-ago last-round-hours-ago
  python3 - "$C/.claude/.idd/state/idd-all-run-7.json" "$1" "$2" <<'EOF'
import json, sys, time
path, created, last = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
st = json.load(open(path))
fmt = lambda h: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - h * 3600))
st["created_at"] = fmt(created)
if st.get("rounds"):
    st["rounds"][-1]["at"] = fmt(last)
json.dump(st, open(path, "w"))
EOF
}
pr_scenario stop-ttl-mode; init_state PR PR no no unattended exhaustive-all; gate_run; age_state 30 2; run_stage
assert_eq "exhaustive-all, created 30 h ago, last round 2 h ago: merged" merged "$(printf '%s' "$OUT" | field status)"
pr_scenario stop-ttl-old; init_state PR PR no no unattended exhaustive-all; gate_run; age_state 30 26; run_stage
stop_case "exhaustive-all, last round 26 h ago" "older than 24 hours"
# spec-example: idd-pr-hitl-modes / the age of a run
pr_scenario stop-ttl-nomode; gate_run; age_state 30 2; run_stage
assert_eq "no stop mode, created 30 h ago, last round 2 h ago: merged (#576)" merged "$(printf '%s' "$OUT" | field status)"
pr_scenario stop-ttl-nomode-old; gate_run; age_state 30 26; NO_PREGATE=1 run_stage
stop_case "no stop mode, last round 26 h ago" "older than 24 hours"
pr_scenario stop-ttl-nomode-week; gate_run; age_state 170 2; NO_PREGATE=1 run_stage
stop_case "no stop mode, created more than 7 days ago, last round 2 h ago" "older than 7 days"
old_in_ci() { printf 'python3 - "%s" <<"X"\nimport json, sys, time\np = sys.argv[1]; st = json.load(open(p))\nst["rounds"][-1]["at"] = time.strftime("%%Y-%%m-%%dT%%H:%%M:%%SZ", time.gmtime(time.time() - 25 * 3600))\njson.dump(st, open(p, "w"))\nX\n' "$C/.claude/.idd/state/idd-all-run-7.json" > "$S/gh/$1"; }
pr_scenario ttl-in-ci; gate_run; old_in_ci on-checks.sh; NO_PREGATE=1 run_stage; stop_case "the 24 hours end during the CI wait" "older than 24 hours"
direct_scenario ttl-in-ci-direct; BASE_MAIN=$(git -C "$S/o/r.git" rev-parse main); ci_gate 0; gate_run; old_in_ci on-ci-gate.sh; NO_PREGATE=1 run_stage
stop_case "the 24 hours end while local CI runs, direct path" "older than 24 hours"; no_push "the 24 hours end while local CI runs"
pr_scenario stop-ttl-nomode-norounds; age_state 30 0; NO_PREGATE=1 run_stage
stop_case "no stop mode, created 30 h ago, no round recorded" "older than 24 hours"

# spec (Unattended fix loop … two-round limit): a third round is caught by the close stage
pr_scenario stop-third-round; gate_run
python3 - "$C/.claude/.idd/state/idd-all-run-7.json" <<'EOF'
import json, sys
p = sys.argv[1]; st = json.load(open(p)); last = st["rounds"][-1]
st["rounds"] = [dict(last, round=1, report_id=-1), dict(last, round=2, report_id=-2), dict(last, round=3)]
st["attempts"] = [{"sha": "1" * 40, "report_id": -1, "at": last["at"]}, {"sha": "2" * 40, "report_id": -2, "at": last["at"]},
                  {"sha": last["sha"], "report_id": last["report_id"], "at": last["at"]}]
json.dump(st, open(p, "w"))
EOF
assert_eq "no stop mode, 3 rounds: the record holds exactly 3 attempts (verify r4 #5)" 3 "$(attempts_len)"
NO_PREGATE=1 run_stage
assert_eq "no stop mode, 3 rounds: the close stage added no attempt" 3 "$(attempts_len)"
stop_case "no stop mode, 3 rounds recorded" "2 verify rounds"
# verify r4 #1: a gate result read for one run is not written into the run that replaced it
pr_scenario stop-gate-replaced
RR=$(python3 - "$CS" "$C" "$REPO" "$N" "$SHA" <<'PY'
import importlib.util, json, sys
cs, cwd, repo, n, sha = sys.argv[1:]
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
since = m.run_since(cwd, n)
p = m.state_path(cwd, n); st = json.load(open(p)); st["created_at"] = "2099-01-01T00:00:00Z"; json.dump(st, open(p, "w"))
try:
    m.record_round(cwd, repo, n, {"status": "clean", "comment_id": 5, "blocking": 0, "in_scope": 0}, sha, since)
    print("written", len(json.load(open(p)).get("rounds") or []))
except m.Stop as exc:   # only the close stage's own refusal counts
    print("refused", len(json.load(open(p)).get("rounds") or []), exc)
PY
)
assert_grep "gate: a result read for a replaced run is refused" "refused 0" "$RR"
# spec-example: idd-pr-hitl-modes / the run state is identified and locked
# #602 1: a run replaced within the same second (same created_at, another run_id) is not recorded
pr_scenario stop-gate-sameSecond
RR=$(python3 - "$CS" "$C" "$REPO" "$N" "$SHA" <<'PY'
import importlib.util, json, sys
cs, cwd, repo, n, sha = sys.argv[1:]
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
ident = m.run_identity(cwd, n)
p = m.state_path(cwd, n); st = json.load(open(p)); st["run_id"] = "another-run"; json.dump(st, open(p, "w"))
try:
    m.record_round(cwd, repo, n, {"status": "clean", "comment_id": 5, "blocking": 0, "in_scope": 0}, sha, ident["created_at"], ident["run_id"])
    print("written", len(json.load(open(p)).get("rounds") or []))
except m.Stop as exc:
    print("refused", len(json.load(open(p)).get("rounds") or []), exc)
PY
)
assert_grep "gate: a run replaced with the same created_at but another run_id is refused" "refused 0" "$RR"
pr_scenario stop-runid
assert_grep "init: the run state carries a run_id" '"run_id": "' "$(cat "$C/.claude/.idd/state/idd-all-run-7.json")"
# spec-example: idd-pr-hitl-modes / a round that names its run
pr_scenario run-id; RID=$(state_val 'st["run_id"]'); OTHER=0123456789abcdef   # #618
assert_grep "init prints the run_id" "run_id: " "$(python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch idd/7-x --default main --review no --in-chain no --stop none --merged-branch keep --rest-root none --rest-token none | grep "^run_id: ")"
RID=$(state_val 'st["run_id"]')   # … and the value it printed is accepted below
id_gate() { G=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")" --run-id "$1" --write-answer yes 2>/dev/null); RC=$?; }
id_next() { NX=$(python3 "$CS" next --cwd "$C" --repo $REPO --issue $N --run-id "$1" 2>/dev/null); RC=$?; }
echo '{"theirs":1}' > "$C/.claude/.idd/state/idd-all-gate-7.json"
id_gate $OTHER; assert_exit "gate for another run: unparseable" 2 "$RC"
assert_eq "gate for another run: replaced" True "$(printf '%s' "$G" | field replaced)"
assert_eq "gate for another run: no round is recorded in the record on disk" 0 "$(rounds_len)"
assert_eq "gate for another run: the answer file of the run on disk is left alone" '{"theirs":1}' "$(cat "$C/.claude/.idd/state/idd-all-gate-7.json")"
id_gate "$RID"; assert_eq "gate for the run on disk: judged" clean "$(printf '%s' "$G" | field status)"
assert_eq "gate for the run on disk: recorded" 1 "$(rounds_len)"
id_next $OTHER; assert_eq "next for another run: stop" stop "$(nx decision)"; assert_eq "next for another run: replaced" True "$(nx replaced)"
assert_eq "next for another run: undecided" False "$(nx decided)"
id_next "$RID"; assert_eq "next for the run on disk: merge" True "$(nx merge)"
raced() { # gate|next → what it answers when another /idd-all replaces the record right after the first look at it
  python3 - "$CS" "$C" "$REPO" "$N" "$SHA" "$RID" "$1" "$FAKE" "$S/gh" <<'PY'
import contextlib, importlib.util, io, json, os, sys
cs, cwd, repo, n, sha, rid, what, gh, d = sys.argv[1:]
os.environ.update(IDD_GH=gh, FAKE_GH_DIR=d); sys.argv = ["x"]
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
seen, look, read = [], m.run_identity, m.read_state
def swap():
    if not seen:
        seen.append(1); p = m.state_path(cwd, n); st = json.load(open(p)); st["run_id"] = "f" * 16; json.dump(st, open(p, "w"))
def looked(*a):
    got = look(*a); swap(); return got
def reading(*a):   # next: what its read returns is already the other run's
    swap(); return read(*a)
m.run_identity = looked
if what == "next":
    m.read_state = reading
out = io.StringIO()
with contextlib.redirect_stdout(out):
    (m.cmd_gate if what == "gate" else m.cmd_next)(["--cwd", cwd, "--repo", repo, "--issue", n, "--run-id", rid] + (["--sha", sha] if what == "gate" else []))
a = json.loads(out.getvalue()); print(a.get("replaced"), a.get("merge"))
PY
}
RS="$C/.claude/.idd/state/idd-all-run-7.json"; cp "$RS" "$S/kept.json"
assert_eq "next: the record is replaced between two looks: replaced, no merge" "True False" "$(raced next)"; cp "$S/kept.json" "$RS"
assert_eq "gate: the record is replaced after the look at its run: replaced" "True None" "$(raced gate)"; cp "$S/kept.json" "$RS"
id_next nonsense; assert_exit "a run id that is not one" 64 "$RC"
rm "$C/.claude/.idd/state/idd-all-run-7.json"; id_gate "$RID"; assert_eq "gate for a run whose record is gone: replaced" True "$(printf '%s' "$G" | field replaced)"
id_next "$RID"; assert_eq "next for a run whose record is gone: replaced" True "$(nx replaced)"
# #602 1: the run-state lock is exclusive, and record_round takes it
pr_scenario stop-gate-lock
LK=$(python3 - "$CS" "$C" "$REPO" "$N" "$SHA" <<'PY'
import fcntl, importlib.util, os, subprocess, sys
cs, cwd, repo, n, sha = sys.argv[1:]
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
probe = "import fcntl,os,sys\nfd=os.open(sys.argv[1], os.O_RDWR)\ntry:\n fcntl.flock(fd, fcntl.LOCK_EX|fcntl.LOCK_NB); print('free')\nexcept BlockingIOError:\n print('held')"
with m.state_lock(cwd, n):
    held = subprocess.run([sys.executable, "-c", probe, m.lock_path(cwd, n)], capture_output=True, text=True).stdout.strip()
after = subprocess.run([sys.executable, "-c", probe, m.lock_path(cwd, n)], capture_output=True, text=True).stdout.strip()
taken = []
real = m.state_lock
def spy(*a, **k):
    taken.append(1); return real(*a, **k)
m.state_lock = spy
ident = m.run_identity(cwd, n)
m.record_round(cwd, repo, n, {"status": "clean", "comment_id": 5, "blocking": 0, "in_scope": 0}, sha, ident["created_at"], ident["run_id"])
print(f"inside={held} after={after} record_round_locks={len(taken)}")
PY
)
assert_eq "lock: held inside state_lock, free after, and record_round takes it" "inside=held after=free record_round_locks=1" "$LK"
# #602 2: a record without verify_stop is refused, never read as no stop mode
pr_scenario stop-no-verify-stop
python3 - "$C/.claude/.idd/state/idd-all-run-7.json" <<'PY'
import json, sys
p = sys.argv[1]; st = json.load(open(p)); st.pop("verify_stop"); json.dump(st, open(p, "w"))
PY
next_run
assert_eq "next: a record without verify_stop → stop" stop "$(nx decision)"
assert_exit "next: a record without verify_stop → undecided" 3 "$RC"
assert_grep "next: … and says verify_stop is missing" "has no verify_stop field" "$(nx reason)"
NO_PREGATE=1 run_stage
stop_case "run: a record without verify_stop" "has no verify_stop field"
# spec-example: idd-pr-hitl-modes / next says whether it decided
# #602 3: next prints decided, so Phase 4 can take the fallback without the exit code
new_scenario stop-decided; init_state PR PR no no unattended none; next_run
assert_eq "next: nothing recorded yet → decided is false in the answer" False "$(nx decided)"
write_rounds none unattended no "0,3,0"; next_run
assert_eq "next: one not_clean round → fix" fix "$(nx decision)"
assert_eq "next: … and decided is true" True "$(nx decided)"
# verify r5 #4: a run-state path the close stage refuses (a symlink) is an unparseable gate result, not a traceback
pr_scenario stop-gate-symlink
mv "$C/.claude/.idd/state/idd-all-run-7.json" "$S/real-state.json"
ln -s "$S/real-state.json" "$C/.claude/.idd/state/idd-all-run-7.json"
gate_run
assert_exit "gate: a symlinked run state is unparseable (exit 2)" 2 "$RC"
assert_eq "gate: … with a JSON answer" unparseable "$(printf '%s' "$G" | field status)"
# #602 r1 #11 (r2 #15): after a gate that could not write the record, next reads the readable record and is undecided
restore_state() { rm -f "$C/.claude/.idd/state/idd-all-run-7.json"; mv "$S/real-state.json" "$C/.claude/.idd/state/idd-all-run-7.json"; }
restore_state
next_run
assert_eq "next: after a gate that could not write → decided is false" False "$(nx decided)"
assert_eq "next: … at round 0 (the record is readable and has no round)" 0 "$(nx round)"
# spec-example: idd-pr-hitl-modes / replaced is marked and stops the run
# #602 r1 #3/#4: a run replaced while the gate reads is marked replaced, so Phase 4 stops instead of fixing
pr_scenario stop-gate-replaced-flag
RP=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 - "$CS" "$C" "$REPO" "$N" "$SHA" "$(base_of "$SHA")" <<'PY'
import importlib.util, io, json, sys, contextlib
cs, cwd, repo, n, sha, base = sys.argv[1:]
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
real = m.run_identity
def stale(c, i):
    ident = real(c, i); ident["run_id"] = "the-run-this-gate-started-for"; return ident
m.run_identity = stale
out = io.StringIO()
with contextlib.redirect_stdout(out):
    rc = m.cmd_gate(["--cwd", cwd, "--repo", repo, "--issue", n, "--sha", sha, "--base", base])
print(rc, json.loads(out.getvalue()).get("replaced"), json.loads(out.getvalue())["status"])
PY
)
assert_eq "gate: a run replaced while it read → unparseable and replaced" "2 True unparseable" "$RP"
pr_scenario stop-next-replaced-flag
write_rounds exhaustive-blocking unattended no "2,0,0"
NR=$(python3 - "$CS" "$C" "$REPO" "$N" <<'PY'
import importlib.util, io, json, sys, contextlib
cs, cwd, repo, n = sys.argv[1:]
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
real = m.read_state; calls = []
def second_differs(c, r, i):
    st = real(c, r, i); calls.append(1)
    if len(calls) > 1: st = dict(st, run_id="another-run")
    return st
m.read_state = second_differs
out = io.StringIO()
with contextlib.redirect_stdout(out):
    rc = m.cmd_next(["--cwd", cwd, "--repo", repo, "--issue", n])
a = json.loads(out.getvalue()); print(rc, a["decision"], a.get("replaced"), a["decided"])
PY
)
assert_eq "next: a run replaced while it decided → stop, replaced, undecided" "3 stop True False" "$NR"
# #602 r1 #6: init and next's fix answer take the lock
pr_scenario stop-lock-writers
LW=$(python3 - "$CS" "$C" "$REPO" "$N" <<'PY'
import importlib.util, io, sys, contextlib
cs, cwd, repo, n = sys.argv[1:]
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
taken = []; real = m.state_lock
def spy(*a, **k):
    taken.append(1); return real(*a, **k)
m.state_lock = spy
with contextlib.redirect_stdout(io.StringIO()):
    m.cmd_init(["--cwd", cwd, "--repo", repo, "--issue", n, "--path", "PR", "--requested-path", "PR", "--interaction", "unattended",
                "--branch", "b", "--default", "main", "--review", "no", "--in-chain", "no", "--stop", "exhaustive-blocking", "--merged-branch", "delete",
                "--rest-root", "none", "--rest-token", "none", "--questions", "unavailable"])
init_locks = len(taken)
import json
p = m.state_path(cwd, n); st = json.load(open(p))
st["rounds"] = [{"round": 1, "sha": "a" * 40, "status": "not_clean", "blocking": 2, "in_scope": 0, "low_in_scope": 0,
                 "report_id": 9, "at": st["created_at"]}]
st["attempts"] = [{"sha": "a" * 40, "report_id": 9, "at": st["created_at"]}]
st["last_gate"] = {"status": "not_clean", "report_id": 9, "sha": "a" * 40, "at": st["created_at"]}; json.dump(st, open(p, "w"))
with contextlib.redirect_stdout(io.StringIO()):
    m.cmd_next(["--cwd", cwd, "--repo", repo, "--issue", n])
with contextlib.redirect_stdout(io.StringIO()):
    m.cmd_reset(["--cwd", cwd, "--issue", n])
print(f"init={init_locks} next={len(taken) - init_locks - 1} reset=1" if len(taken) == init_locks + 2 else f"locks={taken} init={init_locks}")
PY
)
assert_eq "lock: init, next's fix answer and reset each take the lock" "init=1 next=1 reset=1" "$LW"
# #602 r1 #10: a writer waits for a lock held by another process (spec Example, third row). #620: by the order of what
# happens (lock_holder.py), not by the seconds that went by
pr_scenario stop-lock-waits
LWAIT=$(python3 - "$CS" "$C" "$REPO" "$N" "$SHA" "$HERE" <<'PY'
import importlib.util, sys, json
cs, cwd, repo, n, sha, here = sys.argv[1:]
sys.dont_write_bytecode = True; sys.path.insert(0, here); import lock_holder
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
ident = m.run_identity(cwd, n)
with lock_holder.held(m, cwd, n) as seen:
    m.record_round(cwd, repo, n, {"status": "clean", "comment_id": 5, "blocking": 0, "in_scope": 0}, sha, ident["created_at"], ident["run_id"])
print(*seen, len(json.load(open(m.state_path(cwd, n)))["rounds"]))
PY
)
assert_eq "lock: a writer waits for a lock another process holds, then writes" "waited 1" "$LWAIT"
# #620: what the writer compares is read after it has the lock. The other process replaces the run after the writer asked
# for the lock and before it gets it: a comparison made before the lock would write the round into the other run
for what in gate next; do
  pr_scenario "stop-lock-replaced-$what"
  [ "$what" = gate ] || write_rounds exhaustive-blocking unattended no "2,0,0"
  LREP=$(python3 - "$CS" "$C" "$REPO" "$N" "$SHA" "$HERE" "$what" <<'PY'
import contextlib, importlib.util, io, sys, json
cs, cwd, repo, n, sha, here, what = sys.argv[1:]
sys.dont_write_bytecode = True; sys.path.insert(0, here); import lock_holder
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
ident, out = m.run_identity(cwd, n), io.StringIO()
with lock_holder.held(m, cwd, n, change={"run_id": "f" * 16}) as seen:
    if what == "gate":
        try:
            m.record_round(cwd, repo, n, {"status": "clean", "comment_id": 5, "blocking": 0, "in_scope": 0}, sha, ident["created_at"], ident["run_id"])
            said = "written"
        except m.Replaced:
            said = "replaced"
    else:
        with contextlib.redirect_stdout(out):
            m.cmd_next(["--cwd", cwd, "--repo", repo, "--issue", n])
        said = "replaced" if json.loads(out.getvalue()).get("replaced") else "answered"
st = json.load(open(m.state_path(cwd, n)))
print(*seen, said, st["run_id"], len(st.get("rounds") or []), len(st.get("fix_answers") or []))
PY
)
  assert_eq "lock: a run replaced while $what waits for the lock: $what writes nothing into it" \
    "waited replaced ffffffffffffffff $([ "$what" = gate ] && echo 0 || echo 1) 0" "$LREP"
done
# #602 r1 #7: a verify_stop value that is not null or a mode is refused
pr_scenario stop-bad-verify-stop
python3 - "$C/.claude/.idd/state/idd-all-run-7.json" <<'PY'
import json, sys
p = sys.argv[1]; st = json.load(open(p)); st["verify_stop"] = "sometimes"; json.dump(st, open(p, "w"))
PY
next_run
assert_eq "next: verify_stop 'sometimes' → stop" stop "$(nx decision)"
assert_exit "next: … undecided" 3 "$RC"
assert_grep "next: … and names the value" "'sometimes'" "$(nx reason)"
NO_PREGATE=1 run_stage
stop_case "run: a verify_stop value that is not a mode" "not null or one of"
# #602 r2 #1: a verify report of this run that is not in the round record (an unrecorded round) blocks the merge
# spec-example: idd-pr-hitl-modes / an unrecorded round blocks the merge
pr_scenario stop-unrecorded-report
LG=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 - "$CS" "$C" "$REPO" "$N" "$SHA" "$(base_of "$SHA")" <<'PY'
import importlib.util, json, sys
cs, cwd, repo, n, sha, base = sys.argv[1:]
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
st = m.read_state(cwd, repo, n)
rc, gate = m.judge_report(repo, n, sha, base, m.parse_iso(st["created_at"]))
print("ids", json.dumps(gate.get("reports_since")))
rid = gate["comment_id"]
st["rounds"] = [{"round": 1, "sha": sha, "status": "clean", "blocking": 0, "in_scope": 0, "low_in_scope": 0, "report_id": rid, "at": st["created_at"]}]
st["attempts"] = [{"sha": sha, "report_id": rid, "at": st["created_at"]}]
ok = "merge-ok"
try:
    m.merge_gate(st, rc, dict(gate, reports_since=[rid]), sha)
except m.Stop as exc:
    ok = f"refused {exc}"
try:
    m.merge_gate(st, rc, dict(gate, reports_since=[rid - 1, rid]), sha)
    print(ok, "| unrecorded: merge-ok")
except m.Stop as exc:
    print(ok, "| unrecorded: refused", exc)
gate = dict(gate, coverage_complete=True, reviewers_complete=True, high_in_scope=0)   # what a merge with a stop mode needs
for mode in m.MODES:   # #620: a run with a stop mode is held to the same record
    st["rounds"][0].update({k: gate.get(k) for k in ("blocking", "in_scope", "low_in_scope", "coverage_complete", "reviewers_complete")})
    st.update(verify_stop=mode, last_gate=dict(st["rounds"][0]))
    said = []
    for ids in ([rid], [rid - 1, rid]):
        try:
            m.merge_gate(st, rc, dict(gate, reports_since=ids), sha); said.append("merge-ok")
        except m.Stop as exc:
            said.append("not recorded" if "a round was not recorded" in str(exc) else f"refused {exc}")
    print(f"mode {mode}:", " | ".join(said))
PY
)
assert_grep "gate: the gate lists this run's report ids" "ids [" "$LG"
assert_grep "merge: every report of this run in the record → the ledger does not refuse" "merge-ok |" "$LG"
assert_grep "merge: a report of this run not in the record → refused" "unrecorded: refused" "$LG"
assert_grep "merge: … and says a round was not recorded" "not recorded" "$LG"
assert_eq "merge: with a stop mode as well, in each of the three" \
  "mode early: merge-ok | not recorded;mode exhaustive-all: merge-ok | not recorded;mode exhaustive-blocking: merge-ok | not recorded;" \
  "$(printf '%s\n' "$LG" | grep '^mode ' | LC_ALL=C sort | tr '\n' ';')"
# #602 r2 #5/#10: a record deleted (reset) after the gate or next read it is a replaced run
pr_scenario stop-deleted-replaced
DR=$(python3 - "$CS" "$C" "$REPO" "$N" "$SHA" <<'PY'
import importlib.util, os, sys
cs, cwd, repo, n, sha = sys.argv[1:]
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
ident = m.run_identity(cwd, n)
os.unlink(m.state_path(cwd, n))
try:
    m.record_round(cwd, repo, n, {"status": "clean", "comment_id": 5, "blocking": 0, "in_scope": 0}, sha, ident["created_at"], ident["run_id"])
    print("gate: written-or-skipped")
except m.Replaced:
    print("gate: replaced")
except m.Stop as exc:
    print("gate: stop", exc)
PY
)
assert_eq "gate: the record it read for was deleted → replaced" "gate: replaced" "$DR"
# #620: the same when the record goes between the last look without the lock and the look under it, in the gate and in next
pr_scenario stop-deleted-under-lock
write_rounds exhaustive-blocking unattended no "2,0,0"
DU=$(python3 - "$CS" "$C" "$REPO" "$N" "$SHA" <<'PY'
import contextlib, importlib.util, io, json, os, sys
cs, cwd, repo, n, sha = sys.argv[1:]
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
ident, path, real = m.run_identity(cwd, n), m.state_path(cwd, n), m.state_lock
kept = open(path).read()
@contextlib.contextmanager
def deleted_first(c, i):   # another command deletes the record right before this one has the lock
    os.unlink(path)
    with real(c, i):
        yield
m.state_lock = deleted_first
try:
    m.record_round(cwd, repo, n, {"status": "clean", "comment_id": 5, "blocking": 0, "in_scope": 0}, sha, ident["created_at"], ident["run_id"])
    said = "written-or-skipped"
except m.Replaced:
    said = "replaced"
except m.Stop as exc:
    said = f"stop {exc}"
print("gate:", said, os.path.exists(path))
open(path, "w").write(kept); out = io.StringIO()
with contextlib.redirect_stdout(out):
    rc = m.cmd_next(["--cwd", cwd, "--repo", repo, "--issue", n])
a = json.loads(out.getvalue())
print("next:", rc, a["decision"], a.get("replaced"), a["merge"], a["decided"], os.path.exists(path))
PY
)
assert_eq "gate: the record is deleted before the look under the lock: replaced, and not written again" "gate: replaced False" "$(printf '%s\n' "$DU" | sed -n 1p)"
assert_eq "next: the record is deleted before the look under the lock: stop, replaced, no merge, not written again" "next: 3 stop True False False False" "$(printf '%s\n' "$DU" | sed -n 2p)"
# #602 r2 #4/#11: reset waits for a held lock, then deletes (#620: by the order, as above)
pr_scenario stop-reset-waits
RW=$(python3 - "$CS" "$C" "$N" "$HERE" <<'PY'
import importlib.util, io, os, sys, contextlib
cs, cwd, n, here = sys.argv[1:]
sys.dont_write_bytecode = True; sys.path.insert(0, here); import lock_holder
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
with lock_holder.held(m, cwd, n) as seen, contextlib.redirect_stdout(io.StringIO()):
    rc = m.cmd_reset(["--cwd", cwd, "--issue", n])
print(*seen, rc, os.path.exists(m.state_path(cwd, n)))
PY
)
assert_eq "reset: waits for a lock another process holds, then deletes" "waited 0 False" "$RW"
# #602 r2 #12/#14: reset with nothing to delete touches nothing, and a lock that cannot be opened does not keep the state
new_scenario stop-reset-nothing
python3 "$CS" reset --cwd "$C" --issue $N; RC=$?
assert_exit "reset: nothing to delete → 0" 0 "$RC"
assert_eq "reset: … and creates no state directory" no "$([ -e "$C/.claude/.idd/state" ] && echo yes || echo no)"
pr_scenario stop-reset-badlock
rm -f "$C/.claude/.idd/state/idd-all-run-7.lock"; ln -s "$S/elsewhere" "$C/.claude/.idd/state/idd-all-run-7.lock"
python3 "$CS" reset --cwd "$C" --issue $N 2>"$S/err"; RC=$?
assert_exit "reset: a lock path that cannot be used → still deletes, exit 0" 0 "$RC"
assert_eq "reset: … the run state is gone" no "$([ -e "$C/.claude/.idd/state/idd-all-run-7.json" ] && echo yes || echo no)"
assert_grep "reset: … and warns about the lock" "lock" "$(cat "$S/err")"
# #602 r2 #19: init with a lock path that cannot be used is an error message, not a traceback
new_scenario stop-init-badlock
mkdir -p "$C/.claude/.idd/state"; ln -s "$S/elsewhere" "$C/.claude/.idd/state/idd-all-run-7.lock"
python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch b --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none 2>"$S/err"; RC=$?
assert_exit "init: a lock path that cannot be used → exit 3" 3 "$RC"
refute_grep "init: … without a traceback" "Traceback" "$(cat "$S/err")"
# spectra-scenario: idd-pr-hitl-modes / the run state cannot be written / what init says when it cannot write
assert_grep "init: … and says that init failed" "init failed" "$(cat "$S/err")"
new_scenario stop-init-nowrite
mkdir -p "$C/.claude/.idd/state/idd-all-run-7.json"   # a folder at the place of the file: the move into place fails, for root as well
python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch b --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none >"$S/out" 2>"$S/err"; RC=$?
assert_exit "init: the run state cannot be written → exit 3" 3 "$RC"
assert_grep "init: … says so on one line" "init failed" "$(cat "$S/err")"
refute_grep "init: … without a traceback" "Traceback" "$(cat "$S/err")"
assert_eq "init: … prints no run_id, and leaves no temporary file" "0 0" "$(grep -c run_id "$S/out") $(ls "$C/.claude/.idd/state" | grep -c '\.tmp$')"
new_scenario stop-init-nofolder
mkdir -p "$C/.claude"
if [ "$(id -u)" = 0 ]; then
  echo "  (skipped as root: a folder without write permission can still be written — init where the state folder cannot be made)"
else
  /bin/chmod 555 "$C/.claude"
  python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch b --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none >"$S/out" 2>"$S/err"; RC=$?
  /bin/chmod 755 "$C/.claude"
  assert_exit "init: the state folder cannot be made → exit 3" 3 "$RC"
  assert_grep "init: … says so on one line" "init failed" "$(cat "$S/err")"
  refute_grep "init: … without a traceback" "Traceback" "$(cat "$S/err")"
fi

# ── delete-branch (#644): after the merge the close stage deletes the run's branch ─────────────────────────────
echo "close-stage: delete-branch"
bc() { # key → that key of branch_cleanup in the result file ($RESULT)
  python3 - "$RESULT" "$1" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1])).get("branch_cleanup") or {}
except Exception:
    d = {}
v = d.get(sys.argv[2], "<missing>")
print(json.dumps(v) if isinstance(v, (dict, list, bool)) else v)
PY
}
remote_tip() { git -C "$S/o/r.git" rev-parse -q --verify "refs/heads/$1" 2>/dev/null || echo none; }
local_tip() { git -C "$C" rev-parse -q --verify "refs/heads/$1" 2>/dev/null || echo none; }
pushes() { awk '/ push /{n++} END{print n+0}' "$S/git.log" 2>/dev/null || echo 0; }
both_cmds() { printf '["git fetch origin refs/pull/9/head:refs/heads/idd/7-x", "git push origin %s:refs/heads/idd/7-x"]' "$HEAD_SHA"; } # restore after both were deleted: the push names the commit
fetch_cmd() { printf '%s' '["git fetch origin refs/pull/9/head:refs/heads/idd/7-x"]'; } # restore after the local branch alone was deleted
push_cmd() { printf '["git push origin %s:refs/heads/idd/7-x"]' "$HEAD_SHA"; } # restore after the remote branch alone was deleted
git_calls() { awk -v w=" $1 " 'index($0, w){n++} END{print n+0}' "$S/git.log" 2>/dev/null || echo 0; } # how often delete-branch asked git for that subcommand
at_hook() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])).get("branch_cleanup") or {}; v=d.get(sys.argv[2], "<missing>"); print(json.dumps(v) if isinstance(v, (dict, list, bool)) else v)' "$S/$1" "$2"; }
run_restore() { # run the commands of branch_cleanup.restore in the clone, in order → RESTORE_RC
  python3 - "$RESULT" > "$S/restore.sh" <<'PY'
import json, sys
print("\n".join(json.load(open(sys.argv[1]))["branch_cleanup"]["restore"]))
PY
  ( cd "$C" && sh -e "$S/restore.sh" ) >"$S/restore.out" 2>&1; RESTORE_RC=$?
}
merged_run() { # name [merged-branch] → a PR scenario whose close stage merged PR 9; the run's branch is on the remote. Sets RESULT, HEAD_SHA
  pr_scenario "$1"
  [ -z "${2:-}" ] || init_state PR PR no no unattended none "$2"
  git -C "$C" push -q -u origin idd/7-x 2>/dev/null
  HEAD_SHA=$SHA
  run_stage
  RESULT="$C/.claude/.idd/state/idd-all-result-$N.json"
  [ "$(printf '%s' "$OUT" | field status)" = merged ] || fail "$1: setup — the close stage merged the PR" "$OUT"
}
land_squash() { # GitHub's squash commit arrives on the remote's main after the merge
  git clone -q "$S/o/r.git" "$S/land" 2>/dev/null && git -C "$S/land" merge -q --squash origin/idd/7-x >/dev/null 2>&1 \
    && git -C "$S/land" commit -q -m "feat: thing (#7) (#9)" && git -C "$S/land" push -q origin main 2>/dev/null
}
pr_view() { # state head-branch head-commit is-fork → what gh pr view answers when delete-branch reads the PR again
  printf '{"state": "%s", "headRefName": "%s", "headRefOid": "%s", "isCrossRepository": %s}' "$1" "$2" "$3" "$4" > "$S/gh/pr-view.json"
}
delete_branch() { # → DB (the printed line), DB_RC. Every git call it makes is logged to $S/git.log
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\ncase " $* " in\n  *" update-ref "*) [ ! -f "%s" ] || . "%s"; git "$@"; rc=$?; [ ! -f "%s" ] || . "%s"; exit $rc ;;\n  *" push "*) [ ! -f "%s" ] || . "%s"; git "$@"; rc=$?; [ ! -f "%s" ] || . "%s"; exit $rc ;;\n  *" ls-remote "*) [ ! -f "%s" ] || exit 128 ;;\n  *" branch --show-current "*) [ ! -f "%s" ] || exit 1 ;;\nesac\nexec git "$@"\n' "$S/git.log" "$S/before-update-ref.sh" "$S/before-update-ref.sh" "$S/after-update-ref.sh" "$S/after-update-ref.sh" "$S/before-push.sh" "$S/before-push.sh" "$S/after-push.sh" "$S/after-push.sh" "$S/fail-ls-remote" "$S/fail-show-current" > "$S/git-logged.src"
  install -m 755 "$S/git-logged.src" "$S/git-logged"
  DB=$(IDD_GIT="$S/git-logged" IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" delete-branch --cwd "$C" --repo $REPO --issue $N 2>"$S/db-err"); DB_RC=$?
}
db_expect() { # name remote local [branch the clone is on] — the printed line, the result file and the exit code
  assert_exit "$1: exit 0" 0 "$DB_RC"
  assert_eq "$1: status" "done" "$(printf '%s' "$DB" | field status)"
  assert_eq "$1: remote" "$2" "$(printf '%s' "$DB" | field remote)"
  assert_eq "$1: local" "$3" "$(printf '%s' "$DB" | field local)"
  assert_eq "$1: the result file records the same" "$2 $3" "$(bc remote) $(bc local)"
  assert_eq "$1: the result still says merged" "merged" "$(field status < "$RESULT")"
  assert_eq "$1: … with its merge commit" "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" "$(field merge_sha < "$RESULT")"
  [ -z "${4:-}" ] || assert_eq "$1: the clone is on $4" "$4" "$(git -C "$C" branch --show-current)"
}

# spec-example: idd-pr-hitl-modes / init records whether the run keeps its branch
new_scenario db-init
STATE="$C/.claude/.idd/state/idd-all-run-$N.json"
db_init() { python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch idd/7-x --default main --review no --in-chain no --stop none --rest-root none --rest-token none "$@" >/dev/null 2>&1; }
db_init --merged-branch delete; assert_exit "init: --merged-branch delete → 0" 0 $?
assert_eq "init: … the run state has merged_branch delete" "delete" "$(field merged_branch < "$STATE")"
rm -f "$STATE"
db_init --merged-branch keep; assert_exit "init: --merged-branch keep → 0" 0 $?
assert_eq "init: … the run state has merged_branch keep" "keep" "$(field merged_branch < "$STATE")"
rm -f "$STATE"
db_init; assert_exit "init: without --merged-branch → usage error" 64 $?
assert_file_absent "init: … and no run state" "$STATE"
db_init --merged-branch later; assert_exit "init: --merged-branch later → usage error" 64 $?
assert_file_absent "init: … and no run state" "$STATE"
db_init --merged-branch ""; assert_exit "init: an empty --merged-branch (a lost variable) → usage error" 64 $?

# #877: the probe of the cross-model seat runs out of time and its call cannot be ended: the run starts all the same
# spectra-scenario: idd-verify / The call cannot be ended when its time is up / a call that cannot be ended
init_cannot_end() { # how ../verify-round/probe-end.py lets the signal fail, "left" when the call still runs afterwards
  local left=""; rm -f "$STATE"
  out=$(python3 "$HERE/../verify-round/probe-end.py" "$1" "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch idd/7-x --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none --codex-call "$S/probe-call" 2>&1)
  assert_exit "init: the call of the probe cannot be ended ($1) → 0" 0 $?
  [ -z "${2:-}" ] || left=" the call (pid $(cat "$S/probe-call.pid" 2>/dev/null)) could not be ended;"   # #885
  assert_grep "init: … cannot tell${2:+, with the pid of the call that still runs}" "cross-model probe: cannot tell (no answer in time);$left the seat is dispatched as usual" "$out"
  assert_eq "init: … the run state is written and does not say that the quota is used up" "False" "$([ ! -f "$STATE" ] || field cross_model_quota < "$STATE")"
  kill $(cat "$S/probe-call.pid" 2>/dev/null) 2>/dev/null; rm -f "$S/probe-call.pid"
}
printf '#!/bin/sh\n' > "$S/probe-call"; chmod +x "$S/probe-call"
init_cannot_end ended
init_cannot_end eperm
init_cannot_end esrch
mkdir -p "$S/probe-tmp"   # what the call writes at the end stays there
printf '#!/bin/sh\necho $$ > "%s"\nexec sleep 60\n' "$S/probe-call.pid" > "$S/probe-call"
TMPDIR="$S/probe-tmp" init_cannot_end refused left
TMPDIR="$S/probe-tmp" init_cannot_end writes left

# spec-example: idd-pr-hitl-modes / delete-branch by the pull request and the two tips
merged_run db-both; land_squash
assert_true "delete-branch: both at the head: setup — the squash commit is on the remote's main and not yet in the clone" '[ "$(git -C "$S/o/r.git" rev-parse main)" != "$(git -C "$C" rev-parse main)" ]'
delete_branch
db_expect "delete-branch: both at the head" deleted deleted main
assert_eq "delete-branch: both at the head: the remote branch is gone" none "$(remote_tip idd/7-x)"
assert_eq "delete-branch: both at the head: the local branch is gone" none "$(local_tip idd/7-x)"
assert_eq "delete-branch: both at the head: the default branch was fast-forwarded" "$(git -C "$S/o/r.git" rev-parse main)" "$(git -C "$C" rev-parse main)"
assert_eq "delete-branch: both at the head: default_updated" "true" "$(bc default_updated)"
assert_eq "delete-branch: both at the head: now_on" "main" "$(bc now_on)"
assert_eq "delete-branch: both at the head: branch, commit and PR are recorded" "idd/7-x $HEAD_SHA 9" "$(bc branch) $(bc sha) $(bc pr)"
assert_eq "delete-branch: both at the head: the branch's config section is gone" "" "$(git -C "$C" config --get-regexp '^branch\.idd/7-x\.' 2>/dev/null)"
assert_eq "delete-branch: both at the head: the one force option is the lease on the verified commit (#650)" "--force-with-lease=refs/heads/idd/7-x:$HEAD_SHA" "$(grep -oE -- '--force[^ ]*' "$S/git.log" | sort -u)"
assert_eq "delete-branch: both at the head: no reason for a deleted branch" "<missing> <missing>" "$(bc remote_reason) $(bc local_reason)"
assert_eq "delete-branch: both at the head: the result record carries the run's run_id" "$(field run_id < "$C/.claude/.idd/state/idd-all-run-$N.json")" "$(field run_id < "$RESULT")"

# spec-example: idd-pr-hitl-modes / delete-branch under GIT_CONFIG
merged_run db-git-config; land_squash
printf '[branch "idd/7-x"]\n\tremote = elsewhere\n' > "$S/elsewhere.cfg"; cp "$S/elsewhere.cfg" "$S/elsewhere-before"
assert_true "delete-branch under GIT_CONFIG: setup — the clone has a config section for the branch" '[ -n "$(git -C "$C" config --get-regexp "^branch\.idd/7-x\." 2>/dev/null)" ]'
SEEN_BEFORE=$(grep -c '^OK close-stage.py' "$IDD_SPAWN_AUDIT" 2> /dev/null || true)
# #756: what the clone's config is to be once the section is gone, header and all, however it is spelt: the file as it
# is now, with the section removed by git from a copy
CLONE_CFG=$(git -C "$C" rev-parse --path-format=absolute --git-path config)
cp "$CLONE_CFG" "$S/clone-config-expected" && git config --file "$S/clone-config-expected" --remove-section branch.idd/7-x
export GIT_CONFIG="$S/elsewhere.cfg"; delete_branch; unset GIT_CONFIG
assert_true "delete-branch under GIT_CONFIG: the watcher saw the processes it started, and none got GIT_CONFIG (#667)" '[ "$(grep -c "^OK close-stage.py" "$IDD_SPAWN_AUDIT")" -gt "${SEEN_BEFORE:-0}" ] && [ -z "$(spawn_audit_bad)" ]'
# #756: the check of the watcher's log fails when the log cannot be read, instead of finding no BAD line in it
mkdir -p "$S/grep2"; printf '#!/bin/sh\nexit 2\n' > "$S/grep2/grep"; /bin/chmod u+x "$S/grep2/grep"
assert_eq "the check of the watcher: a log that is a folder is not read as one without BAD lines" "the log of the watcher cannot be read" "$(IDD_SPAWN_AUDIT="$S" spawn_audit_bad)"
assert_eq "the check of the watcher: a grep that cannot read the log is not read as no BAD line" "the log of the watcher cannot be read (grep exit 2)" "$(PATH="$S/grep2:$PATH" spawn_audit_bad)"
db_expect "delete-branch under GIT_CONFIG" deleted deleted main
assert_true "delete-branch under GIT_CONFIG: the file GIT_CONFIG names is as it was (#667)" 'cmp -s "$S/elsewhere-before" "$S/elsewhere.cfg"'
# verify r2 #3, #756: the config of the clone is the file it was with the branch's section removed, header included. A
# pattern for the header missed one spelt with escapes (`[branch "idd\/7-x"]`); the whole file shows any spelling.
assert_true "delete-branch under GIT_CONFIG: the branch's config section is gone from the clone, header included (#667)" \
  'cmp -s "$S/clone-config-expected" "$CLONE_CFG"'

merged_run db-remote-absent
git -C "$S/o/r.git" update-ref -d refs/heads/idd/7-x
delete_branch
db_expect "delete-branch: no remote branch" absent deleted main
assert_eq "delete-branch: no remote branch: the local branch is gone" none "$(local_tip idd/7-x)"
assert_eq "delete-branch: no remote branch: git was not asked to push" 0 "$(pushes)"
refute_grep "delete-branch: no remote branch: no open pull request was listed" '"number,isCrossRepository"' "$(cat "$S/gh/calls.log" 2>/dev/null)"

merged_run db-local-absent
git -C "$C" checkout -q main; git -C "$C" update-ref -d refs/heads/idd/7-x
delete_branch
db_expect "delete-branch: no local branch" deleted absent main
assert_eq "delete-branch: no local branch: restore fetches the branch before it pushes it" "$(both_cmds)" "$(bc restore)"
assert_eq "delete-branch: no local branch: the remote branch is gone" none "$(remote_tip idd/7-x)"

# Scenario: A branch that moved is kept
merged_run db-remote-moved
git clone -q "$S/o/r.git" "$S/other" 2>/dev/null; git -C "$S/other" checkout -q idd/7-x
echo later >> "$S/other/f.txt"; git -C "$S/other" commit -q -am "later (#7)"; git -C "$S/other" push -q origin idd/7-x 2>/dev/null
LATER=$(git -C "$S/other" rev-parse HEAD)
delete_branch
db_expect "delete-branch: the remote branch moved" kept deleted main
assert_eq "delete-branch: the remote branch moved: it is still there, with the later commit" "$LATER" "$(remote_tip idd/7-x)"
assert_grep "delete-branch: the remote branch moved: the reason names its tip" "$(printf '%s' "$LATER" | cut -c1-7)" "$(bc remote_reason)"
assert_grep "delete-branch: the remote branch moved: … and the pull request's head" "$(printf '%s' "$HEAD_SHA" | cut -c1-7)" "$(bc remote_reason)"
assert_eq "delete-branch: the remote branch moved: git was not asked to push" 0 "$(pushes)"

merged_run db-local-moved
work_commit "more (#7)"; MORE=$SHA
delete_branch
db_expect "delete-branch: the local branch moved" deleted kept idd/7-x
assert_eq "delete-branch: the local branch moved: it is still there, with the later commit" "$MORE" "$(local_tip idd/7-x)"
assert_grep "delete-branch: the local branch moved: the reason names its tip" "$(printf '%s' "$MORE" | cut -c1-7)" "$(bc local_reason)"
assert_eq "delete-branch: the local branch moved: restore pushes the head commit, not the local branch" "$(push_cmd)" "$(bc restore)"

merged_run db-other-worktree
git -C "$C" checkout -q main; git -C "$C" worktree add -q "$S/wt" idd/7-x 2>/dev/null
delete_branch
db_expect "delete-branch: checked out in a second worktree" deleted kept main
assert_eq "delete-branch: checked out in a second worktree: the local branch is still there" "$HEAD_SHA" "$(local_tip idd/7-x)"
assert_grep "delete-branch: checked out in a second worktree: the reason says so" "worktree" "$(bc local_reason)"

# Scenario: A deletion that fails leaves the merge result as it was
merged_run db-remote-refuses
git -C "$S/o/r.git" config receive.denyDeletes true
delete_branch
db_expect "delete-branch: the remote refuses the deletion" kept deleted main
assert_eq "delete-branch: the remote refuses the deletion: the remote branch is still there" "$HEAD_SHA" "$(remote_tip idd/7-x)"
assert_grep "delete-branch: the remote refuses the deletion: the reason carries git's message" "deletion" "$(bc remote_reason)"

merged_run db-dirty; land_squash
echo unsaved >> "$C/f.txt"
delete_branch
db_expect "delete-branch: a local change the checkout would overwrite" deleted kept idd/7-x
assert_eq "delete-branch: a local change the checkout would overwrite: the local branch is still there" "$HEAD_SHA" "$(local_tip idd/7-x)"
assert_grep "delete-branch: a local change the checkout would overwrite: the change is still in the file" "unsaved" "$(cat "$C/f.txt")"
assert_grep "delete-branch: a local change the checkout would overwrite: the reason names the checkout" "check out" "$(bc local_reason)"

# now_on names the branch the clone is on afterwards: HEAD when it is on none, unknown when git cannot say
merged_run db-detached
git -C "$C" checkout -q --detach
delete_branch
db_expect "delete-branch: the clone is on no branch" deleted deleted
assert_eq "delete-branch: the clone is on no branch: now_on" "HEAD" "$(bc now_on)"
assert_eq "delete-branch: the clone is on no branch: the local branch is gone" none "$(local_tip idd/7-x)"

merged_run db-now-on-unknown; land_squash
printf ': > "%s"\n' "$S/fail-show-current" > "$S/after-update-ref.sh"
delete_branch
db_expect "delete-branch: git cannot say which branch the clone is on afterwards" deleted deleted
assert_eq "delete-branch: git cannot say which branch the clone is on afterwards: now_on" "unknown" "$(bc now_on)"

# an ignored file of the working tree is not overwritten by the checkout or by the fast-forward (verify r1 #1)
merged_run db-ignored-checkout
git -C "$C" checkout -q main; echo tracked > "$C/local.cfg"; git -C "$C" add local.cfg; git -C "$C" commit -q -m "the default branch tracks local.cfg"; git -C "$C" checkout -q idd/7-x
echo local.cfg >> "$C/.git/info/exclude"; echo "MY LOCAL SETTINGS" > "$C/local.cfg"
delete_branch
db_expect "delete-branch: an ignored file at a path the default branch tracks" deleted kept idd/7-x
assert_eq "delete-branch: an ignored file at a path the default branch tracks: the file is unchanged" "MY LOCAL SETTINGS" "$(cat "$C/local.cfg" 2>/dev/null)"
assert_eq "delete-branch: an ignored file at a path the default branch tracks: the local branch is still there" "$HEAD_SHA" "$(local_tip idd/7-x)"
assert_grep "delete-branch: an ignored file at a path the default branch tracks: the reason names the checkout" "check out" "$(bc local_reason)"

merged_run db-ignored-ff
git clone -q "$S/o/r.git" "$S/land2" 2>/dev/null && mkdir -p "$S/land2/gen" && echo upstream > "$S/land2/gen/out.txt" \
  && git -C "$S/land2" add gen/out.txt && git -C "$S/land2" commit -q -m "track gen/out.txt (#7)" && git -C "$S/land2" push -q origin main 2>/dev/null
assert_eq "delete-branch: the fast-forward would overwrite an ignored file: setup — the remote's main tracks the file" "upstream" "$(git -C "$S/o/r.git" show main:gen/out.txt 2>/dev/null)"
echo "gen/" >> "$C/.git/info/exclude"; mkdir -p "$C/gen"; echo "MY LOCAL OUTPUT" > "$C/gen/out.txt"
delete_branch
db_expect "delete-branch: the fast-forward would overwrite an ignored file" deleted deleted main
assert_eq "delete-branch: the fast-forward would overwrite an ignored file: default_updated" "false" "$(bc default_updated)"
assert_eq "delete-branch: the fast-forward would overwrite an ignored file: the file is unchanged" "MY LOCAL OUTPUT" "$(cat "$C/gen/out.txt" 2>/dev/null)"

# a symbolic ref of the run's name is kept: deleting through it deletes the branch it points to (verify r1 #10)
merged_run db-symref
git -C "$C" checkout -q main; git -C "$C" branch -q keep "$HEAD_SHA"; git -C "$C" update-ref -d refs/heads/idd/7-x
git -C "$C" symbolic-ref refs/heads/idd/7-x refs/heads/keep
delete_branch
db_expect "delete-branch: the local name is a symbolic ref" deleted kept main
assert_eq "delete-branch: the local name is a symbolic ref: the branch it points to still exists" "$HEAD_SHA" "$(local_tip keep)"
assert_eq "delete-branch: the local name is a symbolic ref: the alias is still a symbolic ref" "refs/heads/keep" "$(git -C "$C" symbolic-ref -q refs/heads/idd/7-x)"
assert_grep "delete-branch: the local name is a symbolic ref: the reason says so" "symbolic ref" "$(bc local_reason)"

# other open pull requests that use the branch keep the remote branch (verify r1 #3)
for row in head base unlistable fork fork-base head-base-fails limit; do
  merged_run "db-other-pr-$row"
  WANT_REMOTE=kept
  case "$row" in
    head) echo '[{"number": 10, "isCrossRepository": false}]' > "$S/gh/prs-head.json" ;;
    base) echo '[{"number": 11, "isCrossRepository": false}]' > "$S/gh/prs-base.json" ;;
    unlistable) echo 1 > "$S/gh/prs-other.rc" ;;
    fork) echo '[{"number": 12, "isCrossRepository": true}]' > "$S/gh/prs-head.json"; WANT_REMOTE=deleted ;;
    fork-base) echo '[{"number": 12, "isCrossRepository": true}]' > "$S/gh/prs-base.json" ;;
    head-base-fails) echo '[{"number": 10, "isCrossRepository": false}]' > "$S/gh/prs-head.json"; echo 1 > "$S/gh/prs-base.rc" ;;
    limit) python3 -c 'import json; print(json.dumps([{"number": n, "isCrossRepository": True} for n in range(100, 200)]))' > "$S/gh/prs-head.json" ;;
  esac
  delete_branch
  db_expect "delete-branch: another pull request ($row)" "$WANT_REMOTE" deleted main
  case "$row" in
    head) assert_grep "delete-branch: another pull request (head): the reason names it" "#10" "$(bc remote_reason)" ;;
    base) assert_grep "delete-branch: another pull request (base): the reason names it" "#11" "$(bc remote_reason)" ;;
    unlistable) assert_grep "delete-branch: another pull request (unlistable): the reason says the list could not be read" "could not list" "$(bc remote_reason)" ;;
    fork) assert_eq "delete-branch: another pull request (fork): the remote branch is gone" none "$(remote_tip idd/7-x)" ;;
    fork-base) assert_grep "delete-branch: another pull request (fork-base): the reason names it" "#12" "$(bc remote_reason)" ;;
    head-base-fails) assert_grep "delete-branch: another pull request (head-base-fails): the reason names the one found" "#10" "$(bc remote_reason)" ;;
    limit) assert_grep "delete-branch: another pull request (limit): the reason says the list stopped" "stopped at" "$(bc remote_reason)" ;;
  esac
  [ "$row" = fork ] || assert_eq "delete-branch: another pull request ($row): the remote branch is still at the head" "$HEAD_SHA" "$(remote_tip idd/7-x)"
  [ "$row" = fork ] || assert_eq "delete-branch: another pull request ($row): git was not asked to push" 0 "$(pushes)"
  case "$row" in
    unlistable) assert_output_grep "delete-branch: another pull request (unlistable): the open pull requests were asked for" '"number,isCrossRepository"' "$S/gh/calls.log" ;;
    head|head-base-fails|limit) refute_grep "delete-branch: another pull request ($row): the pull requests based on the branch were not needed" '"--base"' "$(cat "$S/gh/calls.log")" ;;
    *) assert_output_grep "delete-branch: another pull request ($row): the pull requests based on the branch were asked for too" '"--base", "idd/7-x"' "$S/gh/calls.log" ;;
  esac
  [ "$row" = unlistable ] || assert_output_grep "delete-branch: another pull request ($row): the head branch asked for is the run's" '"--head", "idd/7-x"' "$S/gh/calls.log"
done

# the remote paragraph of the requirement: an origin that is another repository, and a remote that cannot be read
merged_run db-origin-elsewhere
mkdir -p "$S/x"; cp -R "$S/o/r.git" "$S/x/y.git"; git -C "$C" remote set-url origin "$S/x/y.git"
delete_branch
db_expect "delete-branch: origin names another repository" kept kept idd/7-x
assert_eq "delete-branch: origin names another repository: the local branch is still there" "$HEAD_SHA" "$(local_tip idd/7-x)"
assert_eq "delete-branch: origin names another repository: git was not asked to fetch" 0 "$(git_calls fetch)"
assert_grep "delete-branch: origin names another repository: the local reason says so too" "origin" "$(bc local_reason)"
assert_eq "delete-branch: origin names another repository: that repository's branch is untouched" "$HEAD_SHA" "$(git -C "$S/x/y.git" rev-parse -q --verify refs/heads/idd/7-x)"
assert_grep "delete-branch: origin names another repository: the reason says so" "origin" "$(bc remote_reason)"
assert_eq "delete-branch: origin names another repository: git was not asked to push" 0 "$(pushes)"

for scheme in https ftp at scp; do   # https: a URL of another host; ftp: not a GitHub URL at all (the other message); at: a password that holds an @
  merged_run "db-origin-credentials-$scheme"
  case "$scheme" in at) CRED_URL="https://user:p@SECRET@example.test/o/r.git" ;; scp) CRED_URL="SECRET@example.test:o/r.git" ;; *) CRED_URL="$scheme://user:SECRET@example.test/o/r.git" ;; esac
  git -C "$C" remote set-url origin "$CRED_URL"
  delete_branch
  db_expect "delete-branch: origin with a user and password part ($scheme)" kept kept idd/7-x
  refute_grep "delete-branch: origin with a user and password part ($scheme): the remote reason does not carry it" "SECRET" "$(bc remote_reason)"
  refute_grep "delete-branch: origin with a user and password part ($scheme): the local reason does not carry it" "SECRET" "$(bc local_reason)"
  refute_grep "delete-branch: origin with a user and password part ($scheme): the printed line does not carry it" "SECRET" "$DB"
  assert_grep "delete-branch: origin with a user and password part ($scheme): the reason still names the host" "example.test" "$(bc remote_reason)"
done

merged_run db-remote-unreadable
mkdir -p "$S/gone/o"; git -C "$C" remote set-url origin "$S/gone/o/r.git"
delete_branch
db_expect "delete-branch: the remote cannot be read" kept deleted main
assert_grep "delete-branch: the remote cannot be read: the reason says so" "could not read the remote branch" "$(bc remote_reason)"
assert_eq "delete-branch: the remote cannot be read: default_updated" "false" "$(bc default_updated)"

# a fast-forward that fails is recorded and does not keep the branch
merged_run db-ff-fails; land_squash
git -C "$C" checkout -q main; echo own > "$C/own.txt"; git -C "$C" add own.txt; git -C "$C" commit -q -m "a commit origin does not have"; git -C "$C" checkout -q idd/7-x
delete_branch
db_expect "delete-branch: the default branch cannot be fast-forwarded" deleted deleted main
assert_eq "delete-branch: the default branch cannot be fast-forwarded: default_updated" "false" "$(bc default_updated)"
assert_eq "delete-branch: the default branch cannot be fast-forwarded: the local branch is gone" none "$(local_tip idd/7-x)"

for row in open closed other-branch other-commit fork unreadable; do
  merged_run "db-pr-$row"
  case "$row" in
    open) pr_view OPEN idd/7-x "$HEAD_SHA" false ;;
    closed) pr_view CLOSED idd/7-x "$HEAD_SHA" false ;;
    other-branch) pr_view MERGED other "$HEAD_SHA" false ;;
    other-commit) pr_view MERGED idd/7-x bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb false ;;
    fork) pr_view MERGED idd/7-x "$HEAD_SHA" true ;;
    unreadable) echo 1 > "$S/gh/pr-view.rc" ;;
  esac
  delete_branch
  db_expect "delete-branch: pull request $row" kept kept idd/7-x
  assert_eq "delete-branch: pull request $row: the remote branch is still at the head" "$HEAD_SHA" "$(remote_tip idd/7-x)"
  assert_eq "delete-branch: pull request $row: the local branch is still at the head" "$HEAD_SHA" "$(local_tip idd/7-x)"
  assert_eq "delete-branch: pull request $row: git was not asked to push" 0 "$(pushes)"
  assert_true "delete-branch: pull request $row: both reasons are given" '[ "$(bc remote_reason)" != "<missing>" ] && [ "$(bc local_reason)" != "<missing>" ]'
done

# fix round 2 of #644: a push that exits non-zero, the order of the checks, the checkout and the default branch
merged_run db-push-fails-after-delete
echo 'rc=1' > "$S/after-push.sh"
delete_branch
db_expect "delete-branch: the push deletes the branch and exits non-zero" deleted deleted main
assert_eq "delete-branch: the push deletes the branch and exits non-zero: the remote branch is gone" none "$(remote_tip idd/7-x)"
assert_eq "delete-branch: the push deletes the branch and exits non-zero: restore has the fetch and the push" "$(both_cmds)" "$(bc restore)"

merged_run db-push-fails-unreadable
printf 'touch "%s/fail-ls-remote"\nexit 1\n' "$S" > "$S/before-push.sh"
delete_branch
db_expect "delete-branch: the push fails and the remote cannot be read afterwards" unknown deleted main
assert_eq "delete-branch: the push fails and the remote cannot be read afterwards: the remote branch is still there" "$HEAD_SHA" "$(remote_tip idd/7-x)"
assert_true "delete-branch: the push fails and the remote cannot be read afterwards: a reason is given" '[ "$(bc remote_reason)" != "<missing>" ]'
assert_eq "delete-branch: the push fails and the remote cannot be read afterwards: restore has the fetch and the push" "$(both_cmds)" "$(bc restore)"

merged_run db-push-during-pr-list
printf 'git clone -q "%s/o/r.git" "%s/late" && git -C "%s/late" checkout -q idd/7-x && echo late > "%s/late/late.txt" && git -C "%s/late" add late.txt && git -C "%s/late" commit -q -m late && git -C "%s/late" push -q origin idd/7-x\n' "$S" "$S" "$S" "$S" "$S" "$S" "$S" > "$S/gh/on-pr-list.sh"
delete_branch
LATE=$(git -C "$S/o/r.git" rev-parse refs/heads/idd/7-x)
assert_true "delete-branch: a commit pushed while the open pull requests are listed: setup — the hook pushed it" '[ "$LATE" != "$HEAD_SHA" ]'
db_expect "delete-branch: a commit pushed while the open pull requests are listed" kept deleted main
assert_eq "delete-branch: a commit pushed while the open pull requests are listed: the remote branch is at the new commit" "$LATE" "$(remote_tip idd/7-x)"
assert_grep "delete-branch: a commit pushed while the open pull requests are listed: the reason names it" "${LATE:0:7}" "$(bc remote_reason)"

merged_run db-default-ahead; land_squash
git -C "$C" fetch -q origin main && git -C "$C" checkout -q main && git -C "$C" merge -q --ff-only origin/main && echo own > "$C/own2.txt" && git -C "$C" add own2.txt && git -C "$C" commit -q -m "a local commit on main" && git -C "$C" checkout -q idd/7-x
AHEAD=$(git -C "$C" rev-parse main)
delete_branch
db_expect "delete-branch: the local default branch holds origin's and one commit more" deleted deleted main
assert_eq "delete-branch: the local default branch holds origin's and one commit more: default_updated" true "$(bc default_updated)"
assert_eq "delete-branch: the local default branch holds origin's and one commit more: it did not move" "$AHEAD" "$(git -C "$C" rev-parse main)"
assert_true "delete-branch: the local default branch holds origin's and one commit more: it holds origin's" 'git -C "$C" merge-base --is-ancestor "$(git -C "$S/o/r.git" rev-parse main)" main'

merged_run db-post-checkout-fails
HOOKS=$(git -C "$C" rev-parse --git-path hooks); case "$HOOKS" in /*) ;; *) HOOKS="$C/$HOOKS" ;; esac
mkdir -p "$HOOKS"; printf '#!/bin/sh\nexit 1\n' > "$HOOKS/post-checkout"; chmod 755 "$HOOKS/post-checkout"
delete_branch
db_expect "delete-branch: a post-checkout hook exits 1" deleted kept main
assert_eq "delete-branch: a post-checkout hook exits 1: now_on is the default branch" main "$(bc now_on)"
assert_eq "delete-branch: a post-checkout hook exits 1: the local branch is still at the head" "$HEAD_SHA" "$(local_tip idd/7-x)"

merged_run db-symref-late
git -C "$C" branch keep "$HEAD_SHA"
printf 'git -C "%s" symbolic-ref refs/heads/idd/7-x refs/heads/keep\n' "$C" > "$S/before-update-ref.sh"
delete_branch
db_expect "delete-branch: the name becomes a symbolic ref after the checks" deleted deleted main
assert_eq "delete-branch: the name becomes a symbolic ref after the checks: keep still exists at the head" "$HEAD_SHA" "$(local_tip keep)"
assert_eq "delete-branch: the name becomes a symbolic ref after the checks: the name is gone" none "$(local_tip idd/7-x)"

# spec-example: idd-pr-hitl-modes / delete-branch when something else is going on
merged_run db-lease   # #650: a commit pushed after the tip was read and before the deletion
printf 'git clone -q "%s/o/r.git" "%s/late" 2>/dev/null && git -C "%s/late" checkout -q idd/7-x && git -C "%s/late" commit -q --allow-empty -m late && git -C "%s/late" push -q origin idd/7-x 2>/dev/null\n' "$S" "$S" "$S" "$S" "$S" > "$S/before-push.sh"
delete_branch; db_expect "a push between the last look and the deletion (#650)" kept deleted main
assert_eq "… the late commit is still on the remote" "late" "$(git -C "$S/o/r.git" log -1 --format=%s idd/7-x)"
assert_grep "… the deletion named the commit it may delete" "--force-with-lease=refs/heads/idd/7-x:$HEAD_SHA" "$(cat "$S/git.log")"
merged_run db-no-force; delete_branch; assert_eq "no plain --force is ever given to git" 0 "$(grep -cE -- '--force( |$)' "$S/git.log")"
on_delete() { # text — a workflow file on the remote's main (#651)
  git clone -q "$S/o/r.git" "$S/wf" 2>/dev/null; mkdir -p "$S/wf/.github/workflows"; printf '%s\n' "$1" > "$S/wf/.github/workflows/w.yml"
  git -C "$S/wf" add .github; git -C "$S/wf" commit -q -m wf; git -C "$S/wf" push -q origin main 2>/dev/null
}
merged_run db-on-delete; on_delete $'on:\n  delete:\njobs: {}'; delete_branch; db_expect "a workflow that runs on delete (#651)" kept deleted main
assert_grep "… the reason names it" ".github/workflows/w.yml runs when a branch is deleted" "$(bc remote_reason)"
merged_run db-on-delete-list; on_delete 'on: [push, delete]'; delete_branch; db_expect "a list of events with delete" kept deleted main
merged_run db-on-unreadable; on_delete 'on: {delete: {}}'; delete_branch; db_expect "a workflow whose events cannot be read" kept deleted main
assert_grep "… the reason says so" "cannot be read" "$(bc remote_reason)"
merged_run db-on-push; on_delete 'on: push'; delete_branch; db_expect "a workflow that does not run on delete" deleted deleted main
# #652: another worktree stopped in the middle of a rebase of the run's branch shows a detached HEAD
merged_run db-rebase; git -C "$C" checkout -q main; echo other > "$C/f.txt"; git -C "$C" commit -q -am "local (#7)"; git -C "$C" worktree add -q "$S/wt" idd/7-x 2>/dev/null
git -C "$S/wt" rebase main >/dev/null 2>&1; assert_eq "setup: the worktree is in the middle of a rebase, on no branch" "" "$(git -C "$S/wt" branch --show-current)"
delete_branch; db_expect "another worktree is rebasing the branch (#652)" deleted kept
assert_grep "… the reason says so" "being rebased" "$(bc local_reason)"
merged_run db-rebase-closed; git -C "$C" checkout -q main; git -C "$C" worktree add -q --detach "$S/wt" 2>/dev/null; ln -s rebase-merge "$(git -C "$S/wt" rev-parse --absolute-git-dir)/rebase-merge"
delete_branch; db_expect "a rebase folder that cannot be looked into: kept (#652)" deleted kept
merged_run db-revparse; printf '#!/bin/sh\ncase " $* " in *" for-each-ref "*|*" rev-parse -q --verify refs/heads/idd/7-x"*) exit 128 ;; esac\nexec git "$@"\n' > "$S/broken.src"; install -m 755 "$S/broken.src" "$S/broken"
DB=$(IDD_GIT="$S/broken" IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" delete-branch --cwd "$C" --repo $REPO --issue $N 2>/dev/null); DB_RC=$?
db_expect "git cannot read the local branch: kept, not absent (#652)" deleted kept
assert_grep "… the reason says so" "could not read the local branch" "$(bc local_reason)"
merged_run db-config-left; printf '#!/bin/sh\ncase " $* " in *" --remove-section "*) echo "could not lock config file" >&2; exit 255 ;; esac\nexec git "$@"\n' > "$S/broken.src"; install -m 755 "$S/broken.src" "$S/broken"
git -C "$C" config branch.idd/7-x.remote origin
DB=$(IDD_GIT="$S/broken" IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" delete-branch --cwd "$C" --repo $REPO --issue $N 2>/dev/null); DB_RC=$?
db_expect "the branch's config section stays (#652)" deleted deleted main
assert_grep "… and the record says so" "could not lock config file" "$(bc config_section)"
merged_run db-config-clean; delete_branch; assert_eq "a config section that went: no word about it" "<missing>" "$(bc config_section)"
merged_run db-refspec; land_squash; git -C "$C" config remote.origin.fetch "+refs/heads/idd/*:refs/remotes/origin/idd/*"; delete_branch
db_expect "the refspec leaves the default branch out (#652)" deleted deleted main
assert_eq "… the default branch holds the squash all the same" "$(git -C "$S/o/r.git" rev-parse main) true" "$(git -C "$C" rev-parse main) $(bc default_updated)"
# spec-example: idd-pr-hitl-modes / delete-branch with nothing to act on
for row in deep no-result stopped pushed no-state no-field odd-field default-branch odd-name odd-default lock-default lock-branch other-issue direct-path no-pr no-sha no-run-id other-run-id keep; do
  WANT=skipped; WANT_RC=3
  case "$row" in
    no-result) pr_scenario "db-none-$row"; git -C "$C" push -q -u origin idd/7-x 2>/dev/null; HEAD_SHA=$SHA ;;
    # a result record nested so deep that loading it raises an error delete-branch has no case for (RecursionError)
    deep) merged_run "db-none-$row"; python3 -c 'print("[" * 100000 + "]" * 100000)' > "$C/.claude/.idd/state/idd-all-result-$N.json" ;;
    # Both records name the pull request and the verified commit, and gh reports the pull request as MERGED: only
    # the record's status keeps the branch (a stop after the merge call started is such a record).
    stopped) pr_scenario "db-none-$row"; git -C "$C" push -q -u origin idd/7-x 2>/dev/null; HEAD_SHA=$SHA
             printf '{"status": "stopped", "reason": "interrupted after the merge call started", "pr": 9, "verified_sha": "%s", "merge_attempted": true, "default": "main"}' "$SHA" > "$C/.claude/.idd/state/idd-all-result-$N.json" ;;
    pushed) pr_scenario "db-none-$row"; git -C "$C" push -q -u origin idd/7-x 2>/dev/null; HEAD_SHA=$SHA
            printf '{"status": "pushed", "pr": 9, "verified_sha": "%s", "push_to": "%s", "default": "main"}' "$SHA" "$SHA" > "$C/.claude/.idd/state/idd-all-result-$N.json" ;;
    no-state) merged_run "db-none-$row"; rm -f "$C/.claude/.idd/state/idd-all-run-$N.json" ;;
    no-field|odd-field|default-branch|odd-name|odd-default|lock-default|lock-branch|other-issue|direct-path) merged_run "db-none-$row"
      python3 - "$C/.claude/.idd/state/idd-all-run-$N.json" "$row" <<'PY'
import json, sys
p, row = sys.argv[1:3]; d = json.load(open(p))
if row == "no-field": d.pop("merged_branch", None)
elif row == "default-branch": d["branch"] = "main"
elif row == "other-issue": d["issue"] = 8
elif row == "direct-path": d["path"] = "direct-commit"
elif row == "odd-default": d["default"] = "--x"
elif row == "odd-field": d["merged_branch"] = "later"
elif row == "lock-default": d["default"] = "main.lock"
elif row == "lock-branch": d["branch"] = "idd/7-x.lock"
else: d["branch"] = "--upload-pack=x"
json.dump(d, open(p, "w"))
PY
      ;;
    no-pr|no-sha|no-run-id|other-run-id) merged_run "db-none-$row"
      python3 - "$C/.claude/.idd/state/idd-all-result-$N.json" "$row" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); r = sys.argv[2]
if r == "other-run-id": d["run_id"] = "another-run"
else: d.pop({"no-pr": "pr", "no-sha": "verified_sha", "no-run-id": "run_id"}[r], None)
json.dump(d, open(sys.argv[1], "w"))
PY
      ;;
    keep) merged_run "db-none-$row" keep; WANT=kept; WANT_RC=0 ;;
  esac
  RESULT="$C/.claude/.idd/state/idd-all-result-$N.json"
  BEFORE=$(cat "$RESULT" 2>/dev/null)
  delete_branch
  assert_eq "delete-branch: $row: status" "$WANT" "$(printf '%s' "$DB" | field status)"
  assert_exit "delete-branch: $row: exit" "$WANT_RC" "$DB_RC"
  assert_true "delete-branch: $row: a reason is given" '[ -n "$(printf "%s" "$DB" | field reason)" ] && [ "$(printf "%s" "$DB" | field reason)" != "<missing>" ]'
  assert_eq "delete-branch: $row: the remote branch is still at the head" "$HEAD_SHA" "$(remote_tip idd/7-x)"
  assert_eq "delete-branch: $row: the local branch is still at the head" "$HEAD_SHA" "$(local_tip idd/7-x)"
  assert_eq "delete-branch: $row: git was not asked to push" 0 "$(pushes)"
  assert_eq "delete-branch: $row: the clone is still on the run's branch" "idd/7-x" "$(git -C "$C" branch --show-current)"
  assert_eq "delete-branch: $row: git was not asked to check out a branch" 0 "$(git_calls checkout)"
  [ "$row" != deep ] || assert_grep "delete-branch: deep: the reason names the error it did not expect" "internal error: RecursionError" "$(printf '%s' "$DB" | field reason)"
  assert_eq "delete-branch: $row: the result record is as it was" "$BEFORE" "$(cat "$RESULT" 2>/dev/null)"
  [ "$row" != odd-field ] || assert_grep "delete-branch: odd-field: the reason names the value" "later" "$(printf '%s' "$DB" | field reason)"
done

# spec-example: idd-pr-hitl-modes / restoring a deleted branch
merged_run db-restore; land_squash
git -C "$S/o/r.git" update-ref refs/pull/9/head "$HEAD_SHA"
delete_branch
db_expect "restore: both deleted first" deleted deleted main
python3 - "$RESULT" > "$S/restore.sh" <<'PY'
import json, sys
print("\n".join(json.load(open(sys.argv[1]))["branch_cleanup"]["restore"]))
PY
assert_eq "restore: the commands are the two the spec names" "git fetch origin refs/pull/9/head:refs/heads/idd/7-x|git push origin $HEAD_SHA:refs/heads/idd/7-x" "$(paste -sd'|' "$S/restore.sh")"
( cd "$C" && sh -e "$S/restore.sh" ) >"$S/restore.out" 2>&1; assert_exit "restore: the commands run in the clone" 0 $?
assert_eq "restore: the local branch is back at the head" "$HEAD_SHA" "$(local_tip idd/7-x)"
assert_eq "restore: the remote branch is back at the head" "$HEAD_SHA" "$(remote_tip idd/7-x)"

# what restore holds when only one of the two was deleted
merged_run db-restore-local-only
git -C "$S/o/r.git" update-ref -d refs/heads/idd/7-x
delete_branch
assert_eq "restore: only the local branch was deleted → the fetch alone" '["git fetch origin refs/pull/9/head:refs/heads/idd/7-x"]' "$(bc restore)"
merged_run db-restore-none
pr_view OPEN idd/7-x "$HEAD_SHA" false
delete_branch
assert_eq "restore: nothing deleted → no command" '[]' "$(bc restore)"

# spec-example: idd-pr-hitl-modes / restoring the remote branch after the local branch moved
merged_run db-restore-local-moved
work_commit "more (#7)"; MORE=$SHA
git -C "$S/o/r.git" update-ref refs/pull/9/head "$HEAD_SHA"
delete_branch
db_expect "restore after the local branch moved: the remote branch was deleted, the local one kept" deleted kept idd/7-x
assert_eq "restore after the local branch moved: restore is the one push of the head commit" "$(push_cmd)" "$(bc restore)"
run_restore; assert_exit "restore after the local branch moved: the command runs in the clone" 0 "$RESTORE_RC"
assert_eq "restore after the local branch moved: the remote branch is back at the head commit" "$HEAD_SHA" "$(remote_tip idd/7-x)"
assert_eq "restore after the local branch moved: the local branch is still at its later commit" "$MORE" "$(local_tip idd/7-x)"

# spec-example: idd-pr-hitl-modes / a second delete-branch call
merged_run db-again-both; land_squash
delete_branch
db_expect "second call: the first call deleted both" deleted deleted main
FIRST=$(bc restore); P1=$(pushes)
delete_branch
db_expect "second call: both were deleted before" deleted deleted main
assert_eq "second call: both were deleted before: the first call's restore is the two commands" "$(both_cmds)" "$FIRST"
assert_eq "second call: both were deleted before: restore is the same as after the first call" "$FIRST" "$(bc restore)"
assert_eq "second call: both were deleted before: git was not asked to push again" "$P1" "$(pushes)"
assert_eq "second call: both were deleted before: default_updated is carried over" "true" "$(bc default_updated)"

merged_run db-again-remote-retry
git -C "$S/o/r.git" config receive.denyDeletes true
delete_branch
db_expect "second call: the first call could not delete the remote branch" kept deleted main
assert_eq "second call: the first call could not delete the remote branch: restore is the fetch" "$(fetch_cmd)" "$(bc restore)"
git -C "$S/o/r.git" config receive.denyDeletes false
delete_branch
db_expect "second call: the remote accepts the deletion now" deleted deleted main
assert_eq "second call: the remote accepts the deletion now: the remote branch is gone" none "$(remote_tip idd/7-x)"
assert_eq "second call: the remote accepts the deletion now: restore has the fetch and the push" "$(both_cmds)" "$(bc restore)"
assert_eq "second call: the remote accepts the deletion now: no reason is left for the remote branch" "<missing>" "$(bc remote_reason)"

merged_run db-again-pr-unreadable
git -C "$S/o/r.git" config receive.denyDeletes true
delete_branch
echo 1 > "$S/gh/pr-view.rc"
delete_branch
db_expect "second call: the pull request cannot be read" kept deleted main
assert_true "second call: the pull request cannot be read: the remote branch has a reason" '[ "$(bc remote_reason)" != "<missing>" ]'
assert_eq "second call: the pull request cannot be read: no reason for the branch deleted before" "<missing>" "$(bc local_reason)"
assert_eq "second call: the pull request cannot be read: restore keeps the fetch" "$(fetch_cmd)" "$(bc restore)"
assert_eq "second call: the pull request cannot be read: the remote branch is still there" "$HEAD_SHA" "$(remote_tip idd/7-x)"

merged_run db-again-recreated; land_squash
delete_branch
git -C "$C" branch -q idd/7-x "$HEAD_SHA"
delete_branch
db_expect "second call: the local branch was created again" deleted deleted main
assert_eq "second call: the local branch was created again: it is left as it is" "$HEAD_SHA" "$(local_tip idd/7-x)"
assert_eq "second call: the local branch was created again: restore has both commands" "$(both_cmds)" "$(bc restore)"

merged_run db-again-other-record; land_squash
delete_branch
python3 - "$RESULT" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["branch_cleanup"]["sha"] = "b" * 40; json.dump(d, open(sys.argv[1], "w"))
PY
delete_branch
db_expect "second call: the recorded cleanup names another commit" absent absent main
assert_eq "second call: the recorded cleanup names another commit: nothing to restore" "[]" "$(bc restore)"

merged_run db-again-absent-then-created
git -C "$C" checkout -q main; git -C "$C" update-ref -d refs/heads/idd/7-x
delete_branch
db_expect "second call: the first call found no local branch" deleted absent main
git -C "$C" branch -q idd/7-x "$HEAD_SHA"
delete_branch
db_expect "second call: a local branch created after a first call that found none is handled" deleted deleted main
assert_eq "second call: a local branch created after a first call that found none: it is gone" none "$(local_tip idd/7-x)"

# spectra-scenario: idd-pr-hitl-modes / another command writes the result meanwhile / the result changes while a command waits for the lock of the issue
# reset: its first look finds nothing that may record a merge; a close stage writes that a merge may have happened before
# reset takes the lock (IDD_RESET_PAUSE stops it there). reset looks again under the lock (#761)
merged_run reset-looks-again; P="$S/pause"
python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["status"]="stopped"; d["reason"]="CI failed"; json.dump(d, open(p,"w"))' "$RESULT"
IDD_RESET_PAUSE="$P" python3 "$CS" reset --cwd "$C" --issue $N --finish yes 2> "$S/err" & RP=$!
wait_for "$P.checked"
python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["merge_attempted"]=True; json.dump(d, open(p,"w"))' "$RESULT"
: > "$P.go"; wait "$RP"; assert_exit "reset, a merge started after its first look: exit 0" 0 $?
assert_eq "reset, a merge started after its first look: the result is kept" "True" "$(field merge_attempted < "$RESULT" 2>/dev/null)"
assert_true "reset, a merge started after its first look: and the run it goes with" '[ -f "$C/.claude/.idd/state/idd-all-run-7.json" ]'
assert_grep "reset, a merge started after its first look: says why" "the result may record a merge" "$(cat "$S/err")"

# init: its first look finds a stop without a merge call; the close stage of the run it would replace writes that a merge
# may have happened after init asked for the lock and before it has it. init looks again under the lock
merged_run init-looks-again
python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["status"]="stopped"; d["reason"]="CI failed"; json.dump(d, open(p,"w"))' "$RESULT"
printf '{"old": true}\n' > "$C/.claude/.idd/state/idd-all-gate-7.json"; RID=$(state_val 'st["run_id"]')
IL=$(python3 - "$CS" "$C" "$REPO" "$N" "$HERE" 2> "$S/err" <<'PY'
import contextlib, importlib.util, io, sys
cs, cwd, repo, n, here = sys.argv[1:]
sys.dont_write_bytecode = True; sys.path.insert(0, here); import lock_holder
spec = importlib.util.spec_from_file_location("cs", cs); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
out = io.StringIO()
with lock_holder.held(m, cwd, n, change={"merge_attempted": True}, into=m.result_path(cwd, n)) as seen, contextlib.redirect_stdout(out):
    rc = m.cmd_init(["--cwd", cwd, "--repo", repo, "--issue", n, "--path", "PR", "--requested-path", "PR", "--interaction", "unattended",
                     "--branch", "idd/7-x", "--default", "main", "--review", "no", "--in-chain", "no", "--stop", "none",
                     "--merged-branch", "delete", "--rest-root", "none", "--rest-token", "none", "--questions", "unavailable"])
print(*seen, rc, repr(out.getvalue()))
PY
)
assert_eq "init, a merge started after its first look: exit 3, and it prints no run_id" "waited 3 ''" "$IL"
assert_eq "init, a merge started after its first look: the result is kept" "True" "$(field merge_attempted < "$RESULT" 2>/dev/null)"
assert_eq "init, a merge started after its first look: and the run it goes with, with the gate's answer" "$RID yes" \
  "$(state_val 'st["run_id"]') $([ -e "$C/.claude/.idd/state/idd-all-gate-7.json" ] && echo yes || echo no)"
assert_grep "init, a merge started after its first look: says why" "may record a merge of #7" "$(cat "$S/err")"

# delete-branch: the lock of the issue is held from before its first write until another command has written a result there
merged_run db-result-under-lock; land_squash
cat > "$S/holder.py" <<'PY'
import fcntl, json, os, sys, time
lock, result, held, done = sys.argv[1:]
f = open(lock, "a"); fcntl.flock(f, fcntl.LOCK_EX); open(held, "w").close()
end = time.time() + 5   # a delete-branch that does not wait for the lock ends before this
while not os.path.exists(done) and time.time() < end:
    time.sleep(0.05)
d = json.load(open(result)); d["run_id"] = "another run"; json.dump(d, open(result, "w"))
PY
printf 'python3 "%s" "%s" "%s" "%s" "%s" < /dev/null > /dev/null 2>&1 &\ni=0; while [ ! -e "%s" ] && [ $i -le 6000 ]; do i=$((i + 1)); sleep 0.05; done\n' \
  "$S/holder.py" "$C/.claude/.idd/state/idd-all-run-7.lock" "$RESULT" "$S/held" "$S/db-done" "$S/held" > "$S/gh/on-pr-list.sh"
delete_branch; : > "$S/db-done"
assert_true "delete-branch, the lock of the issue held: it was held" '[ -e "$S/held" ]'
assert_eq "delete-branch, another command wrote the result before it had the lock: both branches are kept" "kept kept" "$(printf '%s' "$DB" | field remote) $(printf '%s' "$DB" | field local)"
assert_grep "delete-branch, another command wrote the result before it had the lock: says so" "the result record changed" "$(printf '%s' "$DB" | field remote_reason)"
assert_eq "delete-branch, another command wrote the result before it had the lock: the remote branch is there" "$HEAD_SHA" "$(remote_tip idd/7-x)"
assert_eq "delete-branch, another command wrote the result before it had the lock: that result is as it was written" "another run <missing>" "$(field run_id < "$RESULT") $(bc remote)"

# fix round 2 of #644: a branch an earlier call recorded as deleting
merged_run db-again-deleting-remote
git -C "$S/o/r.git" update-ref -d refs/heads/idd/7-x
python3 - "$RESULT" "$HEAD_SHA" remote <<'PY'
import json, sys
p, sha, side = sys.argv[1:4]; d = json.load(open(p))
cmd = "git push origin %s:refs/heads/idd/7-x" % sha if side == "remote" else "git fetch origin refs/pull/9/head:refs/heads/idd/7-x"
d["branch_cleanup"] = {"branch": "idd/7-x", "sha": sha, "pr": 9, side: "deleting", "restore": [cmd]}
json.dump(d, open(p, "w"))
PY
delete_branch
db_expect "second call: the remote branch was recorded as deleting and is gone" deleted deleted main
assert_eq "second call: the remote branch was recorded as deleting and is gone: restore has the fetch and the push" "$(both_cmds)" "$(bc restore)"
assert_eq "second call: the remote branch was recorded as deleting and is gone: git was not asked to push" 0 "$(pushes)"

merged_run db-again-deleting-local
python3 - "$RESULT" "$HEAD_SHA" local <<'PY'
import json, sys
p, sha, side = sys.argv[1:4]; d = json.load(open(p))
cmd = "git push origin %s:refs/heads/idd/7-x" % sha if side == "remote" else "git fetch origin refs/pull/9/head:refs/heads/idd/7-x"
d["branch_cleanup"] = {"branch": "idd/7-x", "sha": sha, "pr": 9, side: "deleting", "restore": [cmd]}
json.dump(d, open(p, "w"))
PY
delete_branch
db_expect "second call: the local branch was recorded as deleting and is still there" deleted deleted main
assert_eq "second call: the local branch was recorded as deleting and is still there: it is gone now" none "$(local_tip idd/7-x)"

merged_run db-again-deleting-unreadable
git -C "$S/o/r.git" update-ref -d refs/heads/idd/7-x
python3 - "$RESULT" "$HEAD_SHA" remote <<'PY'
import json, sys
p, sha, side = sys.argv[1:4]; d = json.load(open(p))
d["branch_cleanup"] = {"branch": "idd/7-x", "sha": sha, "pr": 9, side: "deleting", "restore": ["git push origin %s:refs/heads/idd/7-x" % sha]}
json.dump(d, open(p, "w"))
PY
echo 1 > "$S/gh/pr-view.rc"
delete_branch
db_expect "second call: the remote branch was recorded as deleting and the pull request cannot be read" unknown kept idd/7-x
assert_eq "second call: … restore still has the push" "$(push_cmd)" "$(bc restore)"
assert_true "second call: … the remote reason is given" '[ "$(bc remote_reason)" != "<missing>" ]'

merged_run db-again-unknown-gone
git -C "$S/o/r.git" update-ref -d refs/heads/idd/7-x
python3 - "$RESULT" "$HEAD_SHA" <<'PY'
import json, sys
p, sha = sys.argv[1:3]; d = json.load(open(p))
d["branch_cleanup"] = {"branch": "idd/7-x", "sha": sha, "pr": 9, "remote": "unknown", "remote_reason": "the test", "restore": ["git push origin %s:refs/heads/idd/7-x" % sha]}
json.dump(d, open(p, "w"))
PY
delete_branch
db_expect "second call: the remote branch was recorded as unknown and is gone" deleted deleted main
assert_eq "second call: the remote branch was recorded as unknown and is gone: restore has the fetch and the push" "$(both_cmds)" "$(bc restore)"

merged_run db-again-deleting-remote-unreadable
python3 - "$RESULT" "$HEAD_SHA" <<'PY'
import json, sys
p, sha = sys.argv[1:3]; d = json.load(open(p))
d["branch_cleanup"] = {"branch": "idd/7-x", "sha": sha, "pr": 9, "remote": "deleting", "restore": ["git push origin %s:refs/heads/idd/7-x" % sha]}
json.dump(d, open(p, "w"))
PY
mkdir -p "$S/gone/o"; git -C "$C" remote set-url origin "$S/gone/o/r.git"
delete_branch
db_expect "second call: the remote branch was recorded as deleting and the remote cannot be read" unknown deleted main
assert_eq "second call: the remote branch was recorded as deleting and the remote cannot be read: restore has the fetch and the push" "$(both_cmds)" "$(bc restore)"
assert_grep "second call: the remote branch was recorded as deleting and the remote cannot be read: the reason says so" "could not read the remote branch" "$(bc remote_reason)"

# the record written before each deletion
merged_run db-deleting-recorded; land_squash
printf 'cp "%s" "%s/at-push.json"\n' "$RESULT" "$S" > "$S/before-push.sh"
printf 'cp "%s" "%s/at-update-ref.json"\n' "$RESULT" "$S" > "$S/before-update-ref.sh"
delete_branch
db_expect "deleting: both deleted" deleted deleted main
assert_eq "deleting: when the remote deletion starts, the record says deleting for it" deleting "$(at_hook at-push.json remote)"
assert_eq "deleting: … with the push in restore" "$(push_cmd)" "$(at_hook at-push.json restore)"
assert_eq "deleting: when the local deletion starts, the record says deleting for it" deleting "$(at_hook at-update-ref.json local)"
assert_eq "deleting: … and deleted for the remote branch" deleted "$(at_hook at-update-ref.json remote)"
assert_eq "deleting: … with both commands in restore" "$(both_cmds)" "$(at_hook at-update-ref.json restore)"

merged_run db-deleting-unrecordable
printf 'printf %%s %s > "%s"\n' "'{\"status\": \"stopped\", \"reason\": \"replaced by the test\"}'" "$RESULT" > "$S/gh/on-pr-list.sh"
delete_branch
assert_exit "deleting cannot be recorded: exit 0" 0 "$DB_RC"
assert_eq "deleting cannot be recorded: both kept" "kept kept" "$(printf '%s' "$DB" | field remote) $(printf '%s' "$DB" | field local)"
assert_grep "deleting cannot be recorded: the remote reason says so" "could not record" "$(printf '%s' "$DB" | field remote_reason)"
assert_grep "deleting cannot be recorded: the local reason says so" "could not record" "$(printf '%s' "$DB" | field local_reason)"
assert_eq "deleting cannot be recorded: both branches are still at the head" "$HEAD_SHA $HEAD_SHA" "$(remote_tip idd/7-x) $(local_tip idd/7-x)"
assert_grep "deleting cannot be recorded: the printed line carries result_file" "not written" "$(printf '%s' "$DB" | field result_file)"
assert_eq "deleting cannot be recorded: restore is empty" "[]" "$(printf '%s' "$DB" | python3 -c 'import json,sys; print(json.dumps(json.loads(sys.stdin.read()).get("restore")))')"

merged_run db-deleting-other-run
python3 - "$RESULT" > "$S/other-run.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["run_id"] = "another-run"; print(json.dumps(d))
PY
printf 'cp "%s/other-run.json" "%s"\n' "$S" "$RESULT" > "$S/gh/on-pr-list.sh"
delete_branch
assert_eq "deleting into another run's record: both kept" "kept kept" "$(printf '%s' "$DB" | field remote) $(printf '%s' "$DB" | field local)"
assert_eq "deleting into another run's record: both branches are still at the head" "$HEAD_SHA $HEAD_SHA" "$(remote_tip idd/7-x) $(local_tip idd/7-x)"
assert_eq "deleting into another run's record: that record has no branch_cleanup" "<missing>" "$(field branch_cleanup < "$RESULT")"

# spec-example: idd-pr-hitl-modes / the result record changes while the branches are handled
merged_run db-result-changed; land_squash
printf 'printf %%s %s > "%s"\n' "'{\"status\": \"stopped\", \"reason\": \"replaced by the test\"}'" "$RESULT" > "$S/after-update-ref.sh"
delete_branch
assert_exit "result record changed: exit 0" 0 "$DB_RC"
assert_eq "result record changed: the printed line says done" "done" "$(printf '%s' "$DB" | field status)"
assert_eq "result record changed: the printed line has both outcomes" "deleted deleted" "$(printf '%s' "$DB" | field remote) $(printf '%s' "$DB" | field local)"
assert_eq "result record changed: the printed line has the two restore commands" "$(both_cmds)" "$(printf '%s' "$DB" | python3 -c 'import json,sys; print(json.dumps(json.loads(sys.stdin.read()).get("restore")))')"
assert_grep "result record changed: the printed line carries result_file" "not written" "$(printf '%s' "$DB" | field result_file)"
assert_eq "result record changed: the record is the replaced one" "stopped" "$(field status < "$RESULT")"
assert_eq "result record changed: … without branch_cleanup" "<missing>" "$(field branch_cleanup < "$RESULT")"
assert_eq "result record changed: both branches are gone" "none none" "$(remote_tip idd/7-x) $(local_tip idd/7-x)"

merged_run db-result-deep; land_squash
printf 'python3 -c %s > "%s"\n' "'print(\"[\" * 100000 + \"]\" * 100000)'" "$RESULT" > "$S/after-update-ref.sh"
delete_branch
assert_exit "result record nested too deep: exit 0" 0 "$DB_RC"
assert_eq "result record nested too deep: the printed line says done" "done" "$(printf '%s' "$DB" | field status)"
assert_grep "result record nested too deep: the printed line carries result_file" "not written" "$(printf '%s' "$DB" | field result_file)"
refute_grep "result record nested too deep: no traceback" "Traceback" "$(cat "$S/db-err")"

# usage
new_scenario db-usage
python3 "$CS" delete-branch --cwd "$C" --repo $REPO >/dev/null 2>&1; assert_exit "delete-branch: a missing --issue is a usage error" 64 $?
python3 "$CS" delete-branch --cwd "$C" --repo "not a repo" --issue $N >/dev/null 2>&1; assert_exit "delete-branch: a malformed repo is a usage error" 64 $?


echo "close-stage: an issue of a rest run (#478)"
# spec-example: idd-all-rest / the close stage of a session that was taken over
RTOKEN=00112233445566778899aabb; OTHER=ffeeddccbbaa998877665544
rest_scenario() { # name [path] → a PR-mode scenario ready to merge, or with direct-commit one ready to push (#583), whose
  # clone is the directory of #7 of a rest run at RR (review off)
  local way="${2:-PR}" br=idd/7-x inter=unattended; [ "$way" = PR ] || br=main
  new_scenario "$1"
  mkdir -p "$S/root/.claude/worktrees"; RR=$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$S/root")
  mv "$C" "$RR/.claude/worktrees/rest-7"; C="$RR/.claude/worktrees/rest-7"
  [ "$br" = main ] || git -C "$C" checkout -q -b "$br"
  work_commit "feat: thing (#7)"
  pr_fixture "$SHA"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"
  python3 - "$RR" "$C" "$(git -C "$C" config --file "$C/.git/config" --get remote.origin.url)" "$RTOKEN" "$way" <<'REST_PY'
import hashlib, json, os, sys, time
root, d, origin, token, way = sys.argv[1:6]
stamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
os.makedirs(f"{root}/.claude/.idd/state", exist_ok=True)
json.dump({"version": 7, "repo": "o/r", "path": way, "default": "main", "origin": origin, "review": False, "started_at": stamp, "updated_at": stamp,
           "token_digest": hashlib.sha256(token.encode()).hexdigest(), "stop": None,
           "attempts": [{"issue": 7, "handed_at": stamp, "outcome": None, "reason": "", "recorded_at": None, "dir": d, "made": True,
                         "left": None, "mark": "m" * 32, "origin": origin, "push": origin, "tmps": []}]},
          open(f"{root}/.claude/.idd/state/idd-all-rest.json", "w"))
json.dump({"mark": "m" * 32}, open(f"{d}/.git/idd-rest-mark", "w"))
REST_PY
  set_premise "- **Premise**: 1 — src/thing.py still does it"
  python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path "$way" --requested-path "$way" --interaction "$inter" --branch "$br" \
    --default main --review no --in-chain no --stop none --merged-branch delete --rest-root "$RR" --rest-token "$RTOKEN" > /dev/null
}
rest_stage() { # [token] → OUT, RC of close-stage.py run in the directory of #7 (no --rest-token when the argument is -),
  # after Phase 4's gate judged the round with the token of the run (#595: the close stage merges a judged round only)
  local tk=(--rest-token "${1:-$RTOKEN}"); [ "${1:-}" = - ] && tk=()
  IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")" \
    --rest-token "$RTOKEN" >/dev/null 2>&1
  OUT=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" run --cwd "$C" --repo $REPO --issue $N --ci-timeout 0.5 --ci-grace 0 ${tk[@]+"${tk[@]}"} 2>"$S/err"); RC=$?   # ${tk[@]+…}: an empty array under set -u, bash 3.2 (#532)
}
retoken() { python3 -c 'import hashlib,json,sys; p=sys.argv[1]; s=json.load(open(p)); s["token_digest"]=hashlib.sha256(sys.argv[2].encode()).hexdigest(); json.dump(s, open(p,"w"))' "$RR/.claude/.idd/state/idd-all-rest.json" "$1"; }
took_scenario() { # name [workflow…] → a rest scenario whose issue was handed out for PR #9, opened two days ago; the Diagnosis is older (#940)
  rest_scenario "$1"
  python3 - "$RR/.claude/.idd/state/idd-all-rest.json" <<'TOOK_PY'
import json, sys, time
st = json.load(open(sys.argv[1]))
ago = lambda days: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - days * 86400))
st["attempts"][0].update(pr=9, branch="idd/7-x", opened=ago(2), since=ago(4), diagnosis=1)
json.dump(st, open(sys.argv[1], "w"))
TOOK_PY
  commits_by '"me"' '"me"'
}
bot_reviewed() { # state → PR #9 has one review, by a bot, with that state
  printf '{"data":{"repository":{"pullRequest":{"author":{"login":"me"},"isDraft":false,"reviewDecision":null,"reviews":{"totalCount":1,"nodes":[{"author":{"login":"rev","__typename":"Bot"},"state":"%s"}]},"comments":{"totalCount":0,"nodes":[]},"userContentEdits":{"totalCount":0,"nodes":[]},"timelineItems":{"totalCount":0,"filteredCount":0,"nodes":[]}}}}}' "$1" > "$S/gh/pr-people.json"
}
ci_comment() { # result → the record of the CI gate for the head of PR #9, posted by this account
  python3 - "$S/gh/comments.json" "$1" "$SHA" <<'EOF'
import json, sys, time
cs = json.load(open(sys.argv[1])); t = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
cs.insert(1, {"id": 80, "html_url": "u80", "user": {"login": "me", "type": "User"}, "author_association": "MEMBER", "created_at": t, "updated_at": t,
              "body": f"## Local CI: {sys.argv[2]}\n\n- **Commit**: `{sys.argv[3]}`\n", "body_html": "<h2>Local CI</h2>"})
json.dump(cs, open(sys.argv[1], "w"))
EOF
}
pr_accounts_all() { git -C "$C" rev-list origin/main..HEAD | python3 -c 'import json,sys; print(json.dumps([{"sha": s, "author": "me", "committer": "me"} for s in sys.stdin.read().split()]))' > "$S/gh/pr-accounts.json"; }   # every commit of PR #9 is by this account
commits_by() { # author committer → GitHub's accounts of the commit of PR #9
  printf '[{"sha":"%s","author":%s,"committer":%s}]' "$SHA" "$1" "$2" > "$S/gh/pr-accounts.json"
}
rest_scenario rest-happy; rest_stage
assert_eq "rest: with the token of the run, the issue is merged" "merged" "$(printf '%s' "$OUT" | field status)"
# spectra-scenario: idd-all-rest / an issue in flight for more than a day is still the run's / the close stage of an issue in flight for 25 hours
idle_run() { # [on] → the rest run last wrote its state 25 hours ago, and so says its file; with on, its review flag is on (#911)
  python3 -c 'import json,os,sys,time; p=sys.argv[1]; t=time.time()-25*3600; s=json.load(open(p))
s["started_at"]=s["updated_at"]=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(t)); s["review"]=sys.argv[2]=="on"
json.dump(s, open(p,"w")); os.utime(p,(t,t))' "$RR/.claude/.idd/state/idd-all-rest.json" "${1:-off}"
}
rest_scenario rest-idle; idle_run; rest_stage
assert_eq "rest: the run last wrote its state 25 hours ago, with its token: merged (#911)" "merged" "$(printf '%s' "$OUT" | field status)"
rest_scenario rest-idle-review; idle_run on; rest_stage
stop_case "rest: the run last wrote its state 25 hours ago and has --review" "the rest run has --review"
rest_scenario rest-idle-other; idle_run; retoken "$OTHER"; rest_stage
stop_case "rest: the run last wrote its state 25 hours ago, with an earlier token" "another session has taken the rest run over"
# spec-example: idd-all-rest / a rest run does not merge an issue whose premise is gone
premise_row() { # score — not a `for` at the start of a line: run_parallel.py would begin a block of its own there
  rest_scenario "rest-premise-$1"; set_premise "- **Premise**: $1 — src/thing.py was looked at"; rest_stage
  if [ "$1" -le 3 ]; then assert_eq "rest: the premise of the issue scores $1: merged" "merged" "$(printf '%s' "$OUT" | field status)"
  else stop_case "rest: the premise of the issue scores $1" "may no longer hold ($1 of 6"; fi
}
premise_row 3; premise_row 4; premise_row 6
rest_scenario rest-premise-meanwhile   # the Diagnosis says 5 from the second read of the comments on: after the CI wait
cp -p "$FAKE" "$S/late-gh"
python3 - "$S/late-gh" "$S/gh/comments.json" "$S/reads" "$FAKE" <<'LATE_PY'
import sys
gh, comments, reads, fake = sys.argv[1:5]
open(gh, "w").write("#!/usr/bin/env python3\nimport json, os, sys\n"
    f"if any(a.startswith('repos/') and '/issues/7/comments' in a for a in sys.argv[1:]):\n"
    f"    n = int(open({reads!r}).read()) if os.path.exists({reads!r}) else 0\n"
    f"    open({reads!r}, 'w').write(str(n + 1))\n"
    f"    if os.environ.get('LATE') and n >= int(os.environ['LATE']):\n"
    f"        cs = json.load(open({comments!r})); cs[0]['body'] = cs[0]['body'].replace('**Premise**: 1', '**Premise**: 5'); json.dump(cs, open({comments!r}, 'w'))\n"
    f"os.execv(sys.executable, [sys.executable, {fake!r}, *sys.argv[1:]])\n")
LATE_PY
IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")" --rest-token "$RTOKEN" >/dev/null 2>&1
OUT=$(LATE=2 IDD_GH="$S/late-gh" FAKE_GH_DIR="$S/gh" python3 "$CS" run --cwd "$C" --repo $REPO --issue $N --ci-timeout 0.5 --ci-grace 0 --rest-token "$RTOKEN" 2>"$S/err"); RC=$?
stop_case "rest: the Diagnosis says the premise is gone after the CI wait" "may no longer hold (5 of 6"
rest_scenario rest-premise-none; set_premise ""; rest_stage
stop_case "rest: the Diagnosis says nothing of the premise" "does not say whether the premise"
# spectra-scenario: idd-all-rest / a pull request is never made again / what a person did before the merge
# an issue of the run itself: what was said before the run was read by it
rest_scenario rest-said-before; others_comment teammate User -3600; rest_stage; merged_case "rest: an issue the run did itself, with a comment from before the run"
took_scenario took-happy; rest_stage; merged_case "taken over: nothing against PR #9"
took_scenario took-said-before; others_comment teammate User -3600; rest_stage; stop_case "taken over: a teammate objected before the run began" "teammate commented on the issue (or edited a comment) after the Diagnosis PR #9 goes by"
took_scenario took-said-long-ago; others_comment teammate User -864000; rest_stage; merged_case "taken over: a comment from before the Diagnosis"
took_scenario took-own-remark; others_comment me User -3600; rest_stage; stop_case "taken over: this account wrote something the skills do not write" "this account commented on the issue"
took_scenario took-closed; echo '[]' > "$S/gh/prs.json"; rest_stage; stop_case "taken over: a person closed it" "that is not the one open pull request there now (none)"
took_scenario took-another; sed -i.bak 's/"number": 9/"number": 10/' "$S/gh/prs.json"; rest_stage; stop_case "taken over: another pull request from its branch" "that is not the one open pull request there now (#10)"
took_scenario took-reviewer; echo '{"requested_reviewers":[{"login":"alice"}]}' > "$S/gh/pr-rest.json"; rest_stage; stop_case "taken over: a review was asked for" "PR #9 waits for a review by alice"
took_scenario took-label; echo '{"labels":[{"name":"hold"}]}' > "$S/gh/pr-rest.json"; rest_stage; stop_case "taken over: it has a label" "PR #9 has a label (hold)"
took_scenario took-text; echo '{"body":"Refs #7\n\nA person decides."}' > "$S/gh/pr-rest.json"; rest_stage; stop_case "taken over: its text leaves it to a person" "a person decides"
took_scenario took-accounts; commits_by '"alice"' '"me"'; rest_stage; stop_case "taken over: a commit by someone else" "of PR #9 is by alice"
took_scenario took-unknown; commits_by null null; rest_stage; stop_case "taken over: a commit GitHub knows no account for" "GitHub does not say which account made commit"
codeowners_on_main() { ( cd "$S" && rm -rf up && git clone -q o/r.git up && cd up && printf '%s\n' "$1" > CODEOWNERS && git add CODEOWNERS && git commit -q -m "owners (#8)" && git push -q origin main ); }   # the file's one line
owners_agreed() { python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["codeowners_agreed"]="2026-12-01T00:00:00Z"; json.dump(s, open(p,"w"))' "$RR/.claude/.idd/state/idd-all-rest.json"; }   # a person agreed in this rest run (#982)
on_main_again() { # the branch of PR #9 takes origin's main in, and is judged again
  git -C "$C" fetch -q origin; git -C "$C" merge -q --no-edit origin/main; SHA=$(git -C "$C" rev-parse HEAD); pr_fixture "$SHA"; commits_by '"me"' '"me"'
  rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; set_premise "- **Premise**: 1 — src/thing.py still does it"
}
took_scenario took-owners; codeowners_on_main '* @alice'; git -C "$C" fetch -q origin; git -C "$C" merge -q --no-edit origin/main; SHA=$(git -C "$C" rev-parse HEAD); pr_fixture "$SHA"
rm -f "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; set_premise "- **Premise**: 1 — src/thing.py still does it"; rest_stage
stop_case "taken over: the default branch has CODEOWNERS" "PR #9 was open before this run, and a person is asked first: the default branch has CODEOWNERS"
took_scenario took-owners-elsewhere; codeowners_on_main '/docs/ @alice'; on_main_again; pr_accounts_all; rest_stage; merged_case "taken over: CODEOWNERS names no owner for a changed path"
took_scenario took-owners-agreed; codeowners_on_main '* @alice'; on_main_again; pr_accounts_all; owners_agreed; rest_stage; stop_case "taken over: a person agreed, and GitHub shows no request: the owner merges it" "PR #9 is left for the owner"
took_scenario took-asked; python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["pr_check"]={"status":"ask","reason":"the reason"}; json.dump(s, open(p,"w"))' "$C/.claude/.idd/state/idd-all-run-7.json"; rest_stage
stop_case "taken over: pr-check asked a person" "PR #9 was open before this run, and pr-check asks a person: the reason"
took_scenario took-meanwhile; printf 'echo '"'"'{"labels":[{"name":"hold"}]}'"'"' > %q\n' "$S/gh/pr-rest.json" > "$S/gh/on-checks.sh"; rest_stage
assert_true "taken over: a label set while the close stage waited for CI — it came during the wait" '[ -e "$S/gh/on-checks.sh.done" ]'
stop_case "taken over: a label set while the close stage waited for CI" "PR #9 has a label (hold)"
took_scenario took-title; echo '{"title":"[WIP] thing"}' > "$S/gh/pr-rest.json"; rest_stage; stop_case "taken over: its title says to wait" "its title says that it is not to be merged yet"
took_scenario took-bot-asks; bot_reviewed CHANGES_REQUESTED; rest_stage; stop_case "taken over: a bot asks for changes" "PR #9 has a review by rev that asks for changes"
took_scenario took-bot-said; bot_reviewed COMMENTED; rest_stage; merged_case "taken over: any other review by a bot"
rest_scenario rest-bot-asks; bot_reviewed CHANGES_REQUESTED; rest_stage; merged_case "rest: a bot asks for changes on a pull request the run opened itself"
# a commit whose CI failed is not run again without a person's word (#517), whoever recorded the failure
took_scenario took-ci-comment; ci_comment fail; echo 0 > "$S/gh/ci-gate.rc"; rest_stage; stop_case "taken over: the record on the issue says that CI failed" "failed CI before (fail"
assert_eq "taken over: the record on the issue says that CI failed: the gate does not run" "0|person" "$(gate_runs)|$(printf '%s' "$OUT" | field rerun)"
took_scenario took-ci-passed; ci_comment pass; echo 0 > "$S/gh/ci-gate.rc"; rest_stage; merged_case "taken over: the record on the issue says that CI passed"
took_scenario took-ci-platform; platform_record linux fail; platform_record macos pass; rest_stage; stop_case "taken over: it failed on linux and passed on macos after that (#919)" "failed CI before (fail"
took_scenario took-ci-root; printf '{"ci_failures":[{"sha":"%s","result":"timeout","at":"x"}]}' "$SHA" > "$RR/.claude/.idd/state/idd-all-run-7.json"; rest_stage
stop_case "taken over: a run in the working tree of the rest run saw it fail" "failed CI before (timeout"
took_scenario took-ci-again; echo 1 > "$S/gh/ci-gate.rc"; rest_stage; stop_case "taken over: CI fails now" "ended with fail"
echo READ > "$S/gh/perm"; rest_stage; stop_case "taken over: a call after that stops on something else" "permission"; rm "$S/gh/perm"
echo 0 > "$S/gh/ci-gate.rc"; rest_stage; stop_case "taken over: the close stage runs again after that" "failed CI before"
rest_stage; stop_case "taken over: and once more" "failed CI before"; assert_eq "taken over: the failed check was run once" "1" "$(gate_runs)"
took_scenario took-ci-meanwhile; ci_comment fail; cp "$S/gh/comments.json" "$S/later.json"; ci_comment_undo='import json,sys; p=sys.argv[1]; cs=json.load(open(p)); json.dump([c for c in cs if c["id"] != 80], open(p,"w"))'; python3 -c "$ci_comment_undo" "$S/gh/comments.json"
printf 'cp %q %q\n' "$S/later.json" "$S/gh/comments.json" > "$S/gh/on-checks.sh"; rest_stage; stop_case "taken over: a failure recorded on the issue while the close stage waited" "failed CI before (fail"
took_scenario took-ci-anytime; echo 4 > "$S/gh/ci-gate.rc"; rest_stage; echo 0 > "$S/gh/ci-gate.rc"; rest_stage; merged_case "taken over: a gate that could not run says nothing of the commit"
# spec-example: idd-pr-hitl-modes / a pull request that waits for a review
review_asked() { printf '%s' "$1" > "$S/gh/review-requests.json"; }   # the nodes of reviewRequests
asked() { # name nodes [reason; none: merged] — a run that names its issue (not one line that begins with pr_scenario: a block would begin there)
  pr_scenario "asked-$1"; ci_gate 0; review_asked "$2"; run_stage
  if [ -n "${3:-}" ]; then stop_case "asked for a review: $1" "$3"; else merged_case "asked for a review: $1"; fi
}
asked owner '[{"asCodeOwner":true,"requestedReviewer":{"__typename":"User","login":"alice"}}]' "PR #9 waits for a review by alice, an owner in CODEOWNERS"
asked team '[{"asCodeOwner":true,"requestedReviewer":{"__typename":"Team"}}]' "PR #9 waits for a review by a team, an owner in CODEOWNERS"
asked not-as-owner '[{"asCodeOwner":false,"requestedReviewer":{"__typename":"User","login":"alice"}}]' "PR #9 waits for a review by alice —"
asked not-named '[{"asCodeOwner":true,"requestedReviewer":null}]' "waits for a review by somebody GitHub does not name"
asked bot-owner '[{"asCodeOwner":true,"requestedReviewer":{"__typename":"Bot"}}]' ", an owner in CODEOWNERS"
asked bot '[{"asCodeOwner":false,"requestedReviewer":{"__typename":"Bot"}}]'
asked unread null "could not read whose review PR #9 waits for"
rest_scenario owned; codeowners_on_main '* @alice'; on_main_again; owners_agreed; rest_stage
stop_case "rest: a person agreed, and no request is there yet: the merge is left to the owner" "PR #9 is left for the owner"
rest_scenario owned-elsewhere; codeowners_on_main '/docs/ @alice'; on_main_again; rest_stage; merged_case "rest: no changed path has an owner"
S=; pr_scenario owned-named; codeowners_on_main '* @alice'; on_main_again; run_stage; stop_case "named: a changed path has an owner, and no request is there" "PR #9 is left for the owner"   # not at the start of the line: a block would begin there
rest_scenario asked-rest; owners_agreed; review_asked '[{"asCodeOwner":true,"requestedReviewer":{"__typename":"User","login":"alice"}}]'; rest_stage
stop_case "rest: a person agreed that owners are asked, and one was: the merge is left to a person" "PR #9 waits for a review by alice"
# spec-example: idd-all-rest / what a person's agreement about CODEOWNERS answers
rest_prc() { PRC=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" pr-check --cwd "$C" --default main --issue $N --rest-token "$RTOKEN" --title-file "$S/title.txt" --body-file "$S/body.txt" 2>/dev/null); PRC=$(printf '%s' "$PRC" | field status); }
rest_scenario agreed; codeowners_on_main '* @alice'; plain_pr; printf '%s' "$TITLE" > "$S/title.txt"; printf '%s' "$BODY" > "$S/body.txt"
rest_prc; assert_eq "rest: nobody agreed: pr-check asks" ask "$PRC"
owners_agreed; rest_prc; assert_eq "rest: a person agreed: pr-check does not ask for the owner" open "$PRC"
printf 'Refs #7, thanks @someone' > "$S/body.txt"; rest_prc; assert_eq "rest: a person agreed, and the text mentions an account: it asks" ask "$PRC"
printf 'Refs #7, closes #7' > "$S/body.txt"; rest_prc; assert_eq "rest: a person agreed, and the text closes an issue: it asks" ask "$PRC"
printf 'Refs #7' > "$S/body.txt"; codeowners_on_main '!x @alice'; rest_prc; assert_eq "rest: a person agreed, and the file cannot be judged: it asks" ask "$PRC"
rest_scenario rest-no-token; rest_stage -
stop_case "rest: without --rest-token" "no token of the rest run was given"
rest_scenario rest-other-token; retoken "$OTHER"; rest_stage
stop_case "rest: with the token of a start that was taken over since" "another session has taken the rest run over"
# #757: these scenarios put two processes in order. They wait for a state one of them writes, never for a number of
# seconds: on a busy machine Python can take longer to start than any such number, and a check then failed although
# nothing was wrong. What has to happen "while the close stage ran" is done inside the first `gh pr checks` of run (the
# CI wait): fake-gh.py runs <scenario>/gh/on-checks.sh there and answers only when it has ended, which is after the
# token check that run begins with and before the recheck right before the merge, however slow the machine is.
during_ci() { # function [argument] → that function, with RR and S, is what on-checks.sh runs inside the CI wait
  { declare -f retoken stopit hold_lock wait_for; printf 'RR=%q\nS=%q\n%s %q\n' "$RR" "$S" "$1" "${2:-}"; } > "$S/gh/on-checks.sh"
}
wait_for() { # file → 0 once it exists, 1 after 300 s: a state another process writes, looked at every 0.05 s
  local i=0
  while [ ! -e "$1" ]; do i=$((i + 1)); [ "$i" -le 6000 ] || return 1; sleep 0.05; done
}
hold_lock() { # [-] → a process that holds the lock of the rest run at RR until release_lock; returns once it holds it
  # (HOLD is its pid; with -, as on-checks.sh runs it, the process is left to itself). It writes $S/held when it has the
  # lock and removes it when it lets go. No output: fake-gh.py waits for on-checks.sh and every process it started.
  rm -f "$S/held" "$S/release"
  python3 -c 'import fcntl, os, sys, time
f = open(sys.argv[1], "a"); fcntl.flock(f, fcntl.LOCK_EX); open(sys.argv[2], "w").close()
end = time.time() + 300
while not os.path.exists(sys.argv[3]) and time.time() < end:
    time.sleep(0.05)
os.unlink(sys.argv[2])' "$RR/.claude/.idd/state/idd-all-rest.lock" "$S/held" "$S/release" < /dev/null > /dev/null 2>&1 &
  HOLD=$!
  wait_for "$S/held"
}
release_lock() { # the process of hold_lock lets go of the lock and ends
  : > "$S/release"; local i=0
  while [ -e "$S/held" ]; do i=$((i + 1)); [ "$i" -le 6000 ] || break; sleep 0.05; done
}
rest_scenario rest-taken-meanwhile; during_ci retoken "$OTHER"; rest_stage
assert_true "rest: taken over while the close stage waited — the take-over came during the CI wait" '[ -e "$S/gh/on-checks.sh.done" ]'
stop_case "rest: taken over while the close stage waited" "another session has taken the rest run over"
assert_grep "rest: taken over while the close stage waited — the reason says it was while it ran" "while the close stage ran" "$(printf '%s' "$OUT" | field reason)"
rest_scenario rest-lock-held; hold_lock
IDD_REST_LOCK_WAIT=1 rest_stage; release_lock
stop_case "rest: the lock of the rest run held longer than the wait" "the lock of the rest run is held"
stopit() { python3 -c 'import json,sys,time; p=sys.argv[1]; s=json.load(open(p)); s["stop"]={"reason": "x", "at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}; json.dump(s, open(p,"w"))' "$RR/.claude/.idd/state/idd-all-rest.json"; }
rest_scenario rest-stopped; stopit; rest_stage
stop_case "rest: after the session that holds the token called stop" "the rest run was stopped (rest-queue.py stop): it merges nothing more and pushes nothing more"
rest_scenario rest-stopped-meanwhile; during_ci stopit; rest_stage
assert_true "rest: stopped while the close stage waited for CI — the stop came during the CI wait" '[ -e "$S/gh/on-checks.sh.done" ]'
stop_case "rest: stopped while the close stage waited for CI" "the rest run was stopped (rest-queue.py stop) while the close stage ran"
assert_eq "rest: stopped while the close stage waited for CI — nothing was merged" "0" "$(calls_with 'pr merge')"
rest_scenario rest-lock-at-recheck   # the lock is free when run starts and held from the CI wait on: only the recheck meets it
during_ci hold_lock -; IDD_REST_LOCK_WAIT=1 rest_stage; release_lock
assert_true "rest: the lock held only from the CI wait on — it was taken during the CI wait" '[ -e "$S/gh/on-checks.sh.done" ]'
stop_case "rest: the lock held only from the CI wait on — the recheck before the merge does not get it" "so its token cannot be checked again before the merge"
assert_eq "rest: and nothing was merged" "0" "$(calls_with 'pr merge')"
# the wait for that lock can be long: the setting of the repository is read after it (#460)
setting_at_recheck() { # → $S/stage.py, the close stage for which the setting reaches origin when the lock of the rest run is taken for the last look at the token
  { printf 'S=%q\n' "$S"; declare -f merge_setting; echo "merge_setting '{\"auto_merge\": false}'"; } > "$S/hook.sh"
  python3 - "$CS" "$S" <<'HOOK_PY'
import os, sys
cs, s = sys.argv[1:3]
open(os.path.join(s, "stage.py"), "w").write(f"""import os, runpy, subprocess, sys
sys.path.insert(0, os.path.join(os.path.dirname({cs!r}), "lib"))
import reststate
real = reststate.lock
def lock(*a, **k):
    fd = real(*a, **k)
    if os.path.exists({s!r} + "/calls-done"):
        return fd
    import traceback
    if any(f.name == "rest_recheck" for f in traceback.extract_stack()):
        open({s!r} + "/calls-done", "w").close()
        subprocess.run(["bash", {s!r} + "/hook.sh"], check=True, capture_output=True)
    return fd
reststate.lock = lock
sys.argv[0] = {cs!r}
runpy.run_path({cs!r}, run_name="__main__")
""")
HOOK_PY
}
# for this one call: a CS that stayed would take the scenarios after it out of sight of the watcher of ../spawn-audit
rest_scenario setting-after-lock; setting_at_recheck; CS="$S/stage.py" rest_stage
stop_case "rest: the setting came while the stage waited for the lock of the rest run" "repository setting — auto_merge is false"
# spec-example: idd-all-rest / the close stage writes under the lock of the run
hold() { hold_lock; }
# the run and the result of #7 in the directory of the scenario that runs now (C changes with each scenario)
rec() { printf '%s' "$C/.claude/.idd/state/idd-all-run-7.json"; }
res() { printf '%s' "$C/.claude/.idd/state/idd-all-result-7.json"; }
init7() { python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch idd/7-x --default main --review no --in-chain no --stop none --merged-branch delete --rest-root "$RR" --rest-token "$RTOKEN" > /dev/null 2> "$S/err"; }
rest_scenario rest-lock-init; rm -f "$(rec)"; hold
IDD_REST_LOCK_WAIT=1 init7; rc=$?; release_lock
assert_exit "rest: init while another command holds the lock: exit 4" 4 "$rc"
assert_true "rest: and no run of #7 is there" '[ ! -e "$(rec)" ]'
rest_scenario rest-lock-reset; printf '{"status": "earlier"}' > "$(res)"; hold
IDD_REST_LOCK_WAIT=1 python3 "$CS" reset --cwd "$C" --issue $N --rest-token "$RTOKEN" 2> "$S/err"; rc=$?; release_lock
assert_exit "rest: reset while another command holds the lock: exit 4" 4 "$rc"
assert_true "rest: and the run and the result of #7 are as they were" '[ -f "$(rec)" ] && [ "$(cat "$(res)")" = "{\"status\": \"earlier\"}" ]'
rest_scenario rest-lock-run; printf '{"status": "earlier"}' > "$(res)"; hold
IDD_REST_LOCK_WAIT=1 rest_stage; release_lock
assert_exit "rest: run while another command holds the lock: exit 3" 3 "$RC"
assert_eq "rest: and the result of the earlier close stage is as it was" '{"status": "earlier"}' "$(cat "$(res)")"
# init pauses where IDD_REST_SLEEP_LOCKED puts it, holding the lock; sleep-gate/sitecustomize.py turns that pause into a
# wait for $S/go, after writing $S/paused. The take-over then asks for the lock while init is known to hold it.
ok_seen() { # → how many OK lines of close-stage.py the watcher's log has; "unreadable" when grep says neither 0 nor 1
  local n rc
  if n=$(grep -c '^OK close-stage.py' "$IDD_SPAWN_AUDIT" 2> /dev/null); then rc=0; else rc=$?; fi
  if [ "$rc" -le 1 ]; then printf '%s' "$n"; else printf 'unreadable'; fi
}
end_init() { # pid → INIT_RC: the exit code of init, which ends within 300 s or is stopped (TERM, then KILL, with what it
  # started); INIT_LATE says why it was stopped. Every wait here has a limit.
  local i=0
  INIT_LATE=
  while kill -0 "$1" 2> /dev/null && [ "$i" -lt 6000 ]; do i=$((i + 1)); sleep 0.05; done
  if kill -0 "$1" 2> /dev/null; then
    INIT_LATE="init did not end within 300 s"
    pkill -TERM -P "$1" 2> /dev/null; kill -TERM "$1" 2> /dev/null
    i=0; while kill -0 "$1" 2> /dev/null && [ "$i" -lt 100 ]; do i=$((i + 1)); sleep 0.05; done
    pkill -KILL -P "$1" 2> /dev/null; kill -KILL "$1" 2> /dev/null
  fi
  wait "$1" 2> /dev/null; INIT_RC=$?
}
rest_scenario rest-lock-takeover; rm -f "$(rec)"
OK_BEFORE=$(ok_seen)
# init itself is the background process (no subshell around it), so that $P is the process that holds the lock
PYTHONPATH="$HERE/sleep-gate:$PYTHONPATH" IDD_TEST_SLEEP_GATE="3:$S/paused:$S/go" IDD_REST_SLEEP_LOCKED=3 \
  python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path PR --requested-path PR --interaction unattended --branch idd/7-x \
  --default main --review no --in-chain no --stop none --merged-branch delete --rest-root "$RR" --rest-token "$RTOKEN" \
  > /dev/null 2> "$S/err" & P=$!
# Every wait below has a limit and a way to fail: a signal that never comes is a failing check, not a hung suite.
if wait_for "$S/paused"; then
  python3 - "$RR/.claude/.idd/state/idd-all-rest.lock" "$S/waited" "$(rec)" "$S/go" <<'TAKE_PY'
import errno, fcntl, os, sys, time
lock, out, record, go = sys.argv[1:5]
f = open(lock, "a")
def take():   # True once the lock is ours, False while another process holds it
    try:
        fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return True
    except OSError as exc:
        if exc.errno not in (errno.EWOULDBLOCK, errno.EAGAIN):
            raise
        return False
if take():   # init is paused inside the lock: the lock must be held now
    open(out, "w").write("the lock was free while init was paused inside it"); sys.exit()
open(go, "w").close()   # init goes on, and what start --take-over does first waits for it (at most 300 s)
end = time.monotonic() + 300
while not take():
    if time.monotonic() > end:
        open(out, "w").write("the lock was not free 300 s after init was let go"); sys.exit()
    time.sleep(0.05)
open(out, "w").write("held, then got it with the run written" if os.path.exists(record) else "got it before the run was written")
TAKE_PY
else
  echo "init did not reach its pause inside the lock within 300 s" > "$S/waited"
fi
: > "$S/go"   # whatever happened above, a paused init is let go
end_init "$P"
assert_eq "rest: a take-over that starts while init holds the lock — init ends within its limit" "" "$INIT_LATE"
assert_eq "rest: a take-over that starts while init holds the lock — init exits 0" "0" "$INIT_RC"
assert_true "rest: and writes the run of #7" '[ -f "$(rec)" ]'
assert_eq "rest: and a command that takes the lock meanwhile (as start --take-over does first) waits until init is done" "held, then got it with the run written" "$(cat "$S/waited" 2>/dev/null)"
OK_AFTER=$(ok_seen)
assert_true "rest: the gated init was still watched (the sleep gate keeps the watcher of spawn-audit on)" \
  '[ "$OK_BEFORE" != unreadable ] && [ "$OK_AFTER" != unreadable ] && [ "$OK_AFTER" -gt "$OK_BEFORE" ]'

# review of fix round 12: a session that was taken over writes nothing for its issue after the run recorded it
recorded_by_other() { python3 -c 'import hashlib,json,sys,time; p=sys.argv[1]; s=json.load(open(p)); a=s["attempts"][0]; a["outcome"]="stopped"; a["reason"]="x"; a["recorded_at"]=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()); a["left"]="left"; s["token_digest"]=hashlib.sha256(sys.argv[2].encode()).hexdigest(); json.dump(s, open(p,"w"))' "$RR/.claude/.idd/state/idd-all-rest.json" "$OTHER"; }
rest_scenario rest-recorded-since; printf '{"status": "earlier"}' > "$(res)"; recorded_by_other; rest_stage
assert_exit "rest: after the session that holds the run recorded #7, run with the earlier token: exit 3" 3 "$RC"
assert_grep "rest: and says another session has the run" "another session has taken the rest run over" "$(printf '%s' "$OUT" | field reason)"
assert_eq "rest: and the result there is as it was" '{"status": "earlier"}' "$(cat "$(res)")"
python3 "$CS" reset --cwd "$C" --issue $N --rest-token "$RTOKEN" 2> "$S/err"; rc=$?
assert_exit "rest: reset with the earlier token after the run recorded #7: exit 4" 4 "$rc"
assert_true "rest: and the run and the result of #7 are there" '[ -f "$(rec)" ] && [ -f "$(res)" ]'
# #478 with #595: gate and next write the run of a rest issue only with the token of the run
rest_scenario rest-gate-token
IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")" \
  --rest-token "$OTHER" > "$S/gate.out" 2>&1; rc=$?
assert_exit "rest: gate with a token that is not the run's is unparseable" 2 "$rc"
assert_grep "rest: and says the round was not recorded" "could not be written" "$(cat "$S/gate.out")"
assert_eq "rest: and the round record of #7 is empty" "0" "$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1])).get("rounds") or []))' "$(rec)")"
rest_stage
assert_eq "rest: with the token, the gate records the round and the issue is merged" "merged" "$(printf '%s' "$OUT" | field status)"
# spec-example: idd-all-rest / gate records a round of a rest issue only with the token of the run
# (the answer file of #623, for the same rule)
rest_scenario rest-gate-answer; GA="$C/.claude/.idd/state/idd-all-gate-7.json"; printf '{"old": true}\n' > "$GA"
IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")" \
  --write-answer yes --rest-token "$OTHER" > /dev/null 2>&1
assert_eq "rest: gate --write-answer with a token that is not the run's leaves the previous answer file as it was" '{"old": true}' "$(cat "$GA")"
IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" gate --cwd "$C" --repo $REPO --issue $N --sha "$SHA" --base "$(base_of "$SHA")" \
  --write-answer yes --rest-token "$RTOKEN" > /dev/null 2>&1
assert_eq "rest: with the token of the run it writes its answer" "clean" "$(field status < "$GA")"

# ── the direct-commit path of a rest run (#583) ──
# spec-example: idd-all-rest / the push of an issue of a rest run on the direct-commit path
on_main() { git -C "$S/o/r.git" rev-parse main; }                     # the commit origin's default branch is at
rfield() { field "$1" < "$C/.claude/.idd/state/idd-all-result-7.json"; }
during_gate() { during_ci "$@"; mv "$S/gh/on-checks.sh" "$S/gh/on-ci-gate.sh"; }   # as during_ci, inside the local CI gate: the direct-commit path asks for no checks
not_pushed_case() { # name reason → stopped with that reason, and origin's main is where it was (WAS)
  stop_case "$1" "$2"; assert_eq "$1: nothing was pushed" "$WAS" "$(on_main)"
  assert_eq "$1: the commit is still in its directory, on main" "main $SHA" "$(git -C "$C" branch --show-current) $(git -C "$C" rev-parse HEAD)"
}
rest_scenario rd-happy direct-commit
mkdir -p "$S/o/r.git/hooks"
cat > "$S/o/r.git/hooks/pre-receive" <<HOOK
#!/bin/sh
# while the push runs: the first thing a start --take-over does is ask for this lock
python3 -c 'import fcntl, sys
try:
    fcntl.flock(open(sys.argv[1], "a"), fcntl.LOCK_EX | fcntl.LOCK_NB); print("free")
except OSError:
    print("held")' "$RR/.claude/.idd/state/idd-all-rest.lock" > "$S/lock-during-push"
HOOK
/bin/chmod u+x "$S/o/r.git/hooks/pre-receive"
git -C "$C" tag -a -m t extra; git -C "$C" config push.followTags true
rest_stage
assert_eq "rest, direct: with the token of the run, the verified commit is pushed" "pushed $SHA" "$(printf '%s' "$OUT" | field status) $(on_main)"
assert_eq "rest, direct: the lock of the run is held while git pushes: a take-over cannot come between the check of the token and the push" "held" "$(cat "$S/lock-during-push" 2> /dev/null)"
assert_true "rest, direct: and it is free afterwards" 'python3 -c "import fcntl, sys; fcntl.flock(open(sys.argv[1]), fcntl.LOCK_EX | fcntl.LOCK_NB)" "$RR/.claude/.idd/state/idd-all-rest.lock"'
assert_eq "rest, direct: no tag went with it, whatever push.followTags says" "" "$(git -C "$S/o/r.git" tag)"
assert_eq "rest, direct: no pull request was asked for or merged" "0" "$(calls_with '^."pr", ')"
rest_scenario rd-taken-meanwhile direct-commit; WAS=$(on_main); during_gate retoken "$OTHER"; rest_stage
assert_true "rest, direct: taken over while the checks ran — the take-over came during the CI gate" '[ -e "$S/gh/on-ci-gate.sh.done" ]'
not_pushed_case "rest, direct: taken over while the checks ran" "another session has taken the rest run over"
assert_grep "rest, direct: taken over while the checks ran — the reason says that nothing is pushed" "found while the close stage ran: not pushing" "$(printf '%s' "$OUT" | field reason)"
rest_scenario rd-other-token direct-commit; WAS=$(on_main); retoken "$OTHER"; rest_stage
not_pushed_case "rest, direct: with the token of a start that was taken over since" "another session has taken the rest run over"
rest_scenario rd-no-token direct-commit; WAS=$(on_main); rest_stage -
not_pushed_case "rest, direct: without --rest-token" "no token of the rest run was given"
rest_scenario rd-stopped-meanwhile direct-commit; WAS=$(on_main); during_gate stopit; rest_stage
not_pushed_case "rest, direct: stopped while the checks ran" "the rest run was stopped (rest-queue.py stop) while the close stage ran — not pushing"
rest_scenario rd-premise-meanwhile direct-commit; WAS=$(on_main)   # the Diagnosis is changed while the CI gate runs
{ declare -f set_premise; printf 'S=%q\nset_premise %q\n' "$S" "- **Premise**: 5 — gone"; } > "$S/gh/on-ci-gate.sh"; rest_stage
not_pushed_case "rest, direct: the Diagnosis says the premise is gone while the checks ran" "may no longer hold (5 of 6"
rest_scenario rd-lock direct-commit; WAS=$(on_main); during_gate hold_lock -; IDD_REST_LOCK_WAIT=1 rest_stage; release_lock
not_pushed_case "rest, direct: the lock held from the CI gate on" "so its token cannot be checked again before the push"
rest_scenario rd-origin-moved direct-commit   # the issue before this one was pushed after this directory was cloned
git clone -q "$S/o/r.git" "$S/other" 2> /dev/null; echo o > "$S/other/o.txt"; git -C "$S/other" add o.txt; git -C "$S/other" commit -q -m "other (#5)"; git -C "$S/other" push -q origin main 2> /dev/null
WAS=$(on_main); rest_stage
not_pushed_case "rest, direct: origin has a commit the directory does not" "origin/main has commits this clone does not — not pushing (no automatic rebase)"
rest_scenario rd-foreign direct-commit; WAS=$(on_main); work_commit "left by another issue (#5)"   # a commit of an issue that stopped
rm "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; set_premise "- **Premise**: 1 — x"; rest_stage
not_pushed_case "rest, direct: a commit of another issue on the branch" "do not reference #7 — they are not this run's, not pushing"

# spec-example: idd-all-rest / the close stage finds the push it already made
rest_scenario rd-again direct-commit; rest_stage; FIRST=$(rfield done_at); rest_stage
assert_eq "rest, direct: run again after a push: pushed, from the result" "pushed 0" "$(printf '%s' "$OUT" | field status) $RC"
assert_eq "rest, direct: run again after a push: the time of the push is the first one" "$FIRST" "$(printf '%s' "$OUT" | field done_at)"
interrupted() { # → #7 pushed, and its result as the close stage had written it by the time origin was asked to take the commit:
  # what a stage that was ended during the push leaves. PRE says what that record was.
  mkdir -p "$S/o/r.git/hooks"
  printf '#!/bin/sh\ncp "%s" "%s"\n' "$C/.claude/.idd/state/idd-all-result-7.json" "$S/pre-push.json" > "$S/o/r.git/hooks/pre-receive"
  /bin/chmod u+x "$S/o/r.git/hooks/pre-receive"
  rest_stage; rm "$S/o/r.git/hooks/pre-receive"
  PRE="$(field status < "$S/pre-push.json" 2>/dev/null) $(field push_attempted < "$S/pre-push.json" 2>/dev/null) $(field push_to < "$S/pre-push.json" 2>/dev/null)"
  cp "$S/pre-push.json" "$C/.claude/.idd/state/idd-all-result-7.json"
}
rest_scenario rd-interrupted direct-commit; interrupted
assert_eq "rest, direct: before origin is asked, the result says that a push of this commit was started" "stopped True $SHA" "$PRE"
assert_eq "rest, direct: and holds what the result of a push reports" "1 main" "$(field count < "$S/pre-push.json") $(field default < "$S/pre-push.json")"
retoken "$OTHER"; rest_stage "$OTHER"
assert_eq "rest, direct: a push that landed before the stage was ended: the session that took the run over finds it" "pushed 0 True" "$(printf '%s' "$OUT" | field status) $RC $(printf '%s' "$OUT" | field found_after_interruption)"
assert_eq "rest, direct: and the result says pushed, with the time the close is confirmed against" "pushed yes" "$(rfield status) $([ "$(rfield done_at)" != "<missing>" ] && echo yes)"
rest_scenario rd-interrupted-before direct-commit; WAS=$(on_main); interrupted; git -C "$S/o/r.git" update-ref refs/heads/main "$WAS"; rest_stage
assert_eq "rest, direct: a push that did not land is made now" "pushed $SHA <missing>" "$(printf '%s' "$OUT" | field status) $(on_main) $(printf '%s' "$OUT" | field found_after_interruption)"
rest_scenario rd-interrupted-unread direct-commit; interrupted; mv "$S/o/r.git" "$S/o/gone.git"; rest_stage
assert_eq "rest, direct: a push that cannot be looked at now: stopped, and it may have landed" "stopped 3 True" "$(printf '%s' "$OUT" | field status) $RC $(printf '%s' "$OUT" | field push_attempted)"
assert_eq "rest, direct: and the result is kept" "interrupted after the push started" "$(rfield reason | cut -c1-34)"
rest_scenario rd-interrupted-tag direct-commit; WAS=$(on_main); interrupted; git -C "$S/o/r.git" update-ref refs/heads/main "$WAS"
git -C "$C" tag origin/main "$SHA"; git -C "$S/o/r.git" tag main "$SHA"; rest_stage   # tags called like the branch, at the commit
assert_eq "rest, direct: a tag called like the default branch is not taken for it: the push that did not land is made now" "pushed $SHA <missing>" "$(printf '%s' "$OUT" | field status) $(on_main) $(printf '%s' "$OUT" | field found_after_interruption)"
rest_scenario rd-interrupted-unrelated direct-commit; interrupted   # origin's main was replaced by a history that shares nothing with this one
git_fixture_init "$S/new" -b main; echo n > "$S/new/n.txt"; git -C "$S/new" add n.txt; git -C "$S/new" commit -q -m new; git -C "$S/new" push -q -f "$S/o/r.git" main 2> /dev/null; WAS=$(on_main); rest_stage
not_pushed_case "rest, direct: a history without a common commit does not hold the push" "origin/main has commits this clone does not"
assert_eq "rest, direct: and the outcome of the push is not left open" "<missing>" "$(printf '%s' "$OUT" | field push_attempted)"

# spec-example: idd-all-rest / a push that fails is looked up on origin
failing_push() { # after → GITW, a git whose push does its work, then runs `after`, and exits 1 as when the connection ends
  cp -p "$FAKE" "$S/git"; GITW="$S/git"   # a copy keeps the mode of an executable file
  printf '#!/bin/bash\n"%s" "$@"; rc=$?\ncase " $* " in *" push "*) %s; echo "fatal: the remote end hung up unexpectedly" >&2; exit 1 ;; esac\nexit $rc\n' "$(command -v git)" "$1" > "$GITW"
}
rest_scenario rd-push-dropped direct-commit; failing_push :; IDD_GIT="$GITW" rest_stage
assert_eq "rest, direct: git push fails after origin took the commit: pushed" "pushed 0 $SHA" "$(printf '%s' "$OUT" | field status) $RC $(on_main)"
rest_scenario rd-push-refused direct-commit; WAS=$(on_main); mkdir -p "$S/o/r.git/hooks"; printf '#!/bin/sh\nexit 1\n' > "$S/o/r.git/hooks/pre-receive"; /bin/chmod u+x "$S/o/r.git/hooks/pre-receive"; rest_stage
not_pushed_case "rest, direct: origin refuses the push" "push rejected"
assert_eq "rest, direct: and that is recorded as a refusal" "refused" "$(printf '%s' "$OUT" | field push_attempted)"
rest_scenario rd-push-unknown direct-commit; failing_push "mv '$S/o/r.git' '$S/o/gone.git'"; IDD_GIT="$GITW" rest_stage
assert_eq "rest, direct: git push fails and origin cannot be read: stopped, and not recorded as a refusal" "stopped 3 True" "$(printf '%s' "$OUT" | field status) $RC $(printf '%s' "$OUT" | field push_attempted)"
assert_grep "rest, direct: and the reason says that it is not known" "it is not known whether it landed" "$(printf '%s' "$OUT" | field reason)"
rest_stage; assert_eq "rest, direct: run once more while origin is away: still open" "stopped 3 True" "$(printf '%s' "$OUT" | field status) $RC $(printf '%s' "$OUT" | field push_attempted)"
python3 "$CS" reset --cwd "$C" --issue $N --rest-token "$RTOKEN" --finish yes 2> "$S/err"; assert_exit "rest, direct: the clean-up exits 0" 0 "$?"
assert_true "rest, direct: and keeps the run and the result of a push that is not settled" '[ -f "$(rec)" ] && [ -f "$(res)" ]'
rm "$RR/.claude/.idd/state/idd-all-rest.json"   # the rest run ended with its report
python3 "$CS" init --questions "$QL" --cwd "$C" --repo $REPO --issue $N --path direct-commit --requested-path direct-commit --interaction attended --branch main --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none > /dev/null 2> "$S/err"
assert_exit "rest, direct: a new run in that directory is not recorded over it (exit 3)" 3 "$?"
assert_output_grep "rest, direct: and says what settles it" "run close-stage.py run here" "$S/err"
mv "$S/o/gone.git" "$S/o/r.git"; rest_stage -
assert_eq "rest, direct: once origin is back, run without a token finds the push" "pushed 0 True" "$(printf '%s' "$OUT" | field status) $RC $(printf '%s' "$OUT" | field found_after_interruption)"

echo "close-stage: a merge this run already made (#478)"
# spec-example: idd-all-rest / the close stage finds the merge it already made
earlier_result() { python3 -c 'import json,sys; path,kind,sha=sys.argv[1:4]; rid=json.load(open(sys.argv[4]))["run_id"]; base={"pr":9,"pr_url":"https://example.test/pr/9","verified_sha":sha,"interaction":"unattended","run_id":rid,"repo":"o/r","issue":7}; m=dict(base,status="merged",merge_sha="b"*40,merged_at="2026-12-07T00:00:00Z",done_at="2026-12-07T00:00:01Z"); r={"merged":m,"other-run":dict(m,run_id="0"*16),"attempted":dict(base,status="stopped",merge_attempted=True,reason="interrupted after the merge call started")}[kind]; json.dump(r,open(path,"w"))' "$C/.claude/.idd/state/idd-all-result-7.json" "$1" "$SHA" "$C/.claude/.idd/state/idd-all-run-7.json"; }
pr_scenario earlier-merged; earlier_result merged; cp "$C/.claude/.idd/state/idd-all-result-7.json" "$S/result-before.json"; run_stage
assert_exit "an earlier merge of this run: run exits 0" 0 "$RC"
assert_eq "an earlier merge of this run: answers merged with the merge it recorded" "merged|bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb" "$(printf '%s' "$OUT" | field status)|$(printf '%s' "$OUT" | field merge_sha)"
assert_eq "an earlier merge of this run: asks GitHub to merge nothing" "0" "$(merged_calls)"
assert_true "an earlier merge of this run: the result is as it was" 'cmp -s "$S/result-before.json" "$C/.claude/.idd/state/idd-all-result-7.json"'
pr_scenario earlier-attempted-merged; earlier_result attempted
printf '{"state": "MERGED", "mergeCommit": {"oid": "%s"}, "mergedAt": "2026-12-07T00:00:00Z", "headRefOid": "%s"}' "$(printf 'c%.0s' $(seq 1 40))" "$SHA" > "$S/gh/earlier-pr.json"
run_stage
assert_exit "a merge started by this run and interrupted, merged at the verified commit: run exits 0" 0 "$RC"
assert_eq "a merge started by this run and interrupted: answers merged with GitHub's merge commit" "merged|cccccccccccccccccccccccccccccccccccccccc" "$(printf '%s' "$OUT" | field status)|$(printf '%s' "$OUT" | field merge_sha)"
assert_eq "a merge started by this run and interrupted: asks GitHub to merge nothing" "0" "$(merged_calls)"
assert_eq "a merge started by this run and interrupted: the result says merged, with when it was merged" "merged|2026-12-07T00:00:00Z" "$(field status < "$C/.claude/.idd/state/idd-all-result-7.json")|$(field merged_at < "$C/.claude/.idd/state/idd-all-result-7.json")"
pr_scenario earlier-attempted-open; earlier_result attempted
printf '{"state": "OPEN", "mergeCommit": null, "mergedAt": null, "headRefOid": "%s"}' "$SHA" > "$S/gh/earlier-pr.json"
run_stage
assert_eq "a merge started by this run that did not happen (the PR is open): goes through its checks and merges" "merged|1" "$(printf '%s' "$OUT" | field status)|$(merged_calls)"
pr_scenario earlier-other-run; earlier_result other-run; run_stage
assert_eq "a merged result of another run: not answered from (the run merges anew, with its own merge commit)" "1|aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" "$(merged_calls)|$(printf '%s' "$OUT" | field merge_sha)"
pr_scenario earlier-unreadable; earlier_result attempted; echo 1 > "$S/gh/earlier-pr.rc"; cp "$C/.claude/.idd/state/idd-all-result-7.json" "$S/result-before.json"; run_stage
unconfirmed_case "a merge started by this run, the PR unreadable now" "it may be merged"
assert_true "a merge started by this run, the PR unreadable now: the result is as it was" 'cmp -s "$S/result-before.json" "$C/.claude/.idd/state/idd-all-result-7.json"'
pr_scenario earlier-full; report_corrections; printf 'cp "%s" "%s"\n' "$C/.claude/.idd/state/idd-all-result-7.json" "$S/during.json" > "$S/gh/on-merge.sh"; run_stage
FIRST_URL=$(printf '%s' "$OUT" | field verify_url)
rm -f "$S/gh/on-merge.sh"; cp "$S/during.json" "$C/.claude/.idd/state/idd-all-result-7.json"
printf '{"state": "MERGED", "mergeCommit": {"oid": "%s"}, "mergedAt": "2026-12-07T00:00:00Z", "headRefOid": "%s"}' "$(printf 'c%.0s' $(seq 1 40))" "$SHA" > "$S/gh/earlier-pr.json"
run_stage
assert_exit "a merge found after an interruption: run exits 0" 0 "$RC"
assert_true "a merge found after an interruption: the first run named a verify report" '[ -n "$FIRST_URL" ] && [ "$FIRST_URL" != "None" ]'
assert_eq "a merge found after an interruption: answers merged with the verify report and the proposed correction of the result written before the merge" "merged|$FIRST_URL|1|1" "$(printf '%s' "$OUT" | field status)|$(printf '%s' "$OUT" | field verify_url)|$(printf '%s' "$OUT" | field proposed_corrections)|$(merged_calls)"
pr_scenario earlier-no-merge-commit; earlier_result attempted
printf '{"state": "MERGED", "mergeCommit": null, "mergedAt": "2026-12-07T00:00:00Z", "headRefOid": "%s"}' "$SHA" > "$S/gh/earlier-pr.json"
cp "$C/.claude/.idd/state/idd-all-result-7.json" "$S/result-before.json"; run_stage
unconfirmed_case "a merge started by this run, merged at the verified commit without a merge commit yet" "no merge commit yet"
assert_eq "a merge without a merge commit yet: asks GitHub to merge nothing" "0" "$(merged_calls)"
assert_true "a merge without a merge commit yet: the result is as it was" 'cmp -s "$S/result-before.json" "$C/.claude/.idd/state/idd-all-result-7.json"'
pr_scenario earlier-second-read; earlier_result attempted
printf '{"state": "MERGED", "mergeCommit": null, "mergedAt": "2026-12-07T00:00:00Z", "headRefOid": "%s"}' "$SHA" > "$S/gh/earlier-pr-1.json"
printf '{"state": "MERGED", "mergeCommit": {"oid": "%s"}, "mergedAt": "2026-12-07T00:00:00Z", "headRefOid": "%s"}' "$(printf 'd%.0s' $(seq 1 40))" "$SHA" > "$S/gh/earlier-pr-2.json"
run_stage
assert_eq "a merge whose merge commit GitHub gives at the second read: answers merged with it and asks GitHub to merge nothing" "0|merged|dddddddddddddddddddddddddddddddddddddddd|0" "$RC|$(printf '%s' "$OUT" | field status)|$(printf '%s' "$OUT" | field merge_sha)|$(merged_calls)"
pr_scenario earlier-other-pending; python3 -c 'import json,sys; json.dump({"status":"merge-unconfirmed","merge_attempted":True,"pr":9,"pr_url":"https://example.test/pr/9","verified_sha":sys.argv[2],"run_id":"0"*16,"interaction":"unattended","repo":"o/r","issue":7},open(sys.argv[1],"w"))' "$C/.claude/.idd/state/idd-all-result-7.json" "$SHA"
printf '{"state": "MERGED", "mergeCommit": {"oid": "%s"}, "mergedAt": "2026-12-07T00:00:00Z", "headRefOid": "%s"}' "$(printf 'e%.0s' $(seq 1 40))" "$SHA" > "$S/gh/earlier-pr.json"
run_stage
assert_eq "merge-unconfirmed of another run, merged at its commit: answers merged, closes true, merges nothing" "0|merged|True|0" "$RC|$(printf '%s' "$OUT" | field status)|$(printf '%s' "$OUT" | field closes)|$(merged_calls)"
pr_scenario earlier-other-pending-open; python3 -c 'import json,sys; json.dump({"status":"merge-unconfirmed","merge_attempted":True,"pr":9,"verified_sha":sys.argv[2],"run_id":"0"*16,"repo":"o/r","issue":7},open(sys.argv[1],"w"))' "$C/.claude/.idd/state/idd-all-result-7.json" "$SHA"
printf '{"state": "OPEN", "mergeCommit": null, "mergedAt": null, "headRefOid": "%s"}' "$SHA" > "$S/gh/earlier-pr.json"
run_stage
assert_eq "merge-unconfirmed of another run, the PR open: goes through its checks and merges" "merged|1" "$(printf '%s' "$OUT" | field status)|$(merged_calls)"
pr_scenario earlier-answered-none; earlier_result merged; run_stage
assert_eq "merged by this run, answered to no token: answers merged, closes true" "merged|True" "$(printf '%s' "$OUT" | field status)|$(printf '%s' "$OUT" | field closes)"
pr_scenario earlier-other-repo; earlier_result merged
OUT=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" run --cwd "$C" --repo x/y --issue $N --ci-timeout 0.5 --ci-grace 0 2> "$S/err"); RC=$?
assert_eq "merged by this run, run given another --repo: does not answer merged from it" "3|stopped" "$RC|$(printf '%s' "$OUT" | field status)"
assert_eq "merged by this run, run given another --repo: and the result says merged as before" "merged" "$(field status < "$C/.claude/.idd/state/idd-all-result-7.json")"
# spec-example: idd-all-rest / a result that may record a merge is kept
pr_scenario kept-reset; printf '{"status": "merge-unconfirmed", "merge_attempted": true, "pr": 9}\n' > "$C/.claude/.idd/state/idd-all-result-7.json"; cp "$C/.claude/.idd/state/idd-all-result-7.json" "$S/res-before.json"
python3 "$CS" reset --cwd "$C" --issue $N > /dev/null 2>&1
require "a result that may record a merge: reset keeps it" cmp -s "$S/res-before.json" "$C/.claude/.idd/state/idd-all-result-7.json"
assert_true "a result that may record a merge: and the run of the issue" '[ -f "$C/.claude/.idd/state/idd-all-run-7.json" ]'
pr_scenario kept-init; printf '{"status": "merge-unconfirmed", "merge_attempted": true, "pr": 9}\n' > "$C/.claude/.idd/state/idd-all-result-7.json"; cp "$C/.claude/.idd/state/idd-all-result-7.json" "$S/res-before.json"
cp "$C/.claude/.idd/state/idd-all-run-7.json" "$S/run-before.json"
init_state PR 2> "$S/init.err"
assert_exit "a result that may record a merge: init writes no run state and exits 3 (r17 #2)" 3 "$?"
require "a result that may record a merge: init keeps it" cmp -s "$S/res-before.json" "$C/.claude/.idd/state/idd-all-result-7.json"
assert_true "a result that may record a merge: and the run it goes with is as it was" 'cmp -s "$S/run-before.json" "$C/.claude/.idd/state/idd-all-run-7.json"'
assert_grep "a result that may record a merge: init says to settle it first" "settle it first: run close-stage.py settle-merge here" "$(cat "$S/init.err")"
settle_case() { # → the exit code|the status|closes
  local out rc; out=$(IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" settle-merge --cwd "$C" --repo o/r --issue $N "$@" 2> "$S/err"); rc=$?
  printf '%s|%s|%s' "$rc" "$(printf '%s' "$out" | field status)" "$(printf '%s' "$out" | field closes)"
  [ "$(calls_with '"pr", "merge"')" = 0 ] || printf '|A MERGE WAS ASKED FOR'   # no row of the Example merges anything
}
pending_result() { python3 -c 'import json,sys; json.dump({"status":"merge-unconfirmed","merge_attempted":True,"pr":9,"verified_sha":sys.argv[2],"run_id":"0"*16,"repo":"o/r","issue":7},open(sys.argv[1],"w"))' "$C/.claude/.idd/state/idd-all-result-7.json" "$SHA"; }
left_of_7() { ls "$C/.claude/.idd/state" | grep -E '^idd-all-(run|result)-7.json$' | tr '\n' ' '; }
# spec-example: idd-all-rest / an earlier close stage is settled without a merge
pr_scenario settle-open; pending_result
assert_eq "settle-merge: the pull request is open: not-merged" "0|not-merged|<missing>" "$(settle_case)"
assert_eq "settle-merge: and the result and the run it goes with are removed" "" "$(left_of_7)"
assert_true "settle-merge: and nothing was merged" '! grep -q "\"merge\"" "$S/gh/calls.log"'
init_state PR > /dev/null 2>&1; assert_exit "settle-merge: init then records the run of this call" 0 "$?"
merged_earlier() { printf '{"state":"MERGED","mergeCommit":{"oid":"%s"},"mergedAt":"2026-12-07T00:00:00Z","headRefOid":"%s"}\n' "$(printf 'b%.0s' $(seq 1 40))" "$SHA" > "$S/gh/earlier-pr.json"; }
pr_scenario settle-merged; pending_result; merged_earlier
assert_eq "settle-merge: the pull request is merged at the verified commit: merged, closes true" "0|merged|True" "$(settle_case)"
assert_eq "settle-merge: and the result says merged" "merged" "$(field status < "$C/.claude/.idd/state/idd-all-result-7.json")"
assert_eq "settle-merge: without --merged-branch the record of the run is as it was" "delete" "$(field merged_branch < "$C/.claude/.idd/state/idd-all-run-7.json")"
pr_scenario settle-keep; pending_result; merged_earlier
assert_eq "settle-merge: merged, and this call keeps the branch (--merged-branch keep)" "0|merged|True|keep" "$(settle_case --merged-branch keep)|$(field merged_branch < "$C/.claude/.idd/state/idd-all-run-7.json")"
python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["merged_branch"]="delete"; json.dump(s,open(p,"w"))' "$C/.claude/.idd/state/idd-all-run-7.json"
assert_eq "settle-merge: again, over the merged result this call was answered before: the branch is kept too" "0|merged|True|keep" "$(settle_case --merged-branch keep)|$(field merged_branch < "$C/.claude/.idd/state/idd-all-run-7.json")"
pr_scenario settle-raced; pending_result   # another close stage confirms the merge while settle-merge reads the pull request
cp -p "$FAKE" "$S/racing-gh"   # the copy can be executed; its content is replaced
python3 - "$S/racing-gh" "$C/.claude/.idd/state/idd-all-result-7.json" "$FAKE" <<'RACE_PY'
import sys
gh, result, fake = sys.argv[1:4]
open(gh, "w").write("#!/usr/bin/env python3\nimport os, sys\n"
                    f"open({result!r}, 'w').write('{{\"status\": \"merged\", \"pr\": 9}}')\n"
                    f"os.execv(sys.executable, [sys.executable, {fake!r}, *sys.argv[1:]])\n")
RACE_PY
OUT=$(IDD_GH="$S/racing-gh" FAKE_GH_DIR="$S/gh" python3 "$CS" settle-merge --cwd "$C" --repo o/r --issue $N 2> "$S/err"); RC=$?
assert_eq "settle-merge: and that case asked for no merge" "0" "$(calls_with '"pr", "merge"')"
assert_eq "settle-merge: a result written while the pull request was read is not removed, nor its run" "3|unsettled|merged|idd-all-result-7.json idd-all-run-7.json " "$RC|$(printf '%s' "$OUT" | field status)|$(field status < "$C/.claude/.idd/state/idd-all-result-7.json")|$(left_of_7)"
pr_scenario settle-raced-merged; pending_result; merged_earlier   # another command writes another run meanwhile (the fake gh does it), and GitHub says merged
cp -p "$FAKE" "$S/racing-gh"
python3 - "$S/racing-gh" "$C/.claude/.idd/state/idd-all-run-7.json" "$FAKE" <<'RACE_PY'
import sys
gh, run, fake = sys.argv[1:4]
open(gh, "w").write("#!/usr/bin/env python3\nimport json, os, sys\n"
                    f"s = json.load(open({run!r})); s['run_id'] = 'f' * 16; json.dump(s, open({run!r}, 'w'))\n"
                    f"os.execv(sys.executable, [sys.executable, {fake!r}, *sys.argv[1:]])\n")
RACE_PY
OUT=$(IDD_GH="$S/racing-gh" FAKE_GH_DIR="$S/gh" python3 "$CS" settle-merge --cwd "$C" --repo o/r --issue $N --merged-branch keep 2> "$S/err"); RC=$?
assert_eq "settle-merge: and that case asked for no merge either" "0" "$(calls_with '"pr", "merge"')"
assert_eq "settle-merge: a run recorded while the pull request was read is not written over, nor is the result" "3|unsettled|merge-unconfirmed|ffffffffffffffff|delete" \
  "$RC|$(printf '%s' "$OUT" | field status)|$(field status < "$C/.claude/.idd/state/idd-all-result-7.json")|$(field run_id < "$C/.claude/.idd/state/idd-all-run-7.json")|$(field merged_branch < "$C/.claude/.idd/state/idd-all-run-7.json")"
pr_scenario run-raced; pending_result; merged_earlier   # run reads the PR as merged while another command replaces the result
cp -p "$FAKE" "$S/racing-gh"
python3 - "$S/racing-gh" "$C/.claude/.idd/state/idd-all-result-7.json" "$FAKE" <<'RACE_PY'
import sys
gh, result, fake = sys.argv[1:4]
open(gh, "w").write("#!/usr/bin/env python3\nimport os, sys\n"
                    f"open({result!r}, 'w').write('{{\"status\": \"merged\", \"pr\": 9, \"answered_to\": \"x\"}}')\n"
                    f"os.execv(sys.executable, [sys.executable, {fake!r}, *sys.argv[1:]])\n")
RACE_PY
OUT=$(IDD_GH="$S/racing-gh" FAKE_GH_DIR="$S/gh" python3 "$CS" run --cwd "$C" --repo o/r --issue $N --ci-timeout 0.5 --ci-grace 0 2> "$S/err"); RC=$?
assert_eq "run: a result written while it read the pull request is kept, and run stops without a merge" "3|merge-unconfirmed|x|0" \
  "$RC|$(printf '%s' "$OUT" | field status)|$(field answered_to < "$C/.claude/.idd/state/idd-all-result-7.json")|$(calls_with '"pr", "merge"')"
pr_scenario settle-unread; pending_result; cp "$C/.claude/.idd/state/idd-all-result-7.json" "$S/res-before.json"; echo 1 > "$S/gh/earlier-pr.rc"
assert_eq "settle-merge: the pull request cannot be read: unsettled, exit 3" "3|unsettled|<missing>" "$(settle_case)"
assert_true "settle-merge: and the result and the run are kept" 'cmp -s "$S/res-before.json" "$C/.claude/.idd/state/idd-all-result-7.json" && [ -f "$C/.claude/.idd/state/idd-all-run-7.json" ]'
pr_scenario settle-none
assert_eq "settle-merge: no result: none" "0|none|<missing>" "$(settle_case)"
assert_eq "settle-merge: no result: and no pull request is read" "0" "$(calls_with '"pr", "view"')"
assert_eq "settle-merge: and the run is kept" "idd-all-run-7.json " "$(left_of_7)"
pr_scenario kept-reset-unreadable; printf 'not json' > "$C/.claude/.idd/state/idd-all-result-7.json"
python3 "$CS" reset --cwd "$C" --issue $N > /dev/null 2>&1
assert_eq "a result that cannot be read: reset keeps it" "not json" "$(cat "$C/.claude/.idd/state/idd-all-result-7.json" 2> /dev/null)"
pr_scenario removed-reset; earlier_result merged
python3 "$CS" reset --cwd "$C" --issue $N > /dev/null 2>&1
assert_true "a merged result: reset removes it" '[ ! -e "$C/.claude/.idd/state/idd-all-result-7.json" ]'
pr_scenario earlier-pending-other-repo; python3 -c 'import json,sys; json.dump({"status":"merge-unconfirmed","merge_attempted":True,"pr":9,"verified_sha":sys.argv[2],"run_id":"0"*16,"repo":"x/y","issue":7},open(sys.argv[1],"w"))' "$C/.claude/.idd/state/idd-all-result-7.json" "$SHA"
cp "$C/.claude/.idd/state/idd-all-result-7.json" "$S/result-before.json"; run_stage
unconfirmed_case "a pending result of another repository" "x/y"
assert_true "a pending result of another repository: the result is as it was" 'cmp -s "$S/result-before.json" "$C/.claude/.idd/state/idd-all-result-7.json"'
pr_scenario earlier-no-state; earlier_result attempted
printf '{"state": null, "mergeCommit": null, "mergedAt": null, "headRefOid": "%s"}' "$SHA" > "$S/gh/earlier-pr.json"
cp "$C/.claude/.idd/state/idd-all-result-7.json" "$S/result-before.json"; run_stage
unconfirmed_case "a pending result, the PR read without a state" "neither merged nor not merged"
assert_true "a pending result, the PR read without a state: the result is as it was" 'cmp -s "$S/result-before.json" "$C/.claude/.idd/state/idd-all-result-7.json"'
pr_scenario earlier-not-json; printf 'not json' > "$C/.claude/.idd/state/idd-all-result-7.json"; cp "$C/.claude/.idd/state/idd-all-result-7.json" "$S/result-before.json"; run_stage
unconfirmed_case "a result that cannot be read" "cannot be read"
assert_eq "a result that cannot be read: asks GitHub to merge nothing" "0" "$(merged_calls)"
assert_true "a result that cannot be read: the result is as it was" 'cmp -s "$S/result-before.json" "$C/.claude/.idd/state/idd-all-result-7.json"'
pr_scenario earlier-partial-run-id; printf 'cp "%s" "%s"\n' "$C/.claude/.idd/state/idd-all-result-7.json" "$S/during.json" > "$S/gh/on-merge.sh"; run_stage
assert_eq "the result written before the merge call names the run" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["run_id"])' "$C/.claude/.idd/state/idd-all-run-7.json")|True" "$(field run_id < "$S/during.json")|$(field merge_attempted < "$S/during.json")"

print_summary close-stage
