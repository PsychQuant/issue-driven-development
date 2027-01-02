#!/usr/bin/env bash
# test.sh — /idd-all in a Claude Code cloud session (#416, capability cloud-session-runtime).
#
#   signal     the two environment variables, as exact literals, the same in bash and Python
#   helpers    every script on the path reads over REST; what is not ported refuses with a reason
#   run        idd-all's own bash blocks, as SKILL.md has them, one after another in a real repository with a bare
#              origin: push, pull request, stop at verified
#   text       runtime notes, the porcelain table, the setup script
#
# fake-gh.py answers REST and refuses every porcelain, GraphQL and search call with GitHub's 403; the suite checks
# that nothing on the path was refused. No network.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
LIB="$PLUGIN/scripts/lib"; SK="$PLUGIN/skills"; ALL="$SK/idd-all/SKILL.md"; REF="$PLUGIN/references/claude-code-remote-tools.md"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"; git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
export IDD_CLAUDE_JSON=/nonexistent IDD_STOP_LOG="$W/stop.log" PYTHONDONTWRITEBYTECODE=1
# #778: the session hold lives here, never in the real home; the fixtures' origins are local paths below $W
export IDD_CLOUD_HOLD="$W/cloud-hold" IDD_TEST_ORIGIN_ROOT="$W"
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED IDD_GH_BIN GH_TOKEN IDD_CLOSE_STAGE_TEST IDD_ALL_UNATTENDED
mkdir -p "$W/bin"; printf '#!/usr/bin/env bash\nexec python3 "%s/fake-gh.py" "$@"\n' "$HERE" > "$W/bin/gh"; chmod +x "$W/bin/gh"
export PATH="$W/bin:$PATH" CLOUD_GH="$W/gh"
field() { python3 -I -c 'import json,sys; print(json.loads(sys.stdin.read() or "{}").get(sys.argv[1], "<missing>"))' "$1"; }
cloud() { CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED=1 "$@"; }
refused() { grep '^REJECT' "$CLOUD_GH/calls.log"; }

# ── signal ──────────────────────────────────────────────────────────────────
# spec-example: cloud-session-runtime / which values mean a cloud session
echo "cloud-session: the signal"
while IFS='|' read -r remote attended want_cloud want_who; do
  got="$(export CLAUDE_CODE_REMOTE="$remote" CLAUDE_CODE_SESSION_ATTENDED="$attended"
         [ "$remote" != UNSET ] || unset CLAUDE_CODE_REMOTE; [ "$attended" != UNSET ] || unset CLAUDE_CODE_SESSION_ATTENDED
         . "$LIB/cloud-session.sh"; idd_is_cloud_session && c=cloud || c=local; echo "$c $(idd_cloud_interaction)"
         python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import cloudsession as c; print("cloud" if c.is_cloud() else "local")' "$LIB")"
  assert_eq "CLAUDE_CODE_REMOTE='$remote', ATTENDED='$attended' → $want_cloud, $want_who (bash, then Python)" \
    "$want_cloud $want_who $want_cloud" "$(printf '%s' "$got" | tr '\n' ' ' | sed 's/ $//')"
done <<'ROWS'
true|1|cloud|attended
true|UNSET|cloud|unattended
true|0|cloud|unattended
true|true|cloud|unattended
UNSET|1|local|attended
|1|local|attended
1|1|local|attended
TRUE|1|local|attended
false|1|local|attended
ROWS
assert_eq "sourcing the helper prints nothing" "" "$(bash -c '. "$0"' "$LIB/cloud-session.sh" 2>&1)"

# ── a repository and its GitHub ─────────────────────────────────────────────
DIAG='## Diagnosis\n\n### Type\nbug\n\n### Complexity\n\nSimple\n'
new() { # name → C (clone on main), O (its bare origin), a fresh GitHub state; cwd is C
  C="$W/$1/clone"; O="$W/$1/o/r.git"; mkdir -p "$W/$1/o" "$CLOUD_GH"; : > "$CLOUD_GH/calls.log"; rm -f "$CLOUD_GH/fail"
  rm -f "$IDD_CLOUD_HOLD"   # #778: a fresh session holds nothing
  git_fixture_init "$O" --bare -b main; git_fixture_init "$C" -b main; cd "$C" || exit 1
  git remote add origin "$O"; echo base > f.txt; git add f.txt; git commit -q -m base; git push -q origin main 2>/dev/null
  mkdir openspec   # a repository that writes specs: the spec preflight of Step 0.5 (#646) goes on
  printf '.claude/\n' >> .git/info/exclude; mkdir -p .claude/.idd; printf '{"ci":{"command":"true"}}\n' > .claude/.idd/local.json
  python3 -I - "$CLOUD_GH/state.json" "$(printf '%b' "$DIAG")" <<'PY'
import json, sys
json.dump({"repo": {"id": 1, "full_name": "o/r", "name": "r", "owner": {"login": "o"}, "default_branch": "main", "fork": False,
                    "private": True, "html_url": "https://github.com/o/r", "permissions": {"admin": True, "push": True, "pull": True}},
           "issues": {"7": {"number": 7, "title": "Fix the login crash!", "state": "open", "body": "## Problem\n\nIt crashes.\n",
                            "repository_url": "https://api.github.com/repos/o/r", "html_url": "https://github.com/o/r/issues/7", "labels": [{"name": "bug"}], "assignees": [],
                            "user": {"login": "me"}, "author_association": "OWNER", "created_at": "2026-01-01T00:00:00Z", "milestone": None}},
           "comments": {"7": [{"id": 1, "node_id": "IC_1", "html_url": "https://github.com/o/r/issues/7#issuecomment-1",
                               "user": {"login": "me", "type": "User"}, "author_association": "OWNER", "minimized": None,
                               "created_at": "2026-01-02T00:00:00Z", "updated_at": "2026-01-02T00:00:00Z",
                               "body": sys.argv[2], "body_html": ""}]},
           "pulls": []}, open(sys.argv[1], "w"))
PY
}
st() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$CLOUD_GH/state.json" "$1"; }
report() { # head base [minimized as JSON | absent] → a clean Claude-only verify report, as GitHub renders it
  python3 -I - "$CLOUD_GH/state.json" "$1" "$2" "${3:-null}" <<'PY'
import json, sys, time
path, head, base, minimized = sys.argv[1:5]
d = json.load(open(path)); t = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 86400))
leg = "Codex leg not run — cloud session (degraded: Claude-only)"
html = (f"<h2>Verify: #7</h2>\n<h3>Engine</h3>\n<p>pai-ensemble — 4 IDD lenses + DA — {leg}, model: opus</p>\n<p>5 / 5 reviewers completed</p>\n"
        f"<h3>Aggregate</h3>\n<p><strong>PASS</strong> — 0 blocking, 0 in-scope fix, 0 follow-up</p>\n<p><strong>Reviewed</strong>: <code>{base}..{head}</code></p>\n"
        "<h3>要求覆蓋率</h3>\n<p>1 / 1 requirements addressed</p>\n<h3>Findings（合併後）</h3>\n<markdown-accessiblity-table><table><thead><tr>"
        "<th>#</th><th>Severity</th><th>Finding</th><th>Source</th><th>Action</th></tr></thead><tbody>\n</tbody></table></markdown-accessiblity-table>\n"
        f"<h3>Process Gaps</h3>\n<ul>\n<li>codex: {leg}</li>\n</ul>\n")
c = {"id": 50, "node_id": "IC_50", "html_url": "https://github.com/o/r/issues/7#issuecomment-50", "user": {"login": "me", "type": "User"},
     "author_association": "OWNER", "created_at": t, "updated_at": t, "body": "## Verify: #7\n", "body_html": html}
if minimized != "absent":
    c["minimized"] = json.loads(minimized)
d["comments"]["7"].append(c); json.dump(d, open(path, "w"))
PY
}
CS="$PLUGIN/scripts/close-stage.py"; RQ="$PLUGIN/scripts/rest-queue.py"
init() { cloud python3 "$CS" init --cwd "$C" --repo o/r --issue 7 --path PR --requested-path PR --interaction attended \
  --branch idd/7-x --default main --review "$1" --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none; }

# the stand-in refuses what a cloud session refuses: the positive control of every "nothing was refused" below
new control
while IFS= read -r call; do
  # shellcheck disable=SC2086
  gh $call > /dev/null 2> "$W/err"; rc=$?
  assert_true "the stand-in refuses: gh $call" "[ $rc -ne 0 ] && grep -q 'HTTP 403' '$W/err'"
done <<'ROWS'
issue view 7 --repo o/r --json state
pr list --repo o/r
repo view o/r --json isFork
label list
api graphql -f query=x
api search/issues?q=x
ROWS
assert_eq "… and logs each refusal" 6 "$(refused | grep -c .)"

