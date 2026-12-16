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
W="$(mktemp -d)" || exit 1; W="$(cd "$W" && pwd -P)"; trap 'rm -rf "$W"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
export IDD_CLAUDE_JSON=/nonexistent IDD_STOP_LOG="$W/stop.log" PYTHONDONTWRITEBYTECODE=1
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
  git init -q --bare -b main "$O"; git init -q -b main "$C"; cd "$C" || exit 1
  git remote add origin "$O"; echo base > f.txt; git add f.txt; git commit -q -m base; git push -q origin main 2>/dev/null
  printf '.claude/\n' >> .git/info/exclude; mkdir -p .claude/.idd; printf '{"ci":{"command":"true"}}\n' > .claude/.idd/local.json
  python3 -I - "$CLOUD_GH/state.json" "$(printf '%b' "$DIAG")" <<'PY'
import json, sys
json.dump({"repo": {"id": 1, "full_name": "o/r", "name": "r", "owner": {"login": "o"}, "default_branch": "main", "fork": False,
                    "private": True, "html_url": "https://github.com/o/r", "permissions": {"admin": True, "push": True, "pull": True}},
           "issues": {"7": {"number": 7, "title": "Fix the login crash!", "state": "open", "body": "## Problem\n\nIt crashes.\n",
                            "html_url": "https://github.com/o/r/issues/7", "labels": [{"name": "bug"}], "assignees": [],
                            "user": {"login": "me"}, "created_at": "2026-01-01T00:00:00Z", "milestone": None}},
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
assert_eq "check-existing-work.sh: clear, with no error" "clear" "$(printf '%s' "$out" | python3 -I -c 'import json,sys; d=json.load(sys.stdin); print(d["issues"]["7"]["verdict"] + "".join(d["errors"]))')"
assert_eq "check-diagnosis-readiness.sh: the issue is diagnosed" '{"ready":[7],"not_ready":[]}' "$(cloud bash "$PLUGIN/scripts/check-diagnosis-readiness.sh" o/r 7)"
cloud bash "$PLUGIN/scripts/process-attachments.sh" download 7 --repo o/r > "$W/out" 2>&1; assert_exit "process-attachments.sh download: no attachment, exit 0" 0 $?
out="$(cloud bash "$PLUGIN/scripts/check-closed-without-summary.sh" --issue 7 --repo o/r 2>/dev/null)"; assert_grep "check-closed-without-summary.sh --issue reads the issue" 'issue #7 is not CLOSED' "$out"
url="$(cloud bash "$PLUGIN/scripts/gh-egress.sh" comment 7 --repo o/r --body "a comment" --scrub-attested light)"
assert_grep "gh-egress.sh comment: one URL" "https://github.com/o/r/issues/7#issuecomment-" "$url"
assert_eq "gh-egress.sh create: the issue URL" "https://github.com/o/r/issues/8" "$(cloud bash "$PLUGIN/scripts/gh-egress.sh" create --repo o/r --title T --body "a body" --label bug --scrub-attested light)"
assert_eq "gh-egress.sh edit: the issue URL" "https://github.com/o/r/issues/7" "$(cloud bash "$PLUGIN/scripts/gh-egress.sh" edit 7 --repo o/r --body "a body that is long enough" --scrub-attested light)"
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
  { [ ! -f "$W/vars" ] || cat "$W/vars"; printf '%s\n' "${2:-}"; printf '%s\n' "$b" | sed 's/^  N="19" .*$/  N=7/'
    printf ': > "%s"\nfor v in %s; do eval "x=\\${$v-}"; printf "%%s=%%q\\n" "$v" "$x" >> "%s"; done\n' "$W/vars" "$VARS" "$W/vars"; } > "$W/block.sh"
  OUT="$(cd "$C" && CLAUDE_PLUGIN_ROOT="$PLUGIN" N=7 COMMIT_COUNT=1 $SH "$W/block.sh" 2>&1)"; RC=$?; }
var() { sed -n "s/^$1=//p" "$W/vars"; }

# spec-example: cloud-session-runtime / a cloud run ends with an open pull request at verified
whole_run() { # shell name
  echo "cloud-session: the whole run, $1"
  local B H body; B=idd/7-fix-the-login-crash
  new "run-$1"; rm -f "$W/vars"; printf '{"pr_policy":"never","ci":{"command":"true"}}\n' > .claude/.idd/local.json
  step '>>> cloud-review' 'set -- "#7" --cwd "$PWD"'; assert_exit "Step 0.2" 0 "$RC"
  assert_grep "Step 0.2 says that the run never merges or closes" "it never merges or closes here" "$OUT"; assert_eq "… review is on" yes "$(var REVIEW_YN)"
  step '必須 gh auth'; assert_exit "Step 0.3: gh auth status fails, gh api user answers" 0 "$RC"
  step 'the place first (#478)'; assert_exit "Step 0.4" 0 "$RC"
  step 'PR_POLICY="absent"'; step 'Resolved-tuple notice'
  assert_grep "Step 0.5: pr_policy never, still the PR path" "→ Path: PR (attended) — cloud session" "$OUT"
  step 'EW_JSON='; assert_eq "Step 0.5.1: the existing-work check answers" clear "$(var EW_VERDICT)"
  step 'PR-mode-only preconditions'; assert_exit "Step 0.5: the branch is made" 0 "$RC"
  assert_eq "… named from the issue title" "$B" "$(git branch --show-current)"
  step 'check-ralph-loop.sh'; assert_exit "Step 0.6: a person is present, no loop driver is needed" 0 "$RC"
  step 'run_init() {' 'REVIEW_YN=no'; assert_exit "Step 0.7, with the review value lost" 0 "$RC"
  assert_eq "… the run is recorded with review all the same" True "$(field review < .claude/.idd/state/idd-all-run-7.json)"
  step 'VERDICT=$(idd_actionability_verdict'; assert_grep "Phase 2: the gate reads the diagnosis, the labels and the body" "gate #7: VEXIT=0 TIER=Simple" "$OUT"
  step 'ISSUE_TITLE='; assert_exit "Step 3b.1" 0 "$RC"
  echo fix >> f.txt; git commit -q -am "fix: the login crash (#7)"; H=$(git rev-parse HEAD)
  step 'P4_TYPE=unknown'; assert_exit "Phase 4: the type guard" 0 "$RC"; refute_grep "… could read the type" "cannot re-read" "$OUT"
  step 'VERIFY_ARGS='; assert_grep "Phase 4: verify is given the branch, and does not search for a pull request" "--branch" "$(var VERIFY_ARGS)"
  report "$H" "$(git rev-parse origin/main)"
  step 'GATE_JSON=$(python3'; assert_grep "Phase 4: the gate reads the report" '"status": "clean"' "$OUT"
  step 'NEXT_JSON=$(python3'; assert_grep "Phase 4: next says stop" '"decision": "stop"' "$OUT"
  step 'GATE_RECORD='; assert_exit "Phase 4.5" 0 "$RC"; assert_eq "… and its record was posted" 3 "$(st 'len(d["comments"]["7"])')"
  step 'PRC_DIR=$(mktemp -d)'; assert_exit "Phase 5" 0 "$RC"
  assert_eq "… the branch is on origin" "$H" "$(git -C "$O" rev-parse "refs/heads/$B" 2>/dev/null)"
  assert_eq "… one pull request, from the branch onto main" "1 $B main" "$(st '"%d %s %s" % (len(d["pulls"]), d["pulls"][0]["head"]["ref"], d["pulls"][0]["base"]["ref"])')"
  body="$(st 'd["pulls"][0]["body"]')"
  assert_grep "… whose text says that the run never merges or closes" "it never merges or closes" "$body"
  assert_grep "… and that verify was Claude-only" "Claude-only (the Codex leg did not run)" "$body"
  step 'PRC_DIR=$(mktemp -d)'; assert_grep "Phase 5 again: the open pull request is reused" "reusing https://github.com/o/r/pull/77" "$OUT"
  assert_eq "… no second one" 1 "$(st 'len(d["pulls"])')"
  step 'ACTION_ITEMS=""'; assert_exit "Phase 6" 0 "$RC"
  assert_eq "the pull request and the issue are open, and main did not move" "open open base" \
    "$(st 'd["pulls"][0]["state"] + " " + d["issues"]["7"]["state"]') $(git -C "$O" log -1 --format=%s main)"
  assert_eq "no call of the run was refused" "" "$(refused)"
}
export CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED=1
whole_run bash
if command -v zsh > /dev/null 2>&1; then SH="zsh -f"; whole_run zsh; SH=bash; fi   # the shell of the agent's Bash tool on macOS
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED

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
export N=7; ralph PR unattended ""; assert_exit "Step 0.6 without BRANCH, on the branch of #7: stops" 1 "$RC"; refute_grep "… (no degrade)" "Path: direct-commit" "$OUT"
unset N; rm "$CLOUD_GH/fail"; ralph PR unattended ""
assert_grep "Step 0.6 before the start of rest mode, from a tree on somebody's idd/ branch: degrades, so that start refuses" "→ Path: direct-commit (attended)" "$OUT"
assert_eq "… and leaves that branch alone" "idd/7-x" "$(git branch --show-current)"
ralph "" unattended idd/7-x; assert_exit "Step 0.6 without PATH_AXIS stops instead of skipping the check" 1 "$RC"
k=0
for what in repos/o/r repos/o/r/issues/7; do
  k=$((k + 1)); new "setup$k"; tuple PR attended ""; echo "$what" > "$CLOUD_GH/fail"; step 'PR-mode-only preconditions'
  assert_exit "Step 0.5: GET $what fails: stops" 1 "$RC"; assert_eq "… and no branch is made of the error text" "* main" "$(git branch --list)"
done
new lost; git checkout -q -b idd/7-x; tuple "" attended idd/7-x; step 'PRC_DIR=$(mktemp -d)'
assert_exit "Phase 5 without PATH_AXIS stops" 1 "$RC"; assert_grep "… and says that nothing was pushed" "nothing was pushed" "$OUT"
new base; git checkout -q -b idd/7-x; tuple PR attended idd/7-x; echo repos/o/r > "$CLOUD_GH/fail"; step 'PRC_DIR=$(mktemp -d)'
assert_exit "Phase 5: the default branch cannot be read: stops" 1 "$RC"; assert_eq "… and opens no pull request" 0 "$(st 'len(d["pulls"])')"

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

# ── text ────────────────────────────────────────────────────────────────────
# spec-example: cloud-session-runtime / the skills and the reference agree
echo "cloud-session: the text"
SUPPORTED='> **Cloud session（#416）**：'; STOPS='> **Cloud session（#416）— 不支援**：'
for s in idd-all idd-issue idd-diagnose idd-plan idd-implement idd-verify idd-update idd-clarify idd-list; do
  assert_eq "$s: the runtime note, linked to the reference, once" 1 "$(grep -F "$SUPPORTED" "$SK/$s/SKILL.md" | grep -c 'references/claude-code-remote-tools.md')"
done
for s in idd-find idd-report idd-discuss idd-ask; do
  assert_eq "$s: the stop note, once" 1 "$(grep -F "$STOPS" "$SK/$s/SKILL.md" | grep -c '停下')"
done
python3 -I "$HERE/text-check.py" "$PLUGIN" > "$W/text"; assert_exit "the text check ran" 0 $?
while IFS= read -r line; do assert_grep "${line%%: [*}" ": []" "$line"; done < "$W/text"
assert_eq "… all nine answers" 9 "$(grep -c . "$W/text")"
while IFS= read -r req; do case "$req" in ''|'#'*) ;; *) assert_output_grep "the setup script pins $req" "$req" "$REF" ;; esac; done < "$PLUGIN/scripts/requirements-egress.txt"