# ── helpers: the scripts on the path ────────────────────────────────────────
# spec-example: cloud-session-runtime / every script of the path answers over REST
echo "cloud-session: the scripts of the path"
new scripts; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: crash (#7)"; HEAD=$(git rev-parse HEAD); BASE=$(git rev-parse main)
out="$(cloud bash "$PLUGIN/scripts/check-existing-work.sh" --cwd "$C" o/r 7)"
assert_eq "check-existing-work.sh: the branch with a commit that is only here, with no error" "resume" "$(printf '%s' "$out" | python3 -I -c 'import json,sys; d=json.load(sys.stdin); print(d["issues"]["7"]["verdict"] + "".join(d["errors"]))')"
assert_eq "check-diagnosis-readiness.sh: the issue is diagnosed" '{"ready":[7],"not_ready":[]}' "$(cloud bash "$PLUGIN/scripts/check-diagnosis-readiness.sh" o/r 7)"
cloud bash "$PLUGIN/scripts/process-attachments.sh" download 7 --repo o/r > "$W/out" 2>&1; assert_exit "process-attachments.sh download: no attachment, exit 0" 0 $?
out="$(cloud bash "$PLUGIN/scripts/check-closed-without-summary.sh" --issue 7 --repo o/r 2>/dev/null)"; assert_grep "check-closed-without-summary.sh --issue reads the issue" 'issue #7 is not CLOSED' "$out"
url="$(cloud bash "$PLUGIN/scripts/gh-egress.sh" comment 7 --repo o/r --body "a comment" --scrub-attested light)"
assert_grep "gh-egress.sh comment: one URL" "https://github.com/o/r/issues/7#issuecomment-" "$url"
assert_eq "gh-egress.sh create: the issue URL" "https://github.com/o/r/issues/8" "$(cloud bash "$PLUGIN/scripts/gh-egress.sh" create --repo o/r --title T --body "a body" --label bug --scrub-attested light)"
# the body keeps the heading the issue has: an edit that drops one is refused (#345, exit 18)
assert_eq "gh-egress.sh edit: the issue URL" "https://github.com/o/r/issues/7" "$(cloud bash "$PLUGIN/scripts/gh-egress.sh" edit 7 --repo o/r --body $'## Problem\n\nIt crashes, and a body that is long enough.' --scrub-attested light)"
cloud bash "$PLUGIN/scripts/gh-egress.sh" edit 7 --repo o/r --body "a body that is long enough" --scrub-attested light > /dev/null 2>&1
assert_exit "gh-egress.sh edit: a body that drops the heading of the issue is refused over the cloud REST path too (#345)" 18 $?
init yes > /dev/null 2>&1; assert_exit "close-stage.py init" 0 $?
cloud python3 "$CS" place --cwd "$C" --issue 7; assert_exit "close-stage.py place" 0 $?
report "$HEAD" "$BASE"
out="$(cloud python3 "$CS" gate --cwd "$C" --repo o/r --issue 7 --sha "$HEAD")"
assert_eq "close-stage.py gate: a Claude-only report reads clean" "clean" "$(printf '%s' "$out" | field status)"
assert_eq "… and as a degraded verify, which no close stage merges on" "True" "$(printf '%s' "$out" | field process_gaps)"
out="$(cloud python3 "$CS" next --cwd "$C" --repo o/r --issue 7)"; assert_eq "close-stage.py next: decided, stop" "True stop" "$(printf '%s' "$out" | field decided) $(printf '%s' "$out" | field decision)"
assert_eq "close-stage.py rest-review" "off" "$(cloud python3 "$CS" rest-review --cwd "$C" --repo o/r --issue 7)"
printf 'Fix (#7)' > "$W/t"; printf 'Refs #7' > "$W/b"
assert_eq "close-stage.py pr-check" '{"status": "open"}' "$(cloud python3 "$CS" pr-check --cwd "$C" --default main --title-file "$W/t" --body-file "$W/b")"
cloud bash "$PLUGIN/scripts/idd-ci-gate.sh" run --commit "$HEAD" --cwd "$C" > /dev/null 2>&1; assert_exit "idd-ci-gate.sh run" 0 $?
git checkout -q main; git branch -q -D idd/7-x; cloud bash "$PLUGIN/scripts/idd-worktree.sh" create 7 --repo-root "$C" > "$W/out" 2>&1; assert_exit "idd-worktree.sh create ($(head -1 "$W/out"))" 0 $?
assert_true "idd-worktree.sh names the branch from the issue title" "git -C '$C' show-ref --verify --quiet refs/heads/idd/7-fix-the-login-crash"
assert_eq "nothing these scripts call was refused" "" "$(refused)"

guard() { cloud python3 - "$LIB" "$@" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import ghread
try:
    ghread.gh_json(sys.argv[2:], "it")
    print("sent")
except ghread.Stop as exc:
    print(exc)
PY
}
assert_grep "the close stage's GitHub reader refuses a porcelain call with the reason" "gh pr view: GitHub GraphQL is blocked in a Claude Code cloud session" "$(guard pr view 7 --json state)"
assert_grep "… and a GraphQL call" "gh api graphql: GitHub GraphQL is blocked" "$(guard api graphql -f query=x)"
assert_eq "… before it is sent" "" "$(refused)"; assert_eq "… and lets a REST call through" "sent" "$(guard api repos/o/r)"

# spec-example: cloud-session-runtime / a hidden verify report does not read clean
echo "cloud-session: the verify report and its hidden state"
k=0
while IFS='|' read -r min want why; do
  k=$((k + 1)); new "hidden$k"; H=$(git rev-parse HEAD); init yes > /dev/null 2>&1; report "$H" "$H" "$min"
  out="$(cloud python3 "$CS" gate --cwd "$C" --repo o/r --issue 7 --sha "$H" --read-only yes)"
  assert_eq "minimized: $min → $want" "$want" "$(printf '%s' "$out" | field status)"
  [ -z "$why" ] || assert_grep "… saying why" "$why" "$(printf '%s' "$out" | field reason)"
done <<'ROWS'
null|clean|
{"reason":"outdated"}|unparseable|hidden on GitHub
absent|unparseable|could not tell whether
ROWS

# ── what a cloud session never does ─────────────────────────────────────────
# spec-example: cloud-session-runtime / a cloud run is recorded with review and cannot merge
echo "cloud-session: never merges, never closes"
new refuse; R=".claude/.idd/state/idd-all-result-7.json"
err="$(init no 2>&1 > /dev/null)"; assert_grep "init --review no says that the run is recorded with --review" "recorded as with --review" "$err"
assert_eq "… and the run state holds review: true" "True" "$(field review < .claude/.idd/state/idd-all-run-7.json)"
: > "$CLOUD_GH/calls.log"
row() { # name exit status args…
  local name="$1" want="$2" status="$3" o rc; shift 3
  o="$(cloud python3 "$CS" "$name" --cwd "$C" --repo o/r --issue 7 "$@" 2>&1)"; rc=$?
  assert_exit "close-stage.py $name: exit $want" "$want" "$rc"
  assert_grep "… with the reason" "cloud session (CLAUDE_CODE_REMOTE=true)" "$o"
  [ -z "$status" ] || assert_eq "… status $status" "$status" "$(printf '%s' "$o" | field status)"
}
row run 3 stopped; row confirm-close 3 not_confirmed; row delete-branch 3 skipped
row push 3 "" --branch idd/7-x --rest-token 0123456789abcdef01234567
refute "… run wrote no result" test -e "$R"
assert_eq "settle-merge with nothing to settle still answers none (Step 0.7 calls it)" "none" "$(cloud python3 "$CS" settle-merge --cwd "$C" --repo o/r --issue 7 | field status)"
printf '{"status":"merged","repo":"o/r","issue":7,"pr":9,"answered_to":""}' > "$R"; row settle-merge 3 unsettled
assert_eq "none of them asked GitHub anything" "" "$(cat "$CLOUD_GH/calls.log")"
rm -f "$R"; out="$(python3 "$CS" run --cwd "$C" --repo o/r --issue 7)"
refute_grep "control: outside a cloud session run does not give that reason" "CLAUDE_CODE_REMOTE" "$out"

# spec-example: cloud-session-runtime / rest mode and --in-chain are refused at the first step
: > "$CLOUD_GH/calls.log"
while IFS='|' read -r words want why; do
  # shellcheck disable=SC2086
  out="$(cloud python3 "$RQ" args -- $words)"
  assert_eq "rest-queue.py args -- $words → $want" "$want" "$(printf '%s' "$out" | field mode)"
  [ -z "$why" ] || assert_grep "… saying what to do" "$why" "$(printf '%s' "$out" | field reason)"
done <<'ROWS'
|refuse|name one issue (/idd-all #N)
rest|refuse|name one issue (/idd-all #N)
--review|refuse|name one issue (/idd-all #N)
--no-pr|refuse|name one issue (/idd-all #N)
#7 --in-chain|refuse|lost with the container
#7|other|
#7 --no-pr|other|
#7 #9|other|
ROWS
assert_eq "outside a cloud session no argument is still rest mode" "rest" "$(python3 "$RQ" args -- | field mode)"
while IFS= read -r sub; do
  # shellcheck disable=SC2086
  err="$(cloud python3 "$RQ" $sub 2>&1)"; assert_exit "rest-queue.py ${sub%% *}: exit 3" 3 $?
  assert_grep "… with the whole reason" "or run rest mode from a local session" "$err"
done <<ROWS
start --cwd $C --repo o/r --path PR --review yes
start --cwd $C --repo o/r --path direct-commit --requested-path direct-commit --review no
next --cwd $C --repo o/r --token x
list --repo o/r
ROWS
assert_eq "and none of it reached GitHub" "" "$(cat "$CLOUD_GH/calls.log")"

# ── run: idd-all's own blocks ───────────────────────────────────────────────
block() { # needle [file] → the first bash block of idd-all's SKILL.md that holds it
  awk -v needle="$1" '/^```bash/{buf=""; f=1; next} f&&/^```/{if (index(buf, needle)) {printf "%s", buf; exit} f=0; next} f{buf=buf $0 "\n"}' "${2:-$ALL}"; }
VARS="PATH_AXIS INTERACTION REASON REQUESTED_PATH BRANCH REVIEW_FLAG REVIEW_YN IN_CHAIN IN_CHAIN_YN PR_FLAG STOP_MODE MERGED_BRANCH GITHUB_REPO CWD CONFIG_PATH VERIFY_ARGS EW_VERDICT PR_URL"
SH=bash
step() { # needle [leading code] → runs the block as the Bash tool does, each in a shell of its own; what the model
         # carries from one call to the next is kept in $W/vars. The output is in OUT, the exit code in RC.
  local b; b="$(block "$1")"; [ -n "$b" ] || { fail "idd-all has a bash block with: $1" "not found in SKILL.md"; OUT=""; RC=99; return; }
  { [ ! -f "$W/vars" ] || cat "$W/vars"; printf '%s\n' "${2:-}"; printf '%s\n' "$b" | sed 's/^  N="19" .*$/  N=7/; s/^Skill(skill=.*/echo "CALLED ${IMPL_ARGS:-}"/'
    printf ': > "%s"\nfor v in %s; do eval "x=\\${$v-}"; printf "%%s=%%q\\n" "$v" "$x" >> "%s"; done\n' "$W/vars" "$VARS" "$W/vars"; } > "$W/block.sh"
  [ -e "$W/spectra-bin/spectra" ] || { mkdir -p "$W/spectra-bin"; printf '#!/bin/sh\necho ok\n' > "$W/spectra-bin/spectra"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/spectra-bin/spectra"; }   # … and Spectra is installed
  OUT="$(cd "$C" && PATH="$W/spectra-bin:$PATH" CLAUDE_PLUGIN_ROOT="${ROOT:-$PLUGIN}" N=7 $SH "$W/block.sh" 2>&1)"; RC=$?; }
var() { sed -n "s/^$1=//p" "$W/vars"; }

# spec-example: cloud-session-runtime / a cloud run ends with an open pull request at verified
whole_run() { # name [stop mode of the config, #886]
  echo "cloud-session: the whole run, $1"
  local B H body stop=""; B=idd/7-fix-the-login-crash; [ -z "${2:-}" ] || stop=",\"verify_stop\":{\"mode\":\"$2\"}"
  new "run-$1"; rm -f "$W/vars"; printf '{"pr_policy":"never","ci":{"command":"true"}%s}\n' "$stop" > .claude/.idd/local.json
  step '>>> cloud-review' 'set -- "#7" --cwd "$PWD"'; assert_exit "Step 0.2" 0 "$RC"
  assert_grep "Step 0.2 says that the run never merges or closes" "it never merges or closes here" "$OUT"; assert_eq "… review is on" yes "$(var REVIEW_YN)"
  assert_eq "… the stop mode is that of the config" "${2:-none}" "$(var STOP_MODE)"
  step '必須 gh auth'; assert_exit "Step 0.3: gh auth status fails, gh api user answers" 0 "$RC"
  step 'the place first (#478)'; assert_exit "Step 0.4" 0 "$RC"
  step 'PR_POLICY="absent"'; step 'Resolved-tuple notice'; NOTICE="$OUT"; step 'the folder is settled'; OUT="$NOTICE"
  assert_grep "Step 0.5: pr_policy never, still the PR path" "→ Path: PR (attended) — cloud session" "$OUT"
  step '>>> cloud-start'; assert_eq "Step 0.5: the checks at the start pass, silently (#778)" "0 " "$RC $OUT"
  step 'EW_JSON='; assert_eq "Step 0.5.1: the existing-work check answers" clear "$(var EW_VERDICT)"
  step 'PR-mode-only preconditions'; assert_exit "Step 0.5: the branch is made" 0 "$RC"; assert_grep "… and printed" "→ Branch: $B" "$OUT"
  assert_eq "… named from the issue title" "$B" "$(git branch --show-current)"
  step 'check-ralph-loop.sh'; assert_exit "Step 0.6: a person is present, no loop driver is needed" 0 "$RC"
  step 'run_init() {' 'REVIEW_YN=no'; assert_exit "Step 0.7, with the review value lost" 0 "$RC"
  assert_eq "… the run is recorded with review all the same" True "$(field review < .claude/.idd/state/idd-all-run-7.json)"
  step 'scripts/actionability-gate.sh'; assert_grep "Phase 2: the gate reads the diagnosis, the labels and the body" "gate #7: VEXIT=0 TIER=Simple" "$OUT"
  step '>>> no-branch-guard'; assert_eq "Phase 2: the run has a branch, so nothing stops it (#662)" "0 " "$RC $OUT"
  step '>>> cloud-premise'; assert_exit "Phase 2: a Diagnosis without a premise score goes on (#778)" 0 "$RC"
  step 'ISSUE_TITLE='; assert_exit "Step 3b.1" 0 "$RC"
  echo fix >> f.txt; git commit -q -am "fix: the login crash (#7)"; H=$(git rev-parse HEAD)
  step 'P4_TYPE=unknown'; assert_exit "Phase 4: the type guard" 0 "$RC"; refute_grep "… could read the type" "cannot re-read" "$OUT"
  step 'VERIFY_ARGS='; assert_grep "Phase 4: verify is given the branch, and does not search for a pull request" "--branch" "$(var VERIFY_ARGS)"
  report "$H" "$(git rev-parse origin/main)"
  step 'GATE_JSON=$(python3'; assert_grep "Phase 4: the gate reads the report" '"status": "clean"' "$OUT"
  step 'NEXT_JSON=$(python3'; assert_grep "Phase 4: next says stop" '"decision": "stop"' "$OUT"
  step 'GATE_RECORD='; assert_exit "Phase 4.5" 0 "$RC"; assert_eq "… and its record was posted" 3 "$(st 'len(d["comments"]["7"])')"
  step 'PRC_DIR='; assert_exit "Phase 5" 0 "$RC"
  assert_eq "… the branch is on origin" "$H" "$(git -C "$O" rev-parse "refs/heads/$B" 2>/dev/null)"
  assert_eq "… one pull request, from the branch onto main" "1 $B main" "$(st '"%d %s %s" % (len(d["pulls"]), d["pulls"][0]["head"]["ref"], d["pulls"][0]["base"]["ref"])')"
  body="$(st 'd["pulls"][0]["body"]')"
  assert_grep "… whose text says that the run never merges or closes" "it never merges or closes" "$body"
  assert_grep "… how many commits it has (#892)" "- [x] Implement (1 commits)" "$body"
  assert_grep "… and that verify was Claude-only" "Claude-only (the Codex leg did not run)" "$body"
  assert_grep "… and that it is ready to merge, a stop mode or not (#886)" "Verify gate clean — ready to merge" "$body"
  step 'PRC_DIR='; assert_grep "Phase 5 again: the open pull request is reused" "reusing https://github.com/o/r/pull/77" "$OUT"
  assert_eq "… no second one" 1 "$(st 'len(d["pulls"])')"
  # review of PR #860: the body of the open pull request cannot be changed (here GitHub does not answer for it)
  echo repos/o/r/pulls/77 > "$CLOUD_GH/fail"; step 'PRC_DIR='; rm -f "$CLOUD_GH/fail"
  assert_exit "Phase 5 again, the body cannot be refreshed: stops" 1 "$RC"
  refute_grep "… and does not say the body was refreshed" "body refreshed" "$OUT"
  assert_grep "… it says the pull request keeps its earlier text" "keeps its earlier text" "$OUT"
  step 'ACTION_ITEMS=""'; assert_exit "Phase 6" 0 "$RC"
  assert_eq "the pull request and the issue are open, and main did not move" "open open base" \
    "$(st 'd["pulls"][0]["state"] + " " + d["issues"]["7"]["state"]') $(git -C "$O" log -1 --format=%s main)"
  assert_eq "no call of the run was refused" "" "$(refused)"
}
export CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED=1
whole_run bash
whole_run bash-stop-mode exhaustive-all
if command -v zsh > /dev/null 2>&1; then SH="zsh -f"; whole_run zsh; SH=bash; fi   # the shell of the agent's Bash tool on macOS
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED

# the usual cloud session: a fresh container has no .claude/.idd/local.json, and nobody is there to ask for a CI command
# spec-example: cloud-session-runtime / a fresh container without a CI command still ends with a pull request
echo "cloud-session: the whole run, unattended, without local.json"
mkdir -p "$W/loop/scripts"; ln -s "$PLUGIN/scripts/"* "$W/loop/scripts/"; rm "$W/loop/scripts/check-ralph-loop.sh"
printf '#!/usr/bin/env bash\nexit 0\n' > "$W/loop/scripts/check-ralph-loop.sh"; chmod +x "$W/loop/scripts/check-ralph-loop.sh"
export CLAUDE_CODE_REMOTE=true; ROOT="$W/loop"
new fresh; rm -rf .claude "$W/vars"; B=idd/7-fix-the-login-crash
step '>>> cloud-review' 'set -- "#7" --cwd "$PWD"'; step '必須 gh auth'; step 'the place first (#478)'
step 'PR_POLICY="absent"'; step 'Resolved-tuple notice'; assert_grep "unattended, on the PR path" "→ Path: PR (unattended) — cloud session" "$OUT"
step 'EW_JSON='; step 'PR-mode-only preconditions'; step 'check-ralph-loop.sh'; assert_exit "Step 0.6, with ralph-loop installed" 0 "$RC"
step 'run_init() {'; step 'scripts/actionability-gate.sh'; step 'IMPL_ARGS="#$N'
echo fix >> f.txt; git commit -q -am "fix: the login crash (#7)"; H=$(git rev-parse HEAD); report "$H" "$(git rev-parse origin/main)"
step 'GATE_JSON=$(python3'; step 'NEXT_JSON=$(python3'
step 'GATE_RECORD='; assert_grep "Phase 4.5: no command is configured" "RESULT=not-configured" "$OUT"
assert_grep "… and the run goes on: the remote CI decides" "go on to Phase 5 — no local CI gate in this cloud session" "$OUT"
step 'PRC_DIR='; assert_exit "Phase 5" 0 "$RC"
assert_eq "… the verified commit is on origin, with one pull request" "$H 1" "$(git -C "$O" rev-parse "refs/heads/$B" 2>/dev/null) $(st 'len(d["pulls"])')"
assert_eq "no call of that run was refused" "" "$(refused)"
unset CLAUDE_CODE_REMOTE ROOT

# spec-example: idd-pr-hitl-modes / how a cloud session resolves the mode
echo "cloud-session: mode resolution"
new modes
resolve() { # remote attended flag policy → "PATH INTERACTION | REASON", or "stop <output>"
  local flag="$3" chain=""; [ "$3" != --in-chain ] || { flag=""; chain=1; }
  printf 'PR_FLAG=%q\nIN_CHAIN=%q\nGITHUB_REPO=o/r\nCONFIG_PATH=%q\n' "$flag" "$chain" "$W/policy.json" > "$W/vars"
  printf '{"pr_policy":"%s"}' "$4" > "$W/policy.json"
  ( [ -z "$1" ] || export CLAUDE_CODE_REMOTE="$1"; [ -z "$2" ] || export CLAUDE_CODE_SESSION_ATTENDED="$2"
    step 'PR_POLICY="absent"' 'set +u'
    if [ "$RC" = 0 ]; then echo "$(var PATH_AXIS) $(var INTERACTION) | $(var REASON)"; else echo "stop $OUT"; fi ); }
while IFS='|' read -r remote attended flag policy want why; do
  got="$(resolve "$remote" "$attended" "$flag" "$policy" | tr -d '\\')"
  assert_grep "remote='$remote' attended='$attended' flag='$flag' pr_policy=$policy → $want" "$want" "$got"
  [ -z "$why" ] || assert_grep "… because: $why" "$why" "$got"
done <<'ROWS'
true|1||never|PR attended|cloud session
true|||never|PR unattended|cloud session
true|1||always|PR attended|cloud session
true|1|--no-pr|always|PR attended|flag=--no-pr overridden: cloud session
true|1|--pr|never|PR unattended|flag=--pr
true|1|--in-chain|never|stop ABORT|--in-chain does not run in a Claude Code cloud session
||--no-pr|always|direct-commit attended|flag=--no-pr
||--in-chain|always|direct-commit unattended|flag=--in-chain
ROWS

# spec-example: cloud-session-runtime / a step that lost its state or GitHub's answer stops
echo "cloud-session: stops"
tuple() { printf 'PATH_AXIS=%q\nINTERACTION=%q\nREASON=t\nBRANCH=%q\nGITHUB_REPO=o/r\nCWD=%q\nIN_CHAIN=\n' "$1" "$2" "$3" "$C" > "$W/vars"; }
mkdir -p "$W/root/scripts"; ln -s "$PLUGIN/scripts/"* "$W/root/scripts/"; rm "$W/root/scripts/check-ralph-loop.sh"
printf '#!/usr/bin/env bash\nexit 1\n' > "$W/root/scripts/check-ralph-loop.sh"; chmod +x "$W/root/scripts/check-ralph-loop.sh"
ralph() { tuple "$1" "$2" "$3"; { cat "$W/vars"; block 'check-ralph-loop.sh'; } > "$W/block.sh"; OUT="$(CLAUDE_PLUGIN_ROOT="$W/root" bash "$W/block.sh" 2>&1)"; RC=$?; }
new ralph1; git checkout -q -b idd/7-x; export CLAUDE_CODE_REMOTE=true; ralph PR unattended idd/7-x; unset CLAUDE_CODE_REMOTE
assert_exit "Step 0.6, cloud, without ralph-loop: stops" 1 "$RC"; assert_grep "… saying how to install it" "claude plugin install ralph-loop" "$OUT"
refute_grep "… without degrading to direct-commit" "Path: direct-commit" "$OUT"
assert_eq "… back on main, the empty branch removed" "main " "$(git branch --show-current) $(git branch --list 'idd/*')"
new ralph2; git checkout -q -b idd/7-x; ralph PR unattended idd/7-x
assert_grep "… in a local session it degrades as before" "→ Path: direct-commit (attended)" "$OUT"
new ralph3; git checkout -q -b idd/7-x; echo repos/o/r > "$CLOUD_GH/fail"; ralph PR unattended idd/7-x
assert_exit "… when the default branch cannot be read it stops, and does not degrade onto the branch" 1 "$RC"
refute_grep "… (no degrade)" "Path: direct-commit" "$OUT"
# #350: a branch the run goes on with has commits; the degrade would leave them behind and do the work again
for where in local cloud; do
  new "ralph-$where"; git checkout -q -b idd/7-x; echo work >> f.txt; git commit -q -am "feat: half of it (#7)"; H=$(git rev-parse HEAD)
  [ "$where" = local ] || export CLAUDE_CODE_REMOTE=true
  ralph PR unattended idd/7-x; assert_exit "Step 0.6, $where, on a branch with a commit of its own: stops" 1 "$RC"
  refute_grep "… (no degrade)" "Path: direct-commit" "$OUT"
  assert_grep "… and says why, and what to install" "idd/7-x has 1 commit(s) that are not on origin/main" "$OUT"; assert_grep "…" "claude plugin install ralph-loop" "$OUT"
  assert_eq "… still on the branch, with its commit" "idd/7-x $H" "$(git branch --show-current) $(git rev-parse idd/7-x)"
  git update-ref -d refs/remotes/origin/main; ralph PR unattended idd/7-x
  assert_eq "… also when the commits cannot be counted" "1 idd/7-x $H" "$RC $(git branch --show-current) $(git rev-parse idd/7-x)"
  unset CLAUDE_CODE_REMOTE
done
new ralph3b; git checkout -q -b idd/7-x; echo repos/o/r > "$CLOUD_GH/fail"
export N=7; ralph PR unattended ""; assert_exit "Step 0.6 without BRANCH, on the branch of #7: stops" 1 "$RC"; refute_grep "… (no degrade)" "Path: direct-commit" "$OUT"
git branch -q -m idd/7-x idd/7; ralph PR unattended ""; assert_grep "… also on idd/7, the branch of a title without a slug (#935)" "FATAL: Step 0.6: BRANCH is empty" "$OUT"; git branch -q -m idd/7 idd/7-x
unset N; rm "$CLOUD_GH/fail"; ralph PR unattended ""
assert_grep "Step 0.6 before the start of rest mode, from a tree on somebody's idd/ branch: degrades, so that start refuses" "→ Path: direct-commit (attended)" "$OUT"
assert_eq "… and leaves that branch alone" "idd/7-x" "$(git branch --show-current)"
ralph "" unattended idd/7-x; assert_exit "Step 0.6 without PATH_AXIS stops instead of skipping the check" 1 "$RC"
k=0
for what in repos/o/r repos/o/r/issues/7; do
  k=$((k + 1)); new "setup$k"; tuple PR attended ""; echo "$what" > "$CLOUD_GH/fail"; step 'PR-mode-only preconditions'
  assert_exit "Step 0.5: GET $what fails: stops" 1 "$RC"; assert_eq "… and no branch is made of the error text" "* main" "$(git branch --list)"
done
new notuple; tuple "" attended ""; step 'PR-mode-only preconditions'
assert_exit "Step 0.5 without PATH_AXIS stops instead of making no branch" 1 "$RC"; assert_grep "… naming it" "PATH_AXIS is ''" "$OUT"
tuple direct-commit attended ""; step 'PR-mode-only preconditions'; assert_exit "… direct-commit makes no branch, as before" 0 "$RC"
for t in "|attended" "PR|" "pr|attended"; do
  tuple "${t%|*}" "${t#*|}" idd/7-x; step 'IMPL_ARGS="#$N'
  assert_exit "Phase 3a with the tuple '$t' stops" 1 "$RC"; refute_grep "… and idd-implement is not called" CALLED "$OUT"
done
tuple PR attended idd/7-x; step 'IMPL_ARGS="#$N'; assert_grep "… and a whole tuple passes --pr-by-caller on" "--pr-by-caller" "$OUT"
refute_grep "… and names no Verify when Phase 2 printed none with rows to repair" "Verify report" "$OUT"
# #350: an issue that is gone on with after a verify that failed
{ cat "$W/vars"; block 'IMPL_ARGS="#$N' | sed "s|^OPEN_VERIFY=''|OPEN_VERIFY='https://github.com/o/r/issues/7#issuecomment-9'|; s/^Skill(skill=.*/echo \"CALLED \$IMPL_ARGS\"/"; } > "$W/block.sh"
assert_grep "Phase 3a tells idd-implement to repair the rows of the Verify first" "FIRST read the Verify report https://github.com/o/r/issues/7#issuecomment-9" "$(N=7 bash "$W/block.sh" 2>&1)"
# … and through /idd-plan, which a person approves: the same sentence, and idd-plan hands it on
SAYS='FIRST read the Verify report'
SENT="$(sed -n "s/^FIRST read the Verify report \$OPEN_VERIFY \(.*\)\"\$/\1/p" "$PLUGIN/skills/idd-all/SKILL.md")"
assert_true "the sentence of Phase 3a is there" "[ -n \"\$SENT\" ]"
assert_grep "Phase 3p gives idd-plan the same sentence" "> $SAYS <網址> $SENT" "$(cat "$PLUGIN/skills/idd-all/SKILL.md")"
assert_eq "idd-plan reads it in Step 1 and hands it on in Step 6" "Step 1 Step 6" \
  "$(awk '/^### Step /{s=$2" "$3; sub(":","",s)} /FIRST read the Verify report/{print s}' "$PLUGIN/skills/idd-plan/SKILL.md" | paste -sd' ' -)"
mainwork() { new "$1"; echo stray >> f.txt; git commit -q -am "fix: stray (#7)"; }   # what a lost branch block leads to: commits on main
for b in "" main; do
  mainwork "wrong${b:-none}"; tuple PR attended "$b"; step 'PRC_DIR='
  assert_exit "Phase 5 with BRANCH '$b' stops" 1 "$RC"; assert_grep "… and says so" "BRANCH is '$b'" "$OUT"
  assert_eq "… origin's main did not move, and no pull request was opened" "base 0" "$(git -C "$O" log -1 --format=%s main) $(st 'len(d["pulls"])')"
done
for where in true ""; do
  new "direct$where"; tuple direct-commit attended idd/7-x; step 'PRC_DIR=' "export CLAUDE_CODE_REMOTE=$where"
  if [ "$where" = true ]; then assert_exit "Phase 5, cloud, direct-commit: refused" 1 "$RC"; assert_grep "… with what to do" "Set PATH_AXIS=PR" "$OUT"
  else assert_exit "Phase 5, local, direct-commit: nothing to do, as before" 0 "$RC"; fi
done
# spectra-scenario: meeting-issue-type / a diagnosed meeting needs no clean tree and no branch / the branch setup by the type that is known at the start
# #662: a meeting writes no code. A type that is known at the start is read before the tree is looked at
echo "cloud-session: a diagnosed meeting and the branch setup (#662)"
MEETING='## Diagnosis\n\n### Type\nmeeting\n\n### Complexity\n\nSimple\n'
meetsetup() { # name, the Diagnosis, the code the block ends with, shell code that makes the tree → runs the branch setup
  DIAG_WAS="$DIAG"; DIAG="$2"; new "meet-$1"; DIAG="$DIAG_WAS"; eval "${4:-:}"; BEFORE="$(git branch --show-current)|$(git status --porcelain)"
  tuple PR unattended ""; step 'PR-mode-only preconditions'; rm -f "$CLOUD_GH/fail"; assert_exit "$1: exit $3" "$3" "$RC"; }
asitwas() { assert_eq "… the checked-out branch, the files and the branches are as they were" "$BEFORE||${1:-main}" "$(git branch --show-current)|$(git status --porcelain)||$(git branch --format='%(refname:short)' | tr '\n' ' ' | sed 's/ $//')"; }
wip='git checkout -q -b wip; echo more >> f.txt; echo x > note.txt'
meetsetup "a meeting, on another branch with changes" "$MEETING" 0 "$wip"; asitwas "main wip"
assert_grep "… and the block says why" "→ Branch: none — #7 is a meeting" "$OUT"
meetsetup "a meeting, on the branch an earlier run left, with changes" "$MEETING" 0 'git checkout -q -b idd/7-x; echo x > note.txt'; asitwas "idd/7-x main"
assert_grep "… which is not taken for the branch of this run" "→ Branch: none — #7 is a meeting" "$OUT"
meetsetup "a meeting, on a clean default branch" "$MEETING" 0; asitwas
meetsetup "a bug, on another branch with changes" "$DIAG" 1 "$wip"; asitwas "main wip"
meetsetup "not diagnosed yet" 'a comment' 0; assert_eq "… its branch is made" idd/7-fix-the-login-crash "$(git branch --show-current)"
meetsetup "a meeting, and the comments cannot be read, with changes" "$MEETING" 1 'echo x > note.txt; echo repos/o/r/issues/7/comments > "$CLOUD_GH/fail"'; asitwas
outsider='import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["comments"]["7"][0].update(user={"login": "x", "type": "User"}, author_association="NONE"); json.dump(d, open(p, "w"))'
meetsetup "a meeting only by the Diagnosis of an outsider, with changes" "$MEETING" 1 'echo x > note.txt; python3 -I -c "$outsider" "$CLOUD_GH/state.json"'; asitwas
# spectra-scenario: meeting-issue-type / the type changes when a run without a branch diagnoses again / what a run without a branch does after the diagnosis
# The branch checked out is the user's, whatever its name is: nothing later may unwind it, delete it or implement on it
echo "cloud-session: a run whose branch setup made no branch (#662)"
retype() { python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["comments"]["7"][0]["body"]=sys.argv[2]; json.dump(d, open(p,"w"))' "$CLOUD_GH/state.json" "$(printf '%b' "$1")"; }
left='git checkout -q -b idd/7-x; echo more >> f.txt; echo x > note.txt'
mkdir -p "$W/noloop/scripts"; ln -s "$PLUGIN/scripts/"* "$W/noloop/scripts/"; rm "$W/noloop/scripts/check-ralph-loop.sh"
printf '#!/usr/bin/env bash\nexit 1\n' > "$W/noloop/scripts/check-ralph-loop.sh"; chmod +x "$W/noloop/scripts/check-ralph-loop.sh"
nobranch() { # name, shell code that makes the tree, no-loop → the branch setup of a meeting, and Step 0.6 when asked
  meetsetup "$1" "$MEETING" 0 "$2"; [ "${3:-}" = no-loop ] || return 0
  ROOT="$W/noloop"; step 'check-ralph-loop.sh'; unset ROOT
  assert_eq "… without ralph-loop it goes on as direct-commit" "0 direct-commit" "$RC $(var PATH_AXIS)"; asitwas "${4:-main}"; }
while IFS='|' read -r name tree loop branches type want; do
  case "$tree" in wip) tree="$wip" ;; left) tree="$left" ;; esac
  nobranch "$name" "$tree" "$loop" "$branches"
  case "$type" in bug) retype "$DIAG" ;; none) retype 'a comment' ;; unread) echo repos/o/r/issues/7/comments > "$CLOUD_GH/fail" ;; esac
  step '>>> no-branch-guard'; rm -f "$CLOUD_GH/fail"
  assert_exit "… the Diagnosis is '$type' then: exit $want" "$want" "$RC"; asitwas "$branches"
  [ "$want" = 0 ] || assert_grep "… saying what to do" "run /idd-all #7 again" "$OUT"
done <<'ROWS'
no branch, on main||loop|main|bug|1
no branch, on another branch with changes|wip|loop|main wip|bug|1
no branch, on idd/7-x with changes|left|loop|idd/7-x main|bug|1
no branch, on idd/7-x with changes, degraded|left|no-loop|idd/7-x main|bug|1
no branch, on another branch, degraded|wip|no-loop|main wip|bug|1
no branch, no Diagnosis then|left|loop|idd/7-x main|none|1
no branch, comments that cannot be read then|left|loop|idd/7-x main|unread|1
no branch, still a meeting|left|loop|idd/7-x main|meeting|0
no branch, still a meeting, degraded|left|no-loop|idd/7-x main|meeting|0
ROWS
for path in PR direct-commit; do
  nobranch "unwind-$path" "$left"; [ "$path" = PR ] || tuple "$path" attended idd/7-x
  step 'UW_TYPE='; assert_exit "the unwind of a run without a branch, $path: nothing to do" 0 "$RC"; asitwas "idd/7-x main"
  assert_grep "… and it says so" "this run made no branch" "$OUT"
done
# the report of that run: a commit "(#7)" on the user's branch is not one of this run, and that branch holds no manifest of it
nobranch report 'git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"'; step 'ACTION_ITEMS=""'
assert_grep "Phase 6: a run without a branch stopped at diagnosed" "#7: type=meeting" "$OUT"; refute_grep "… and implemented nothing" "implemented it as code work" "$OUT"
refute_grep "… nor kept a manifest on the branch of the user" "holds the attachment manifest" "$OUT"
# every other run passes, and an earlier run without a branch is forgotten when the next one begins
new "guard-branch"; git checkout -q -b idd/7-x; tuple PR unattended idd/7-x; step '>>> no-branch-guard'; assert_eq "a run with a branch: exit 0, silently" "0 " "$RC $OUT"
sed 's/^CWD=.*/CWD=/' "$W/vars" > "$W/v2"; mv "$W/v2" "$W/vars"; step '>>> no-branch-guard'
assert_exit "… with CWD lost it cannot be told: stops" 1 "$RC"; assert_grep "… and says where CWD stands" "→ Working in:" "$OUT"
nobranch "again-setup" ""; retype "$DIAG"; step 'PR-mode-only preconditions'; assert_exit "the next run, no meeting any more: its branch is made" 0 "$RC"
step '>>> no-branch-guard'; assert_eq "… and it goes on" "0 " "$RC $OUT"
nobranch "again-direct" ""; retype "$DIAG"; tuple direct-commit attended main; step 'the folder is settled'; step '>>> no-branch-guard'
assert_eq "the next run, direct-commit: it goes on" "0 " "$RC $OUT"
BATCH="$(awk '/^## Multi-issue batch mode/{f=1} /^## Rest mode/{f=0} f' "$ALL")"
assert_grep "a batch leaves the branch of the user where it is after a run without a branch" '印 `→ Branch: none` 的那一張（#662）也不做這兩個動作' "$BATCH"

# a branch name that would change the query or the jq program, and an existing pull request of it
odd='idd/7-x&state=all#"]|1'; new oddname; git checkout -q -b "$odd"; git commit -q --allow-empty -m "fix: x (#7)"; tuple PR attended "$odd"
step 'PRC_DIR='; assert_exit "Phase 5 with a branch named $odd" 0 "$RC"
step 'PRC_DIR='; assert_grep "… again: its pull request is found" "reusing https://github.com/o/r/pull/77" "$OUT"; assert_eq "… and stays the only one" 1 "$(st 'len(d["pulls"])')"
echo user > "$CLOUD_GH/fail"; step 'PRC_DIR='; rm "$CLOUD_GH/fail"
assert_exit "Phase 5 when GET user fails: stops" 1 "$RC"; assert_eq "… and opens no second pull request" 1 "$(st 'len(d["pulls"])')"

# a local branch of a run that stopped before its push (check-existing-work.sh answers resume)
new resume; git checkout -q -b idd/7-earlier; git commit -q --allow-empty -m "fix: half (#7)"; H=$(git rev-parse HEAD); git checkout -q main
tuple PR attended ""; step 'EW_JSON='; assert_eq "Step 0.5.1: a branch that is only in this clone → resume" resume "$(var EW_VERDICT)"
step 'PR-mode-only preconditions' 'RESUME_BRANCH=idd/7-earlier'
assert_eq "… and the branch block checks it out" "0 idd/7-earlier $H" "$RC $(git branch --show-current) $(git rev-parse HEAD)"; assert_grep "… and prints it" "→ Branch: idd/7-earlier" "$OUT"
git checkout -q main; git push -q origin "$(git commit-tree -p main -m other 'main^{tree}'):refs/heads/idd/7-earlier" 2>/dev/null
git fetch -q origin; step 'PR-mode-only preconditions' 'RESUME_BRANCH=idd/7-earlier'
assert_exit "… one that went another way on origin: stops" 1 "$RC"; assert_grep "… saying so" "have different commits" "$OUT"

# spectra-scenario: idd-pr-hitl-modes / The user has just configured the local CI gate / what the clean check of the branch setup counts
# #904: the CI gate tells the user to write .claude/.idd/local.json and takes only an untracked one, so that file is no reason to stop
echo "cloud-session: the user's own IDD configuration and the clean check (#904)"
cleancheck() { # name, the exit code wanted, shell code that makes the tree → runs the branch setup
  new "clean-$1"; : > .git/info/exclude; rm -rf .claude; mkdir -p .claude/.idd; eval "$3"; tuple PR attended ""; step 'PR-mode-only preconditions'
  assert_exit "$1: exit $2" "$2" "$RC"
  if [ "$2" = 0 ]; then assert_eq "… on the branch of the issue" idd/7-fix-the-login-crash "$(git branch --show-current)"
  else assert_eq "… and no branch was made" main "$(git branch --show-current)"; assert_grep "… because of the changes" "PR mode needs a clean working tree" "$OUT"; fi; }
LJ=.claude/.idd/local.json
cleancheck "only an untracked local.json" 0 'echo "{}" > $LJ'
assert_eq "… the file is still there, and still untracked" "?? $LJ" "$(git status --porcelain --untracked-files=all)"
cleancheck "one in a folder of the repository" 0 'mkdir -p "pkg é/.claude/.idd"; echo "{}" > "pkg é/$LJ"'
cleancheck "a local.json and another untracked file" 1 'echo "{}" > $LJ; echo x > note.txt'
cleancheck "a tracked local.json that was changed" 1 'echo "{}" > $LJ; git add -f $LJ; git commit -q -m c; git push -q origin main 2>/dev/null; echo "{ }" > $LJ'
cleancheck "a local.json in the index" 1 'echo "{}" > $LJ; git add -f $LJ'
cleancheck "another file of IDD in that folder" 1 'echo "{}" > $LJ.example'
# what the diagnosis of a meeting downloaded stays untracked: nothing commits it (#662)
ATT=.claude/.idd/attachments
cleancheck "attachments of an issue, as IDD downloads them" 0 'mkdir -p "$ATT/issue-7"; echo "{}" > $ATT/issue-7/_manifest.json; echo x > "$ATT/issue-7/a é.pdf"'
cleancheck "… and another untracked file" 1 'mkdir -p $ATT/issue-7; echo "{}" > $ATT/issue-7/_manifest.json; echo x > note.txt'
cleancheck "a tracked attachment that was changed" 1 'mkdir -p $ATT/issue-7; echo "{}" > $ATT/issue-7/_manifest.json; git add -f $ATT; git commit -q -m c; git push -q origin main 2>/dev/null; echo "{ }" > $ATT/issue-7/_manifest.json'
cleancheck "a file in the folder of the attachments, of no issue" 1 'mkdir -p $ATT/other; echo x > $ATT/other/note.txt'
cleancheck "a file whose name only ends the same" 1 'mkdir x.claude x.claude/.idd; echo "{}" > x$LJ'

# an issue number that is a pull request's
expr="$(grep -o "if .pull_request then \"pull request\" else .state end" "$ALL" | head -1)"
assert_eq "Step 0.4: an issue answers its state, a pull request says so" "open|pull request" \
  "$(printf '{"state":"open"}' | jq -r "$expr")|$(printf '{"state":"open","pull_request":{}}' | jq -r "$expr")"
# idd-issue --parent (#774)
new parent; printf 'PARENT_NUM=7\nBUNDLE_MODE=1\nRESOLVED=\n' > "$W/pv"
parent() { { cat "$W/pv"; echo "GITHUB_REPO=$1"; block 'PARENT_REPO=' "$SK/idd-issue/SKILL.md" | sed '/^# Gate 3/,$d'; echo 'echo PASSED'; } > "$W/block.sh"; OUT="$(cloud bash "$W/block.sh" 2>&1)"; }
parent o/r; assert_grep "idd-issue --parent: a parent in the same repository passes" PASSED "$OUT"; assert_eq "… over REST" "" "$(refused)"
echo repos/o/r/issues/7 > "$CLOUD_GH/fail"; parent o/r; rm "$CLOUD_GH/fail"; refute_grep "… an unreadable one is refused" PASSED "$OUT"

# every way a cloud run ends before Phase 5 keeps its commits
# spec-example: cloud-session-runtime / every early stop of a cloud run keeps its commits
echo "cloud-session: commits are kept"
MEETING='## Diagnosis\n\n### Type\nmeeting\n\n### Complexity\n\nSimple\n'
keptrow() { # name — the state after a stop: what of idd/7-x is on origin, and how many pull requests there are
  printf '%s %s' "$(git -C "$O" rev-parse -q --verify refs/heads/idd/7-x > /dev/null && { [ "$(git -C "$O" rev-parse refs/heads/idd/7-x)" = "$(git rev-parse idd/7-x)" ] && echo kept || echo other; } || echo none)" "$(st 'len(d["pulls"])')"; }