# spec-example: cloud-session-runtime / the report of a cloud verify names the missing leg
V="$SK/idd-verify/SKILL.md"; LEG='Codex leg not run — cloud session (degraded: Claude-only)'
assert_output_grep "idd-verify: a cloud session turns the Codex leg off" 'if idd_is_cloud_session; then CODEX_ENABLED=false' "$V"
assert_output_grep "idd-verify: that value is what the engine gets" 'codexEnabled: $CODEX_ENABLED' "$V"
assert_true "idd-verify: the engine line and Process Gaps name the missing leg" "[ \$(grep -oF '$LEG' '$V' | grep -c .) -ge 3 ]"

# spec-example: idd-pr-hitl-modes / the pull request is opened by idd-all after verify
for s in idd-all idd-plan idd-implement; do assert_output_grep "$s: no pull request before verify (--pr-by-caller)" '--pr-by-caller' "$SK/$s/SKILL.md"; done
new bycaller; git checkout -q -b idd/7-x
block '--pr-by-caller "*)' "$SK/idd-implement/SKILL.md" > "$W/impl.sh"
OUT="$(PATH_CHOICE=pr BRANCH=idd/7-x NUMBER=7 GITHUB_REPO=o/r bash "$W/impl.sh" '#7' --pr --pr-by-caller 2>&1)"; RC=$?
assert_exit "idd-implement Step 5.5 with --pr-by-caller ends" 0 "$RC"
assert_eq "… without a push and without a call to GitHub" " " "$(git -C "$O" branch --list 'idd/*') $(cat "$CLOUD_GH/calls.log")"

print_summary "cloud-session (#416)"