stopcase() { # name needle setup
  local where; for where in true ""; do
    DIAG_WAS="$DIAG"; [ "$3" != meeting ] && [ "$3" != unwind ] || DIAG="$MEETING"
    new "stop-$1-${where:-local}"; DIAG="$DIAG_WAS"; git checkout -q -b idd/7-x
    if [ "$3" = unwind ]; then mkdir -p .claude/.idd/attachments/issue-7; echo '{}' > .claude/.idd/attachments/issue-7/manifest.json; : > .git/info/exclude; printf '.claude/.idd/local.json\n' > .git/info/exclude
    else git commit -q --allow-empty -m "fix: x (#7)"; fi
    case "$3" in cifail) printf '{"ci":{"command":"false"}}\n' > .claude/.idd/local.json ;; cierror) printf '{"ci":{"mode":"bogus"}}\n' > .claude/.idd/local.json ;;
      comments) echo repos/o/r/issues/7/comments > "$CLOUD_GH/fail" ;; repo) echo repos/o/r > "$CLOUD_GH/fail" ;; esac
    tuple PR unattended idd/7-x; step "$2" "export CLAUDE_CODE_REMOTE=$where"; rm -f "$CLOUD_GH/fail"
    if [ -n "$where" ]; then
      assert_eq "$1, cloud: the branch is on origin, no pull request" "kept 0" "$(keptrow)"; assert_grep "… and the output says so" "pushed idd/7-x" "$OUT"
    else assert_eq "$1, local: nothing is pushed, as before" "none 0" "$(keptrow)"; refute_grep "… and nothing is said about it" "in this container" "$OUT"; fi
  done; }
stopcase "Phase 4, the issue became a meeting" 'P4_TYPE=unknown' meeting
stopcase "Phase 4.5, the CI command fails" 'GATE_RECORD=' cifail
stopcase "Phase 4.5, the gate cannot run" 'GATE_RECORD=' cierror
stopcase "Phase 5, the issue became a meeting" 'PRC_DIR=' meeting
stopcase "Phase 5, the comments cannot be read" 'PRC_DIR=' comments
stopcase "the meeting unwind, with its manifest commit" 'UW_TYPE=' unwind
assert_eq "… and the clone is back on main" main "$(git branch --show-current)"
# #904: the unwind warns of what the clean check of the next run stops at, and of nothing else
unwindleft() { # shell code that makes the tree → runs the unwind of a meeting on its empty branch
  DIAG_WAS="$DIAG"; DIAG="$MEETING"; new "left-$1"; DIAG="$DIAG_WAS"; : > .git/info/exclude; git checkout -q -b idd/7-x; eval "$2"
  tuple PR attended idd/7-x; step 'UW_TYPE='; assert_eq "the unwind, $1: back on main" "0 main" "$RC $(git branch --show-current)"; }
unwindleft "only an untracked local.json" :; refute_grep "… says nothing about it" "not clean" "$OUT"
unwindleft "another untracked file" 'echo x > note.txt'; assert_grep "… warns" "not clean after the meeting unwind" "$OUT"
assert_grep "… naming the file" "?? note.txt" "$OUT"; refute_grep "… and not local.json" "local.json" "$OUT"
unwindleft "attachments of another issue" 'mkdir -p .claude/.idd/attachments/issue-8; echo "{}" > .claude/.idd/attachments/issue-8/_manifest.json'; refute_grep "… says nothing about them" "not clean" "$OUT"
new notconf; git checkout -q -b idd/7-x; rm .claude/.idd/local.json; tuple PR unattended idd/7-x; step 'GATE_RECORD='
assert_grep "Phase 4.5, local, not configured: as before" "go to Phase 6" "$OUT"
KC="$PLUGIN/scripts/keep-commits.sh"
keep() { OUT="$(cloud bash "$KC" --cwd "$C" --issue 7 "$@" 2>/dev/null)"; RC=$?; }
for s in yes "" maybe; do
  new "sec$s"; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; keep --branch idd/7-x --security "$s"
  assert_eq "a security finding ('$s'): nothing is pushed, exit 3" "3 none 0" "$RC $(keptrow)"
  assert_grep "… and the line says where the commits are" "They exist only in this container" "$OUT"
done
tuple PR unattended idd/7-x; step '--security "$SECURITY"' 'export CLAUDE_CODE_REMOTE=true'; assert_eq "the step of the skill, SECURITY not filled in: not pushed" "none 0" "$(keptrow)"
keep --security no; assert_eq "BRANCH lost: the only branch of #7 is found" "0 kept 0" "$RC $(keptrow)"
keep --security yes; assert_eq "nothing new since: nothing to say no to" 0 "$RC"; assert_grep "… and the line says so" "has no commit that is not on origin" "$OUT"
# a refusal is remembered (PR #773 review): withheld, then an early stop, then a verify
# spec-example: cloud-session-runtime / a withheld branch stays withheld until a complete clean verify or the person clears it
p5() { tuple PR attended idd/7-x; step 'PRC_DIR=' 'export CLAUDE_CODE_REMOTE=true'; }
held() { new "$1"; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; init yes > /dev/null 2>&1; keep --branch idd/7-x --security yes
  assert_eq "… a security finding writes the session's security hold too" security "$(idd_cloud_hold_kind_now)"
  rm -f "$IDD_CLOUD_HOLD"; }   # the person checked the finding and cleared the hold; the branch's record stays
idd_cloud_hold_kind_now() { ( . "$LIB/cloud-session.sh"; idd_cloud_hold_kind ); }
whole() { python3 -I - "$CLOUD_GH/state.json" <<'PY'
import json, re, sys
d = json.load(open(sys.argv[1]))
c = d["comments"]["7"][-1]   # the report with its Codex leg: no gap
c["body_html"] = re.sub(r"<h3>Process Gaps</h3>.*", "", c["body_html"], flags=re.S).replace("Codex leg not run — cloud session (degraded: Claude-only)", "Codex")
c["body_html"] = c["body_html"].replace("<h3>Aggregate</h3>", "<p>Round check: cross-model completed; severity 0 / 0 covered</p>\n<h3>Aggregate</h3>")   # #632, #537
json.dump(d, open(sys.argv[1], "w"))
PY
}
held withheld; assert_exit "a security finding: withheld" 3 "$RC"
for s in no unverified; do keep --branch idd/7-x --security $s --repo o/r
  assert_eq "a later stop that says $s: still withheld" "3 none 0" "$RC $(keptrow)"; assert_grep "… with the reason" "withheld because of a security finding" "$OUT"; done
git commit -q --amend --allow-empty -m "fix: rewritten (#7)"; keep --branch idd/7-x --security no --repo o/r; assert_eq "an amended commit: still withheld" "3 none 0" "$RC $(keptrow)"
p5; assert_eq "Phase 5's own push honours it" "1 none 0" "$RC $(keptrow)"; assert_grep "… and says so" "withheld because of a security finding" "$OUT"
report "$(git rev-parse HEAD)" "$(git rev-parse origin/main)"; p5; assert_eq "a clean but degraded verify does not clear it" "1 none 0" "$RC $(keptrow)"
whole; git commit -q --allow-empty -m "fix: more (#7)"; p5; assert_eq "nor a complete one of an older commit" "1 none 0" "$RC $(keptrow)"
report "$(git rev-parse HEAD)" "$(git rev-parse HEAD~1)"; whole; p5; assert_eq "nor one that reviewed only the last commit" "1 none 0" "$RC $(keptrow)"
report "$(git rev-parse HEAD)" "$(git rev-parse origin/main)"; whole; p5; assert_eq "a complete clean verify of the present commit does: pushed, one pull request" "0 kept 1" "$RC $(keptrow)"
assert_eq "… and the record is gone" "" "$(git config --get-regexp iddwithheld)"
held approved; keep --branch idd/7-x --security no --person-approved "$(git rev-parse HEAD)"; assert_eq "the person approved this tip: pushed" "0 kept 0" "$RC $(keptrow)"
new unjudged; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; keep --branch idd/7-x --security unverified --repo o/r
assert_eq "no record and verify has not run: pushed" "0 kept 0" "$RC $(keptrow)"
# the tracking refs can be old: only origin knows what it has
new stale; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; git push -q origin idd/7-x 2>/dev/null; git -C "$O" update-ref -d refs/heads/idd/7-x
keep --branch idd/7-x --security no; assert_eq "the branch is gone on origin, its tracking ref is not: pushed" "0 kept 0" "$RC $(keptrow)"
new merged; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; git push -q origin HEAD:main 2>/dev/null; git update-ref refs/remotes/origin/main HEAD~1
keep --branch idd/7-x --security no; assert_eq "its tip is in origin's default branch: nothing to keep" "0 none 0" "$RC $(keptrow)"; assert_grep "… and the line says so" "has no commit that is not on origin" "$OUT"
new backtwo; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; git push -q origin idd/7-x 2>/dev/null
git branch idd/7-y; git checkout -q idd/7-y; git commit -q --allow-empty -m y; keep --security no; assert_exit "two branches of #7 and no --branch: exit 2" 2 "$RC"
for b in main idd/70-x idd/7-none; do keep --branch "$b" --security no; assert_exit "--branch $b: exit 2" 2 "$RC"; done
echo dirty >> f.txt; keep --branch idd/7-y --security no; assert_exit "pushed" 0 "$RC"; assert_grep "… and uncommitted changes are named" "not committed" "$OUT"
git commit -q -am z; git remote set-url origin "$W/nowhere/o/r.git"; keep --branch idd/7-y --security no
assert_exit "origin cannot be read: the gate stops, nothing is pushed (exit 3)" 3 "$RC"; assert_grep "… with the warning" "NOT pushed" "$OUT"
OUT="$(bash "$KC" --cwd "$C" --issue 7 --security no 2>&1)"; assert_eq "outside a cloud session: nothing, silently" "0 " "$? $OUT"

# a run without a branch that aborts (#662): the branch checked out is the user's and stays off origin, whatever BRANCH says
nobranch kept 'git checkout -q -b idd/7-x; git commit -q --allow-empty -m "wip, not for origin (#7)"'
for args in "" "--branch idd/7-x"; do keep --security unverified $args
  assert_eq "a run without a branch, '$args': the user's branch is not pushed" "0 none 0" "$RC $(keptrow)"; assert_eq "… and one line says why" "→ This run of #7 made no branch: there is nothing of it to keep." "$OUT"; done
step '--security "$SECURITY"' 'export CLAUDE_CODE_REMOTE=true'; assert_eq "… nor by the step of the skill" "none 0" "$(keptrow)"
keep --security yes; assert_eq "… a security finding still holds the session" "0 none security" "$RC $(git -C "$O" rev-parse -q --verify refs/heads/idd/7-x || echo none) $( . "$LIB/cloud-session.sh"; idd_cloud_hold_kind )"; rm -f "$IDD_CLOUD_HOLD"
( . "$LIB/no-branch-run.sh"; idd_no_branch_clear "$C" 7 ); keep --security unverified; assert_eq "… and a later run with a branch keeps its commits" "0 kept 0" "$RC $(keptrow)"
assert_grep "the abort list names that exception" '沒有 branch 的 run（#662）不 push' "$(grep '^- 雲端 session（#416）：清理之前' "$ALL")"

new lost; git checkout -q -b idd/7-x; tuple "" attended idd/7-x; step 'PRC_DIR='
assert_exit "Phase 5 without PATH_AXIS stops" 1 "$RC"; assert_grep "… and says that nothing was pushed" "nothing was pushed" "$OUT"
new base; git checkout -q -b idd/7-x; tuple PR attended idd/7-x; echo repos/o/r > "$CLOUD_GH/fail"; step 'PRC_DIR='
assert_exit "Phase 5: the default branch cannot be read: stops" 1 "$RC"; assert_eq "… and opens no pull request" 0 "$(st 'len(d["pulls"])')"

# spec-example: cloud-session-runtime / a cloud run without Spectra says at Step 0 where it will stop
new early; mkdir -p "$W/early/bin"
for t in bash env git jq python3 dirname cat; do ln -sf "$(command -v "$t")" "$W/early/bin/$t"; done; ln -sf "$W/bin/gh" "$W/early/bin/gh"
{ echo 'GITHUB_REPO=o/r'; block 'type -P spectra' | sed '/check-plugin-presence/d; /claude-plugins-official superpowers/d'; } > "$W/early.sh"
early() { OUT="$(env CLAUDE_CODE_REMOTE="$1" PATH="$W/early/bin" CLAUDE_PLUGIN_ROOT="$PLUGIN" bash --norc --noprofile "$W/early.sh" 2>&1)"; RC=$?; }
early true; assert_exit "Step 0.35, cloud, no spectra command: goes on" 0 "$RC"; assert_grep "… and says where the run will stop" "an unattended run stops at the spec preflight of Step 0.5, before anything is made" "$OUT"
refute_grep "… without naming an installer Linux does not have" "brew" "$OUT"
assert_grep "… and says an attended run can install it with npm (#742)" "An attended run offers to install Spectra's command with npm when Node.js 22.14+" "$OUT"
early ""; assert_grep "… a local session says what it said before" "Pre-empt: install the Spectra plugin/CLI" "$OUT"; refute_grep "… and nothing about a cloud session" "cloud session" "$OUT"
python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["repo"]["permissions"]["push"]=False; json.dump(d, open(p,"w"))' "$CLOUD_GH/state.json"
early true; assert_eq "… a repository you cannot write to needs no Spectra: no warning" "" "$OUT"

# spec-example: cloud-session-runtime / without Spectra the run stops with the contract's message
echo "cloud-session: the spec stage"
new spec; mkdir -p "$W/nospectra"
for t in bash env git jq python3 dirname cat; do ln -sf "$(command -v "$t")" "$W/nospectra/$t"; done; ln -sf "$W/bin/gh" "$W/nospectra/gh"
for src in "$ALL" "$PLUGIN/references/spec-wrapper.md"; do
  block 'preflight --cwd' "$src" > "$W/pf.sh"
  out="$(CLAUDE_CODE_REMOTE=true PATH="$W/nospectra" GITHUB_REPO=o/r CWD="$C" CLAUDE_PLUGIN_ROOT="$PLUGIN" bash --norc --noprofile "$W/pf.sh" 2>&1 < /dev/null)"
  assert_grep "the spec preflight of ${src##*/}: install-spectra, not an unreadable permission" "→ spec preflight: install-spectra install Spectra" "$out"
done
assert_eq "the spec preflight was not refused" "" "$(refused)"

# ── #778: what a cloud run checks before it posts or pushes (the rules of the former idd-online) ──────────────────
echo "cloud-session: checks before a post or a push (#778)"
. "$LIB/cloud-session.sh"
U=/Users; HM=/home; TP=/tmp; A=ghp_; KP=sk-; AT=@   # built here, so that this file holds none of them literally
# spec-example: cloud-session-runtime / what the mechanical privacy line prints
says() { printf '%s\n' "$1" > "$W/text"; if idd_cloud_privacy_scan "$W/text" > /dev/null; then echo none; else echo hit; fi; }
assert_eq "a home path" hit "$(says "see $U/someone/notes.md")"
assert_eq "a Linux home path" hit "$(says "in $HM/someone/x")"
assert_eq "a temporary folder" hit "$(says "log in $TP/run.log")"
assert_eq "a GitHub token" hit "$(says "${A}abcdef123456")"
assert_eq "an API key" hit "$(says "${KP}ant-api03-abcdef")"
assert_eq "a bearer value" hit "$(says 'Authorization: Bearer abc123')"
assert_eq "a URL with a password" hit "$(says "https://user:secret${AT}host.example/x")"
assert_eq "an email address" hit "$(says "write to someone${AT}example.org")"
assert_eq "a placeholder path" none "$(says "the path $U/<name>/ is not allowed")"
assert_eq "a repository path and an issue" none "$(says 'scripts/verify-gate.py in PsychQuant/issue-driven-development, Refs #752')"
assert_eq "an ordinary URL" none "$(says 'https://github.com/o/r/issues/1#issuecomment-2')"
assert_eq "a file that cannot be read is a doubt" hit "$(idd_cloud_privacy_scan "$W/none" > /dev/null && echo none || echo hit)"
grep -F 'IDD_CLOUD_PRIVACY_RE=' "$LIB/cloud-session.sh" > "$W/text"
assert_eq "the helper's own text does not set it off" none "$(idd_cloud_privacy_scan "$W/text" > /dev/null && echo none || echo hit)"

# spec-example: cloud-session-runtime / what the commit check reads
R="$W/doubts"; git_fixture_init "$R" -b main; g() { git -C "$R" "$@"; }
g commit -q --allow-empty -m base; BASE=$(g rev-parse HEAD)
doubts() { idd_cloud_commit_doubts "$R" "$BASE" HEAD > "$W/d"; echo $?; }
echo plain > "$R/p"; g add p; g commit -q -m "feat: plain (#7)"
assert_eq "a plain commit: no doubt" 0 "$(doubts)"
assert_output_grep "… the identities are listed" 'identity: t <t@example.test>' "$W/d"
echo "see $U/someone/notes" > "$R/a"; g add a; g commit -q -m one; g rm -q a; g commit -q -m two
assert_eq "what a later commit removed is a doubt" 1 "$(doubts)"
assert_output_grep "… named" "doubt: privacy line: +see $U/someone/notes" "$W/d"
BASE=$(g rev-parse HEAD)
g checkout -q -b side; echo x > "$R/s"; g add s; g commit -q -m side; g checkout -q main
g merge -q --no-ff --no-commit side > /dev/null 2>&1; echo "only in the merge $HM/x" > "$R/m"; g add m; g commit -q -m merge
assert_eq "what only a merge commit adds is a doubt" 1 "$(doubts)"; assert_output_grep "… named" "+only in the merge $HM/x" "$W/d"
BASE=$(g rev-parse HEAD); g commit -q --allow-empty -m "fix: y (#7)" -m "- notes in $HM/someone"
assert_eq "a message line that starts with a dash is read" 1 "$(doubts)"
BASE=$(g rev-parse HEAD); printf 'a\000b' > "$R/bin"; g add bin; g commit -q -m binary
assert_eq "a binary file is a doubt" 1 "$(doubts)"
assert_output_grep "… whose content is not shown" 'doubt: content not shown, open it in that commit: Binary files /dev/null and b/bin differ' "$W/d"
BASE=$(g rev-parse HEAD); printf '*.txt diff=hide\n' > "$R/.gitattributes"; g config diff.hide.textconv 'sh -c :'
echo "$U/hidden" > "$R/h.txt"; g add .gitattributes h.txt; g commit -q -m attrs
assert_eq "a diff driver of the repository does not hide a line" 1 "$(doubts)"
BASE=$(g rev-parse HEAD); mkdir -p "$R/.github/workflows"; echo 'on: push' > "$R/.github/workflows/x.yml"; g add .github; g commit -q -m ci
assert_eq "a change below .github/ is a doubt" 1 "$(doubts)"
assert_output_grep "… named" 'doubt: runs in CI once pushed: .github/workflows/x.yml' "$W/d"
BASE=$(g rev-parse HEAD); GIT_AUTHOR_EMAIL="someone${AT}example.org" g commit -q --allow-empty -m other
assert_eq "an author who is not this session's identity is a doubt" 1 "$(doubts)"
assert_output_grep "… named" "doubt: identity of someone else: t <someone${AT}example.org>" "$W/d"
BASE=$(g rev-parse HEAD); GIT_AUTHOR_EMAIL="1+me${AT}users.noreply.github.com" g commit -q --allow-empty -m own
assert_eq "this session's own noreply address is not" 0 "$(doubts)"
BASE=$(g rev-parse HEAD); GIT_AUTHOR_EMAIL="2+bot${AT}users.noreply.github.com" g commit -q --allow-empty -m tool
assert_eq "another account's noreply address is" 1 "$(doubts)"
BASE=$(g rev-parse HEAD); GIT_COMMITTER_EMAIL="noreply${AT}github.com" g commit -q --allow-empty -m web
assert_eq "nor GitHub's own noreply@github.com" 0 "$(doubts)"
for e in "noreply${AT}example.org" "x.noreply${AT}evil.example" "1+bot${AT}users.noreply.github.com.evil.example"; do
  BASE=$(g rev-parse HEAD); GIT_AUTHOR_EMAIL="$e" g commit -q --allow-empty -m other
  assert_eq "an address that only contains noreply ($e) is someone else" 1 "$(doubts)"
done
BASE=$(g rev-parse HEAD); mkdir -p "$R/.github"; printf 'x\n' > "$R/.github/a\"b	c.yml"; g add .github; g commit -q -m quoted
assert_eq "a path below .github/ that git would quote is a doubt" 1 "$(doubts)"; assert_output_grep "… named" 'doubt: runs in CI once pushed: .github/a"b' "$W/d"
BASE=$(g rev-parse HEAD); printf 'x\n' > "$R/.githubx"; g add .githubx; g commit -q -m nearby
assert_eq "a name that only starts like .github is not" 0 "$(doubts)"

# spec-example: cloud-session-runtime / where a push may go
R2="$W/origins"; git_fixture_init "$R2" -b main
oc() { git -C "$R2" remote remove origin 2>/dev/null; git -C "$R2" remote add origin "$1"; [ -z "$2" ] || git -C "$R2" remote set-url --push origin "$2"
  if idd_cloud_origin_check "$R2" o/r > "$W/oc"; then echo ok; else echo stop; fi; }
while IFS='|' read -r url push want; do
  assert_eq "origin '$url' push '$push' → $want" "$want" "$(oc "$url" "$push")"
done <<ROWS
https://github.com/o/r.git||ok
https://github.com/O/R/||ok
git${AT}github.com:o/r.git||ok
http://local_proxy${AT}127.0.0.1:43210/git/o/r||ok
http://localhost/git/o/r||ok
/srv/x/o/r.git||stop
file:///srv/x/o/r.git||stop
$W/fixture/o/r.git||ok
https://gitlab.com/o/r||stop
https://github.com.example/o/r||stop
https://github.com/o/other||stop
https://github.com/o/r|https://elsewhere.example/o/r|stop
https://github.com/o/r|/srv/x/o/other.git|stop
:o/r||stop
o/r||stop
ROWS
oc "https://user:secret${AT}elsewhere.example/o/r" "" > /dev/null; refute_grep "the reason never prints a credential of the URL" secret "$(cat "$W/oc")"
git -C "$R2" config url.https://elsewhere.example/.insteadOf https://github.com/
assert_eq "a URL that git rewrites is judged as git will use it" stop "$(oc https://github.com/o/r.git "")"

# spec-example: cloud-session-runtime / a doubt in the commits withholds the push
echo "cloud-session: the push of a cloud run (#778)"
new doubt; git checkout -q -b idd/7-x; echo "$U/someone/x" > n.txt; git add n.txt; git commit -q -m "fix: x (#7)"
keep --branch idd/7-x --security no; assert_eq "a privacy doubt in a commit: not pushed, exit 3" "3 none 0" "$RC $(keptrow)"
assert_grep "… with the line of doubt" "doubt: privacy line: +$U/someone/x" "$OUT"
keep --branch idd/7-x --security unverified; assert_eq "… and it stays withheld" "3 none 0" "$RC $(keptrow)"
p5; assert_eq "Phase 5's push honours it" "1 none 0" "$RC $(keptrow)"
keep --branch idd/7-x --security no --person-approved yes; assert_exit "--person-approved must name the commit: 'yes' is not one" 3 "$RC"
SEEN=$(git rev-parse HEAD); keep --branch idd/7-x --security no --person-approved "$SEEN"
assert_eq "the person approved this tip: pushed" "0 kept 0" "$RC $(keptrow)"
p5a() { tuple PR attended idd/7-x; step 'PRC_DIR=' "export CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED=1; PUBLISH_APPROVED=$1"; }
p5; assert_eq "Phase 5 without the approval: the gate asks again" "1 kept 0" "$RC $(keptrow)"
p5a "$SEEN"; assert_eq "Phase 5 with the approval of this commit: pushed, one pull request" "0 kept 1" "$RC $(keptrow)"
echo "$U/other/y" >> n.txt; git commit -q -am "fix: more (#7)"; p5a "$SEEN"
assert_eq "a later tip is checked and shown again: not pushed" "1 other 1" "$RC $(keptrow)"
new localcheck; git checkout -q -b idd/7-x; echo "$U/someone/x" > n.txt; git add n.txt; git commit -q -m "fix: x (#7)"
OUT="$(bash "$KC" --cwd "$C" --issue 7 --check yes --branch idd/7-x --repo o/r 2>&1)"
assert_eq "locally the check reads no commit, as before" "0 " "$? $OUT"
new elsewhere; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; git remote set-url origin "$W/elsewhere/x/y.git"
keep --branch idd/7-x --security no --repo o/r; assert_eq "origin names another repository: not pushed, exit 3" 3 "$RC"; assert_grep "… saying so" "another repository" "$OUT"
p5; assert_exit "… nor by Phase 5" 1 "$RC"
new tags; git config push.followTags true; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; git tag -a -m t t1
keep --branch idd/7-x --security no
assert_eq "push.followTags set: the branch is pushed, the tag is not" "0 kept 0 " "$RC $(keptrow) $(git -C "$O" tag -l)"
git commit -q --allow-empty -m "fix: y (#7)"; git tag -a -m t t2; p5
assert_eq "… nor by Phase 5's push" "0 kept 1 " "$RC $(keptrow) $(git -C "$O" tag -l)"
assert_eq "Phase 5 pushes the branch without tags and submodules" 1 \
  "$(grep -cF 'git -C "$CWD" push --no-follow-tags --recurse-submodules=no -u origin "$BRANCH"' "$ALL")"

# spectra-scenario: gh-egress-call-sites / The summary of a pull request holds code spans / the text the model writes reaches the pull request as it stands
# #892: the three texts of Phase 5 the model fills in, filled in with what a shell would run or replace. A marker file
# says that something ran; the pull request says whether every character arrived.
echo "cloud-session: the text of the pull request the model writes (#892)"
cat > "$W/model-summary" <<'MODEL'
- `touch ran1` replaces "$(touch ran2)", ${HOME} and $PATH_AXIS; it doesn't touch \`x\` or C:\new (one parenthesis
- a second line with 100% of `$N`
MODEL
printf '%s\n' '#8 `touch ran3` $(touch ran4)' > "$W/model-related"; printf '%s\n' 'Crash in `touch ran5` of $(touch ran6) "x"' > "$W/model-title"
python3 -I - "$ALL" "$W/filled.md" "$W/model-summary" "$W/model-related" "$W/model-title" <<'PY'
import sys
text = open(sys.argv[1], encoding="utf-8").read()
for mark, path in zip(("{從 issue title + diagnosis 的 Strategy 摘要}", "{若有 follow-up issues,列出 #N #M ...}", "{issue 的標題}"), sys.argv[3:]):
    if text.count(mark) != 1:
        sys.exit("the placeholder is not there once: " + mark)
    text = text.replace(mark, open(path, encoding="utf-8").read().rstrip("\n"))
open(sys.argv[2], "w", encoding="utf-8").write(text)
PY
assert_exit "the three placeholders of Phase 5 are there, once each" 0 $?
mkdir -p "$W/eg/scripts"; ln -s "$PLUGIN/scripts/"* "$W/eg/scripts/"; rm "$W/eg/scripts/gh-egress.sh"
# a local run writes through the gh porcelain, which the stand-in refuses: what the wrapper was given is read instead
cat > "$W/eg/scripts/gh-egress.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$@" > "$W/egress-args"
echo https://github.com/o/r/pull/78
EOF
sent() { # cloud|local text → yes when that text of the model is in the pull request, every character of it
  python3 -I - "$1" "$W/model-$2" "$CLOUD_GH/state.json" "$W/egress-args" <<'PY'
import json, sys
where, text, state, args = sys.argv[1:]
if where == "cloud":
    got = "".join(p["title"] + "\n" + p["body"] for p in json.load(open(state, encoding="utf-8"))["pulls"])
else:
    got = open(args, encoding="utf-8").read()
want = open(text, encoding="utf-8").read().rstrip("\n") + (" (#7)" if text.endswith("title") else "")   # the block adds the number
print("yes" if want in got else "no")
PY
}
modeltext() { # cloud|local shell → runs Phase 5 with the texts filled in
  local all_was="$ALL" t; new "text-$1-${2%% *}"; : > "$W/egress-args"
  git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; tuple PR unattended idd/7-x
  ALL="$W/filled.md"; SH="$2"; [ "$1" = cloud ] || ROOT="$W/eg"
  step 'PRC_DIR=' "$([ "$1" = local ] || echo 'export CLAUDE_CODE_REMOTE=true')"
  ALL="$all_was"; SH=bash; unset ROOT
  assert_exit "$1, $2: Phase 5 opens the pull request" 0 "$RC"
  assert_eq "$1, $2: nothing in the texts ran" "" "$(find "$C" -name 'ran[0-9]' | sort | tr '\n' ' ')"
  for t in summary related title; do assert_eq "$1, $2: the $t arrives as it was written" yes "$(sent "$1" "$t")"; done
}
for sh in bash "zsh -f"; do
  command -v "${sh%% *}" > /dev/null 2>&1 || continue
  modeltext cloud "$sh"; modeltext local "$sh"
done

# spec-example: cloud-session-runtime / what a cloud run checks at the start
echo "cloud-session: the start of a cloud run (#778)"
startcase() { # attended|unattended [value of CLAUDE_CODE_REMOTE] → runs the block
  tuple PR "$1" ""; step '>>> cloud-start' "export CLAUDE_CODE_REMOTE=${2-true}"; }
outside() { python3 -I - "$CLOUD_GH/state.json" "$1" <<'PYX'
import json, sys
d = json.load(open(sys.argv[1]))
c = dict(d["comments"]["7"][0], id=9, user={"login": "a-bot", "type": "Bot"}, author_association=sys.argv[2])
d["comments"]["7"].append(c); json.dump(d, open(sys.argv[1], "w"))
PYX
}
new start1; startcase unattended; assert_exit "issue and comments by members, push access, origin on GitHub: goes on" 0 "$RC"
outside NONE; startcase unattended; assert_exit "a comment by an outsider, unattended: stops" 1 "$RC"; assert_grep "… naming the login" "a-bot" "$OUT"
startcase attended; assert_exit "… attended: goes on" 0 "$RC"; assert_grep "… saying that every text is shown first" "show-first" "$OUT"
startcase unattended ""; assert_eq "… locally: nothing, as before" "0 " "$RC $OUT"
new start2; echo repos/o/r/issues/7/comments > "$CLOUD_GH/fail"; startcase unattended; rm "$CLOUD_GH/fail"
assert_exit "authors that cannot be read count as outside" 1 "$RC"
new start3; python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["repo"]["permissions"]["push"]=False; json.dump(d, open(p,"w"))' "$CLOUD_GH/state.json"
startcase attended; assert_exit "no push access: stops" 1 "$RC"; assert_grep "… saying why" "cannot push" "$OUT"
new start4; git remote set-url --push origin "$W/elsewhere/x/y.git"; startcase attended; assert_exit "a push URL to another repository: stops" 1 "$RC"

# spec-example: cloud-session-runtime / a doubtful premise stops a cloud run after the diagnosis
echo "cloud-session: the premise (#778)"
premise() { # score|none [interaction] [value of CLAUDE_CODE_REMOTE] → runs the block on a Diagnosis that gives that score
  DIAG_WAS="$DIAG"; [ "$1" = none ] || DIAG="$DIAG\n### Premise\n- **Premise**: $1 — because\n"
  new "premise$1${3-c}"; DIAG="$DIAG_WAS"; tuple PR "${2:-unattended}" idd/7-x; step '>>> cloud-premise' "export CLAUDE_CODE_REMOTE=${3-true}"; }
premise 2; assert_exit "premise 2 of 6: goes on" 0 "$RC"
premise 4; assert_exit "premise 4 of 6: stops at diagnosed" 1 "$RC"; assert_grep "… saying so" "stop at diagnosed" "$OUT"
premise none; assert_exit "no premise score: goes on" 0 "$RC"; assert_grep "… saying so" "no readable premise" "$OUT"
premise 5 unattended ""; assert_eq "… locally: nothing, as before" "0 " "$RC $OUT"
new premisemember; tuple PR unattended idd/7-x   # #1029: a later Diagnosis by another member, which gives 5 of 6
python3 -I - "$CLOUD_GH/state.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); c = d["comments"]["7"][0]
d["comments"]["7"].append(dict(c, id=9, user={"login": "mate", "type": "User"}, author_association="MEMBER",
                               body=c["body"] + "\n### Premise\n- **Premise**: 5 — because\n"))
json.dump(d, open(sys.argv[1], "w"))
PY
member() { python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["permissions"]={"mate": sys.argv[2]}; json.dump(d, open(p,"w"))' "$CLOUD_GH/state.json" "$1"
  step '>>> cloud-premise' 'export CLAUDE_CODE_REMOTE=true'; }
member write; assert_exit "a later Diagnosis by a member who can write: its premise counts" 1 "$RC"
member read; assert_exit "… by one who can only read: it does not" 0 "$RC"
new premisefail; echo repos/o/r/issues/7/comments > "$CLOUD_GH/fail"; tuple PR unattended idd/7-x
step '>>> cloud-premise' 'export CLAUDE_CODE_REMOTE=true'; rm "$CLOUD_GH/fail"
assert_exit "comments that cannot be read: stops" 1 "$RC"

# spec-example: cloud-session-runtime / when the texts are shown first
sed -n '/^\*\*雲端 session 的先看清單/,/^\*\*不在清單上/p' "$ALL" | grep -E '^[0-9]+\. ' > "$W/list"
assert_eq "the list says it is closed at seven" 1 "$(grep -c '這是封閉列舉，只有這七項' "$ALL")"
assert_eq "it has seven rows" 7 "$(grep -c . "$W/list")"
n=0
while IFS= read -r words; do
  n=$((n + 1)); assert_eq "row $n is about: $words" "$n" "$(grep -F -- "$words" "$W/list" | head -1 | cut -d. -f1)"
done <<'ROWS'
使用者說過要先看
隱私檢查有疑慮
不是 OWNER、MEMBER、COLLABORATOR
`no behaviour change`
`.github/`
`pr-check` 回 `ask`
執行環境自己的規則
ROWS
assert_eq "every row says what it holds back" 7 "$(grep -c '擋' "$W/list")"


# ── #778 fix 1: the scans fail closed, the hold, and the one publish gate ─────────────────────────────────────────────
echo "cloud-session: scans, the hold and the publish gate (#778 fix 1)"
# spec-example: cloud-session-runtime / a scan that cannot run is a doubt
printf 'plain\n' > "$W/text"
# spec-example: cloud-session-runtime / a failed scan is an error that no approval releases
assert_eq "a pattern grep cannot use (exit 2) is an error of the scan (2), not a hit (1)" 2 "$(_idd_cloud_grep '(' "$W/text" > /dev/null; echo $?)"
assert_eq "… and a file that cannot be read too" 2 "$(_idd_cloud_grep 'x' "$W/none" > /dev/null; echo $?)"
assert_eq "the secret scan finds a token" hit "$(printf '%s\n' "${A}abcdef123456" > "$W/text"; idd_cloud_secret_scan "$W/text" > /dev/null && echo none || echo hit)"
assert_eq "… and not an email address" none "$(printf 'a%sb.example\n' "$AT" > "$W/text"; idd_cloud_secret_scan "$W/text" > /dev/null && echo none || echo hit)"
# spectra-scenario: cloud-session-runtime / a template describes a risk / a key prefix inside an English word
# Freeze the two original lines. Moving or rewording the templates must not remove these cases. Words and keys are put
# together from $KP, so that a cloud session with an older version of the check can still publish this file.
plan_text="{列出 ri${KP}sensitive boundary 怎麼 mitigate。例：concurrency → serial execution / migration → idempotent / save-durability → atomic rename / etc.}"
diagnosis_text="- **觸及 ri${KP}sensitive 邊界** — concurrency、migrations、backward-compat shims、security-critical paths、save-durability、ordering semantics、atomic operations、irreversible side effects"
sample_key="${KP}ant-api03-abcdef"; vendor_key="${KP}ant-api03-AbCdEf0123-AbCdEf0123-AbCdEf0123"; plain_key="${KP}AbCdEf0123456789AbCdEf01"
other_key="${KP}other-AbCdEf0123456789AbCdEf01"   # the word of a vendor the check does not know
for scan in idd_cloud_secret_scan idd_cloud_privacy_scan; do
  for prose in "$plan_text" "$diagnosis_text" "fix: parent-process order" "ta${KP}list-item" \
      "asteri${KP}separated lists, kio${KP}settings and di${KP}internationalization" \
      "ri${KP}or-benefit-assessment, de${KP}proj-settings-page and ta${KP}admin-panel-sorts-by-date" \
      "idd/12-ri${KP}sensitive-boundary-text-of-the-two-templates-in-the-plan"; do
    printf '%s\n' "$prose" > "$W/text"
    result="$("$scan" "$W/text")"; rc=$?
    assert_eq "$scan accepts ordinary text ($prose)" "0 " "$rc $result"
  done
  for line in "$sample_key" "key=$sample_key" "金鑰$sample_key" "Ä$sample_key" "one\\n$sample_key" "$plan_text ($sample_key)" "$diagnosis_text ${A}abcdef123456"; do
    printf '%s\n%s\n' "$plan_text" "$line" > "$W/text"
    result="$("$scan" "$W/text")"; rc=$?
    assert_eq "$scan still prints only the line with the key" "1 2:$line" "$rc $result"
  done
  "$scan" "$W/missing-text" >/dev/null
  assert_exit "$scan fails closed on unreadable input" 2 $?
done
# spectra-scenario: cloud-session-runtime / a key stands right behind other text / what may stand right before a key
UTF8="$(locale -a 2> /dev/null | grep -iE '^(C|en_US)\.utf-?8$' | head -1)"
behind() { # what it is, the text right before the key → both scans print all three keys, in the C and in a UTF-8 locale
  local scan loc result rc
  printf '%s\n' "$plan_text" "$2$vendor_key" "$2$plain_key" "$2$other_key" > "$W/text"
  for scan in idd_cloud_secret_scan idd_cloud_privacy_scan; do for loc in C "${UTF8:-C.UTF-8}"; do
    result="$(export LC_ALL="$loc"; "$scan" "$W/text")"; rc=$?
    assert_eq "$scan ($loc): a key right behind $1" "1 2:$2$vendor_key"$'\n'"3:$2$plain_key"$'\n'"4:$2$other_key" "$rc $result"
  done; done
}
behind 'a literal \n' 'one\n'
behind 'a literal \t' 'one\t'
behind 'a literal \r\n' 'one\r\n'
behind 'the color code of a terminal' $'\033[32m'
behind 'an encoded equals sign (%3D)' 'url?key%3D'
behind 'an encoded equals sign (\u003d)' 'key\u003d'
behind 'an encoded colon (\x3A)' 'key\x3A'
behind 'a name that ends in a consonant' 'TOKEN'
behind 'a byte that is no valid UTF-8' $'caf\351'
# behind a vowel letter only the two long forms count
behind 'an encoded colon (\u003a)' 'key\u003a'
behind 'an encoded line break (%0A)' 'one%0A'
behind 'a name that ends in a vowel' 'the_value'
# spectra-scenario: cloud-session-runtime / a key stands right behind other text / the lengths of the two long forms
secret() { printf '%s\n' "$1" > "$W/text"; if idd_cloud_secret_scan "$W/text" > /dev/null; then echo none; else echo hit; fi; }
chars32=Ab-3Ab-3Ab-3Ab-3Ab-3Ab-3Ab-3Ab-3
for vendor in ant proj svcacct admin or-v1 lf; do
  assert_eq "behind a vowel: $vendor and 32 characters are a key, 31 are not" "hit none" \
    "$(secret "value$KP$vendor-$chars32") $(secret "value$KP$vendor-${chars32%?}")"
done
assert_eq "behind a vowel: 24 letters and digits in a row are a key, 23 are not, nor 32 characters with hyphens" "hit none none" \
  "$(secret "value$plain_key") $(secret "value${plain_key%?}") $(secret "value$KP$chars32")"
assert_eq "… the 24 count behind a word that is no listed vendor too, and with more of the key behind them, 23 do not" "hit hit none" \
  "$(secret "value$other_key") $(secret "value$other_key-end") $(secret "value${other_key%?}")"
# spectra-scenario: cloud-session-runtime / a key stands right behind other text / a key in a file with bytes that are no text
RB="$W/bytes"; git_fixture_init "$RB" -b main; git -C "$RB" commit -q --allow-empty -m base; BB=$(git -C "$RB" rev-parse HEAD)
commitbytes() { git -C "$RB" add -A; git -C "$RB" commit -q -m bytes; idd_cloud_commit_doubts "$RB" "$BB" HEAD > "$W/d"; RC=$?; BB=$(git -C "$RB" rev-parse HEAD); }
for loc in C "${UTF8:-C.UTF-8}"; do
  printf 'caf\351%s\n' "$vendor_key" > "$RB/latin-$loc"; LC_ALL="$loc" commitbytes
  assert_eq "($loc) an added line with a byte that is no valid UTF-8 and a key is a secret" "1 doubt: secret: +caf$vendor_key" "$RC $(head -1 "$W/d" | LC_ALL=C tr -d '\351')"
done
# git calls a file text when its first 8000 bytes hold no NUL; "a" stands before "b" in the difference
{ printf '%09000d\n' 0; printf 'x\000y\n'; } > "$RB/a"; echo "$vendor_key" > "$RB/b"; commitbytes
assert_eq "a NUL byte far down in one file does not hide the key in the next" "1 doubt: secret: +$vendor_key" "$RC $(head -1 "$W/d")"
printf 'x\000y %s\n' "$sample_key" > "$W/text"; result="$(idd_cloud_secret_scan "$W/text" 2>&1)"; rc=$?
assert_eq "a key on the line of a NUL byte is printed, and nothing besides it" "1 1:xy $sample_key" "$rc $result"
# spectra-scenario: cloud-session-runtime / a comment is posted / a key and ordinary prose in a comment
new comment989
say() { CLAUDE_CODE_REMOTE=true bash "$PLUGIN/scripts/gh-egress.sh" comment 7 --repo o/r --body "$1" --scrub-attested light > /dev/null 2>&1; echo "$? $(st 'len(d["comments"]["7"])') $(idd_cloud_hold_kind)"; }
assert_eq "a comment of ordinary prose is posted, without a hold" "0 2 none" "$(say "$plan_text")"
assert_eq "… with a key behind a literal line break it is refused" "16 2 none" "$(say "$plan_text\\n$sample_key")"
# spec-example: cloud-session-runtime / a submodule is read from the raw difference
R3="$W/subm"; git_fixture_init "$R3" -b main; git -C "$R3" commit -q --allow-empty -m base; SB=$(git -C "$R3" rev-parse HEAD)
git -C "$R3" update-index --add --cacheinfo "160000,$SB,vendor/lib"; git -C "$R3" commit -q -m "add a gitlink"
idd_cloud_commit_doubts "$R3" "$SB" HEAD > "$W/d"; assert_eq "a gitlink (mode 160000) is a doubt" 1 $?
assert_output_grep "… named as a submodule" "doubt: submodule" "$W/d"
# spec-example: cloud-session-runtime / the hold of a cloud session
rm -f "$IDD_CLOUD_HOLD"
assert_eq "no hold file: none" none "$(idd_cloud_hold_kind)"
idd_cloud_hold_set show-first "an outsider"; assert_eq "set show-first" show-first "$(idd_cloud_hold_kind)"
idd_cloud_hold_set security "a finding"; idd_cloud_hold_set show-first "later"; assert_eq "security is never lowered" security "$(idd_cloud_hold_kind)"
idd_cloud_hold_clear 2> /dev/null; assert_eq "… nor cleared without the person" security "$(idd_cloud_hold_kind)"
idd_cloud_hold_clear security; assert_eq "… cleared when the person says so" none "$(idd_cloud_hold_kind)"
echo nonsense > "$IDD_CLOUD_HOLD"; assert_eq "a file that cannot be read is security" security "$(idd_cloud_hold_kind)"; rm -f "$IDD_CLOUD_HOLD"

# spec-example: cloud-session-runtime / what the publish gate lets out
PG="$PLUGIN/scripts/publish-gate.sh"
gate() { OUT="$(CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED="${PG_ATT:-}" bash "$PG" --cwd "$C" --issue 7 --branch idd/7-x --repo o/r "$@" 2>&1)"; RC=$?; }
onorigin() { git -C "$O" rev-parse -q --verify refs/heads/idd/7-x 2>/dev/null || echo none; }
# spectra-scenario: cloud-session-runtime / the gate scans both commits and pull requests / a key and ordinary prose at the publish gate
for where in prose message addition title body; do
  new "boundary-$where"; git checkout -q -b idd/7-x
  message="$plan_text"; addition="$diagnosis_text"; title="$diagnosis_text"; body="$plan_text"
  case "$where" in
    message) message="$message $sample_key" ;;
    addition) addition="$addition %3A$other_key" ;;
    title) title="$title $sample_key" ;;
    body) body="$body $sample_key" ;;
  esac
  printf '%s\n' "$addition" > notes; git add notes; git commit -q -m "$message"
  printf '%s\n' "$title" > "$W/pt"; printf '%s\n' "$body" > "$W/pb"; tip=$(git rev-parse HEAD)
  gate --sha "$tip" --title-file "$W/pt" --body-file "$W/pb" --push yes
  if [ "$where" = prose ]; then
    assert_eq "ordinary prose in all four places passes without a hold" "0 none $tip" "$RC $(idd_cloud_hold_kind) $(onorigin)"
  else
    assert_eq "a key in the $where holds the session and stops the push" "3 security none" "$RC $(idd_cloud_hold_kind) $(onorigin)"
    assert_eq "… the branch is withheld at that commit" "$tip" "$(git config --local --get branch.idd/7-x.iddwithheld)"
  fi
done
new latin989; git checkout -q -b idd/7-x; printf 'caf\351%s\n' "$vendor_key" > notes; git add notes; git commit -q -m "feat: notes (#7)"
LC_ALL="${UTF8:-C.UTF-8}" gate --sha "$(git rev-parse HEAD)" --push yes; OUT="$(printf '%s\n' "$OUT" | LC_ALL=C tr -d '\351')"
assert_eq "a key in a line that is no valid UTF-8 holds the session too" "3 security none $(git rev-parse HEAD)" "$RC $(idd_cloud_hold_kind) $(onorigin) $(git config --local --get branch.idd/7-x.iddwithheld)"
assert_grep "… and the line is shown" "doubt: secret: +caf$vendor_key" "$OUT"
new pg1; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: one (#7)"; S1=$(git rev-parse HEAD)
gate --sha "$S1" --push yes; assert_eq "the frozen commit, the branch's tip, is pushed" "0 $S1" "$RC $(onorigin)"
# spec-example: cloud-session-runtime / the frozen commit is the branch's tip
git commit -q --allow-empty -m "fix: two (#7)"
gate --sha "$S1" --push yes; assert_eq "the branch moved past the frozen commit: stop, nothing new pushed" "2 $S1" "$RC $(onorigin)"
gate --sha "$S1" --branch idd/7-none --push yes; assert_exit "… a branch that is not there: stop" 2 "$RC"
OUT="$(bash "$PG" --cwd "$C" --issue 7 --branch idd/7-x --repo o/r --sha "$S1" 2>&1)"; assert_exit "outside a cloud session it refuses" 64 $?
new pg2; git checkout -q --orphan idd/7-x; git rm -q -rf . > /dev/null; echo "${A}abcdefghijkl0123" > t.txt; git add t.txt; git commit -q -m "fix: orphan (#7)"
gate --sha "$(git rev-parse HEAD)" --push yes; assert_eq "an orphan branch (no merge-base with the default branch) stays local" "2 none" "$RC $(onorigin)"
tuple PR unattended idd/7-x; step 'PRC_DIR=' 'export CLAUDE_CODE_REMOTE=true'
assert_eq "… also through Phase 5: no push, no pull request" "1 none 0" "$RC $(onorigin) $(st 'len(d["pulls"])')"
new pg3; git checkout -q -b idd/7-x; echo "key ${A}abcdefghijkl0123" > t.txt; git add t.txt; git commit -q -m "fix: t (#7)"; S3=$(git rev-parse HEAD)
gate --sha "$S3" --person-approved "$S3" --push yes; assert_eq "a credential in a commit is never released, approved or not" "3 none" "$RC $(onorigin)"
assert_grep "… saying so" "never published" "$OUT"
# spec-example: cloud-session-runtime / a credential the gate finds holds the session
assert_eq "… and the session's security hold is written, so gh-egress posts nothing" security "$(idd_cloud_hold_kind)"
rm -f "$IDD_CLOUD_HOLD"
printf 'title\n' > "$W/pt"; printf 'token %sabcdefghijkl0123\n' "$A" > "$W/pb"; git config --local --unset-all branch.idd/7-x.iddwithheld
git checkout -q main; git checkout -q -b idd/7-y; git commit -q --allow-empty -m "fix: y (#7)"; SY=$(git rev-parse HEAD)
gate --sha "$SY" --branch idd/7-y --title-file "$W/pt" --body-file "$W/pb"
assert_eq "a credential in the pull request text: refused, and the security hold written" "3 security" "$RC $(idd_cloud_hold_kind)"
rm -f "$IDD_CLOUD_HOLD"
new pg4; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; S4=$(git rev-parse HEAD)
echo repos/o/r > "$CLOUD_GH/fail"; gate --sha "$S4" --push yes; rm "$CLOUD_GH/fail"
assert_eq "the default branch cannot be confirmed: stop, nothing guessed" "2 none" "$RC $(onorigin)"
idd_cloud_hold_set security "a finding"; gate --sha "$S4" --person-approved "$S4" --push yes
assert_eq "a security hold: nothing is pushed, approved or not" "3 none" "$RC $(onorigin)"; idd_cloud_hold_clear security
idd_cloud_hold_set show-first "an outsider"; gate --sha "$S4" --push yes; assert_eq "a show-first hold, unattended: not pushed" "3 none" "$RC $(onorigin)"
PG_ATT=1; gate --sha "$S4" --push yes; assert_eq "… attended, not approved: not pushed" "3 none" "$RC $(onorigin)"
gate --sha "$S4" --person-approved "$S4" --push yes; assert_eq "… attended, this commit approved: pushed" "0 $S4" "$RC $(onorigin)"
PG_ATT=; idd_cloud_hold_clear
printf 'title\n' > "$W/pt"; printf 'see %s/someone\n' "$U" > "$W/pb"
gate --sha "$S4" --title-file "$W/pt" --body-file "$W/pb" --shown "$(idd_cloud_shown_sum "$W/pt" "$W/pb")"
# spec-example: cloud-session-runtime / nothing is approved in an unattended session
assert_exit "unattended: --shown does not count, the doubt in the text stops" 3 "$RC"
PG_ATT=1
gate --sha "$S4" --title-file "$W/pt" --body-file "$W/pb"; assert_exit "a privacy doubt in the pull request text: refused" 3 "$RC"
bodysum() { python3 -I -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$1"; }
gate --sha "$S4" --title-file "$W/pt" --body-file "$W/pb" --shown "$(bodysum "$W/pb")"
assert_exit "… --shown of the body alone does not count" 3 "$RC"
gate --sha "$S4" --title-file "$W/pt" --body-file "$W/pb" --shown "$(idd_cloud_shown_sum "$W/pt" "$W/pb")"
assert_exit "… shown the title and the body: allowed" 0 "$RC"
printf 'see %s/someone\n' "$U" > "$W/pt"; printf 'clean body\n' > "$W/pb"
gate --sha "$S4" --title-file "$W/pt" --body-file "$W/pb" --shown "$(bodysum "$W/pb")"
assert_exit "a privacy line in the title is not released by a --shown of the body" 3 "$RC"
gate --sha "$S4" --title-file "$W/pt" --body-file "$W/pb" --shown "$(idd_cloud_shown_sum "$W/pt" "$W/pb")"
assert_exit "… only by one of the title and the body" 0 "$RC"
PG_ATT=
assert_eq "the gate writes its scratch file with mktemp" 0 "$(grep -c 'publish-gate\.\$\$' "$PG")"
# spec-example: cloud-session-runtime / nothing is approved in an unattended session
new unatt; git checkout -q -b idd/7-x; echo "see $U/x" > n.txt; git add n.txt; git commit -q -m "fix: x (#7)"; SU=$(git rev-parse HEAD)
gate --sha "$SU" --person-approved "$SU" --push yes; assert_eq "the gate, unattended, with an approval of the tip: not pushed" "3 none" "$RC $(onorigin)"
OUT="$(CLAUDE_CODE_REMOTE=true bash "$KC" --cwd "$C" --issue 7 --branch idd/7-x --security no --person-approved "$SU" 2>/dev/null)"
assert_eq "keep-commits, unattended, with an approval of the tip: not pushed" "3 none" "$? $(onorigin)"
# spec-example: cloud-session-runtime / a failed scan is an error that no approval releases (gate)
mkdir -p "$W/gitfail"; REALGIT=$(command -v git)
mkgit() { printf '#!/bin/sh\nfor a in "$@"; do case "$a" in *"%s"*) exit 128 ;; esac; done\nexec "%s" "$@"\n' "$1" "$REALGIT" > "$W/gitfail/git"; chmod +x "$W/gitfail/git"; }
gitfail_gate() { OUT="$(PATH="$W/gitfail:$PATH" CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED=1 bash "$PG" --cwd "$C" --issue 7 --branch idd/7-x --repo o/r "$@" 2>&1)"; RC=$?; }
new scanerr; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; SE=$(git rev-parse HEAD)
mkgit '--raw'; gitfail_gate --sha "$SE" --person-approved "$SE" --push yes
assert_eq "git log fails: an error, not released by an approval of this commit" "2 none" "$RC $(onorigin)"; assert_grep "… named as an error" "doubt: error:" "$OUT"
mkgit '%an <%ae>'; gitfail_gate --sha "$SE" --push yes
assert_eq "the authors' git log fails (it was hidden by sort before): an error, not pushed" "2 none" "$RC $(onorigin)"
# spec-example: cloud-session-runtime / a security finding holds the session before anything else
new secfirst; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; git push -q origin idd/7-x 2>/dev/null
keep --branch idd/7-x --security yes; assert_eq "--security yes on a branch already on origin: the hold is written all the same" "0 security" "$RC $(idd_cloud_hold_kind)"
rm -f "$IDD_CLOUD_HOLD"; keep --branch idd/7-none --security yes
assert_eq "… and when the branch is not there" security "$(idd_cloud_hold_kind)"; rm -f "$IDD_CLOUD_HOLD"
# spec-example: cloud-session-runtime / Phase 5 stops on any answer of the withheld check but 0
mkdir -p "$W/kc2/scripts"; ln -s "$PLUGIN/scripts/"* "$W/kc2/scripts/"; rm "$W/kc2/scripts/keep-commits.sh"
printf '#!/usr/bin/env bash\necho "the check could not run"; exit 2\n' > "$W/kc2/scripts/keep-commits.sh"
new kc2; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"
ROOT="$W/kc2"; tuple PR attended idd/7-x; step 'PRC_DIR=' 'export CLAUDE_CODE_REMOTE=true'; unset ROOT
assert_eq "keep-commits --check exits 2: Phase 5 stops, nothing pushed, no pull request" "1 none 0" "$RC $(onorigin) $(st 'len(d["pulls"])')"
# spec-example: cloud-session-runtime / a doubt in the commits withholds the push (approvals)
new apprsec; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"
keep --branch idd/7-x --security yes --person-approved "$(git rev-parse HEAD)"
assert_eq "--security yes with an approval of the tip: not pushed, the security hold written" "3 none security" "$RC $(onorigin) $(idd_cloud_hold_kind)"
rm -f "$IDD_CLOUD_HOLD"; git config --local --unset-all branch.idd/7-x.iddwithheld
new approther; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: w (#7)"; git commit -q --allow-empty -m "fix: x (#7)"
keep --branch idd/7-x --security "" --person-approved "$(git rev-parse HEAD~1)"
assert_eq "an approval of another commit does not count (the step was not told about security): not pushed" "3 none" "$RC $(onorigin)"
# spec-example: cloud-session-runtime / a security finding holds every post of the session
new sechold; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; keep --branch idd/7-x --security yes
assert_eq "keep-commits with a security finding writes the session's security hold" security "$(idd_cloud_hold_kind)"
printf '## Verify: #7\n\n**FAIL** — 1 blocking\n' > "$W/vr"
OUT="$(CLAUDE_CODE_REMOTE=true bash "$PLUGIN/scripts/gh-egress.sh" comment 7 --repo o/r --body-file "$W/vr" --scrub-attested light 2>&1)"
assert_eq "… and the Verify report is not posted" "17 1" "$? $(st 'len(d["comments"]["7"])')"
idd_cloud_hold_clear security
# spec-example: cloud-session-runtime / pr-check asks before the push
new ask; git checkout -q -b idd/7-x; git commit -q --allow-empty -m "fix: x (#7)"; mkdir -p .github; echo '* @someone' > .github/CODEOWNERS
git add .github; git commit -q -m "chore: owners (#7)"; git push -q origin HEAD:main 2>/dev/null; git fetch -q origin
tuple PR unattended idd/7-x; step 'PRC_DIR=' 'export CLAUDE_CODE_REMOTE=true'
assert_eq "pr-check asks (CODEOWNERS), unattended: nothing pushed, no pull request" "1 none 0" "$RC $(onorigin) $(st 'len(d["pulls"])')"
assert_grep "… saying so" "nothing was pushed and no PR opened" "$OUT"

assert_output_grep "idd-verify writes the security hold before it posts a report in a cloud session" 'idd_cloud_hold_set security' "$SK/idd-verify/SKILL.md"
assert_output_grep "idd-all: an outward action the flow does not list is asked (attended) or not done (unattended)" '這一節與上面兩張表都沒有列出的對外動作**：attended 用 AskUserQuestion 問；unattended 不做' "$ALL"
assert_output_grep "idd-all: the Undo list names every outward action, approved ones too" '列出這次的**每一個**對外動作（沒有先問就做的，與人同意之後做的都列）' "$ALL"
# spec-example: cloud-session-runtime / the Current Status of a cloud run is replaced only where its end is known
SPL="$PLUGIN/scripts/lib/current_status_splice.py"
splice() { printf '%s' "$1" | IDD_NEW_STATUS=$'---\n\n## Current Status\n\nnew\n' python3 -I -B "$SPL" > "$W/sp" 2>/dev/null; echo $?; }
assert_eq "Current Status at the end: replaced" 0 "$(splice $'## Problem\n\nx\n\n## Current Status\n\nold\n')"
assert_eq "a ## heading after it (someone else's text): not changed" 3 "$(splice $'## Problem\n\nx\n\n## Current Status\n\nold\n\n## Other\n\nmine\n')"
assert_output_grep "idd-update, the path a cloud run takes, uses the splice" 'current_status_splice.py' "$SK/idd-update/SKILL.md"

# ── text ────────────────────────────────────────────────────────────────────
# spec-example: cloud-session-runtime / the skills and the reference agree
echo "cloud-session: the text"
SUPPORTED='> **Cloud session（#416）**：'; STOPS='> **Cloud session（#416）— 不支援**：'
for s in idd-all idd-issue idd-diagnose idd-plan idd-implement idd-verify idd-update idd-clarify idd-list idd-close idd-comment idd-edit idd-config idd-reorganize; do
  assert_eq "$s: the runtime note, linked to the reference, once" 1 "$(grep -F "$SUPPORTED" "$SK/$s/SKILL.md" | grep -c 'references/claude-code-remote-tools.md')"
done
for s in idd-find idd-report idd-discuss idd-ask; do
  assert_eq "$s: the stop note, once" 1 "$(grep -F "$STOPS" "$SK/$s/SKILL.md" | grep -c '停下')"
done
python3 -I "$HERE/text-check.py" "$PLUGIN" > "$W/text"; assert_exit "the text check ran" 0 $?
while IFS= read -r line; do assert_grep "${line%%: [*}" ": []" "$line"; done < "$W/text"
assert_eq "… all ten answers" 10 "$(grep -c . "$W/text")"
while IFS= read -r req; do case "$req" in ''|'#'*) ;; *) assert_output_grep "the setup script pins $req" "$req" "$REF" ;; esac; done < "$PLUGIN/scripts/requirements-egress.txt"

# spec-example: cloud-session-runtime / the report of a cloud verify names the missing leg
V="$SK/idd-verify/SKILL.md"; LEG='Codex leg not run — cloud session (degraded: Claude-only)'
assert_output_grep "idd-verify: a cloud session turns the Codex leg off" 'if idd_is_cloud_session; then CODEX_ENABLED=false' "$V"
assert_output_grep "idd-verify: that value is what the engine gets" 'codexEnabled: $CODEX_ENABLED' "$V"
assert_true "idd-verify: the engine line and Process Gaps name the missing leg" "[ \$(grep -oF '$LEG' '$V' | grep -c .) -ge 3 ]"

# spec-example: idd-pr-hitl-modes / the pull request is opened by idd-all after verify
for s in idd-all idd-plan idd-implement; do assert_output_grep "$s: no pull request before verify (--pr-by-caller)" '--pr-by-caller' "$SK/$s/SKILL.md"; done
new bycaller; git checkout -q -b idd/7-x
block 'PR_BY_CALLER=""' "$SK/idd-implement/SKILL.md" > "$W/impl.sh"
impl() { sed "s/^PR_BY_CALLER=\"\"\$/PR_BY_CALLER=$1/" "$W/impl.sh" > "$W/impl2.sh"
  OUT="$(PATH_CHOICE=pr BRANCH=idd/7-x NUMBER=7 GITHUB_REPO=o/r bash "$W/impl2.sh" 2>&1)"; RC=$?; }
impl ""; assert_exit "idd-implement Step 5.5, the answer about --pr-by-caller not filled in: stops" 1 "$RC"
impl yes; assert_exit "idd-implement Step 5.5 with --pr-by-caller ends" 0 "$RC"
assert_eq "… both without a push and without a call to GitHub" " " "$(git -C "$O" branch --list 'idd/*') $(cat "$CLOUD_GH/calls.log")"

print_summary "cloud-session (#416)"
