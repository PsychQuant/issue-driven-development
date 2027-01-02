#!/usr/bin/env bash
# test.sh — unattended-state helper contract (#123/#222)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/unattended-state.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"   # mark_unattended asks git, so every check runs in the sandbox
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
W="$(git_fixture_mktemp)" || exit 1

# default: attended
( unset IDD_ALL_UNATTENDED; is_unattended "$W" ); refute "clean root → attended" test $? -eq 0

# mark → active
mark_unattended "$W" "idd-all"
( unset IDD_ALL_UNATTENDED; is_unattended "$W" ); require "marked → unattended" test $? -eq 0
assert_grep "flag records writer" '"by":"idd-all"' "$(cat "$W/.claude/.idd/state/unattended.json")"

# clear → attended
clear_unattended "$W"
( unset IDD_ALL_UNATTENDED; is_unattended "$W" ); refute "cleared → attended" test $? -eq 0

# env var compat layer wins without file
( export IDD_ALL_UNATTENDED=1; is_unattended "$W" ); require "env var compat layer → unattended" test $? -eq 0

# stale (>24h) → warn + auto-clear + attended
mkdir -p "$W/.claude/.idd/state"
printf '{"active":true,"by":"idd-all","started_at":"2020-01-01T00:00:00Z"}\n' > "$W/.claude/.idd/state/unattended.json"
( unset IDD_ALL_UNATTENDED; is_unattended "$W" 2>"$W/stale-err" ); refute "stale flag → attended" test $? -eq 0
assert_grep "stale warning surfaced" "stale" "$(cat "$W/stale-err")"
assert_file_absent "stale flag auto-cleared" "$W/.claude/.idd/state/unattended.json"

# corrupt json → treated stale
printf 'not-json' > "$W/.claude/.idd/state/unattended.json" 2>/dev/null || true
mkdir -p "$W/.claude/.idd/state"; printf 'not-json' > "$W/.claude/.idd/state/unattended.json"
( unset IDD_ALL_UNATTENDED; is_unattended "$W" 2>/dev/null ); refute "corrupt flag → attended" test $? -eq 0

# ── #483: the posts an unattended run did not send ──
# spec-example: gh-egress-call-sites / what an unattended run does with a post that needs a person
N="$(git_fixture_mktemp)" || exit 1
assert_eq "nothing recorded → list prints nothing" "" "$(list_not_sent "$N")"
mark_unattended "$N" "idd-all"
record_not_sent "$N" "comment on #12" "enforce: the review found text to redact"
record_not_sent "$N" "reply on #13
second line" "user-pasted text needs the person's consent"
assert_eq "two posts → two lines, in order, each on one line" \
  "Not sent: comment on #12 — enforce: the review found text to redact|Not sent: reply on #13 second line — user-pasted text needs the person's consent|" \
  "$(list_not_sent "$N" | tr '\n' '|')"
record_not_sent "$N" "" "why" 2>/dev/null; assert_eq "a line that does not say which post is refused (exit 2)" 2 $?
assert_eq "… and adds nothing" 2 "$(list_not_sent "$N" | wc -l | tr -d ' ')"
record_not_sent "$N" "edit of #14" ""
assert_grep "a missing reason is said to be missing" "Not sent: edit of #14 — no reason given" "$(list_not_sent "$N")"
mark_unattended "$N" "idd-all"
assert_eq "a new run starts with an empty list" "" "$(list_not_sent "$N")"
record_not_sent "$N" "comment on #15" "enforce"
clear_unattended "$N"
assert_file_absent "clear removes the list with the flag" "$N/.claude/.idd/state/not-sent.log"
assert_eq "… so the next list is empty" "" "$(list_not_sent "$N")"

# ── #404, #564: the state of a run does not show in a repository that has no rule for it ──
# spec-example: idd-pr-hitl-modes / the state of a run and git status
G="$(git_fixture_mktemp)" || exit 1
tree() { # name → a repository with one commit and no ignore rule
  git_fixture_init "$G/$1" -b main; git -C "$G/$1" config user.email d@example.test; git -C "$G/$1" config user.name D
  echo a > "$G/$1/a"; git -C "$G/$1" add a; git -C "$G/$1" commit -qm a
}
for sh in bash zsh; do
  tree "t-$sh"; mkdir "$G/t-$sh/sub"
  nf=(); [ "$sh" = bash ] || nf=(-f)   # no startup file of the machine
  "$sh" ${nf[@]+"${nf[@]}"} -c '. "$1"; mark_unattended "$2" idd-all; mark_unattended "$2/sub" idd-all' _ "$HERE/../../lib/unattended-state.sh" "$G/t-$sh" 2> "$G/err"
  assert_eq "$sh: the marker is written and git status shows nothing, in a subfolder too" "yes||" \
    "$([ -s "$G/t-$sh/sub/.claude/.idd/state/unattended.json" ] && echo yes)|$(git -C "$G/t-$sh" status --porcelain)|$(cat "$G/err")"
  assert_file_absent "$sh: no .gitignore is made" "$G/t-$sh/.gitignore"
done
git -C "$G/t-bash" worktree add -q "$G/linked" -b side; mark_unattended "$G/linked" idd-all
assert_eq "in a linked worktree too" "" "$(git -C "$G/linked" status --porcelain)"
tree has; echo '.claude/.idd/state/' > "$G/has/.gitignore"; mkdir -p "$G/has/.git/info"; printf 'mine\n' > "$G/has/.git/info/exclude"
mark_unattended "$G/has" idd-all
assert_eq "a repository that ignores it already: the exclude file is as it was" mine "$(cat "$G/has/.git/info/exclude")"
tree lock; bash -c '. "$1" && idd_ignore_runtime_paths "$2"' _ "$HERE/../../lib/runtime-ignore.sh" "$G/lock" > /dev/null; mark_unattended "$G/lock" idd-all
for p in .claude/worktrees/x .claude/.idd/tree-lock .claude/.idd/state/x; do
  require "the rules of the two blocks stand next to each other: $p" git -C "$G/lock" check-ignore -q "$p"
done
tree ro; touch "$G/ro/.claude"; mark_unattended "$G/ro" idd-all 2> "$G/err"; rc=$?
assert_exit "a .claude that cannot be written to: the marker goes to the git directory" 0 "$rc"
assert_grep "… and one line says so" ".claude/.idd/state/ cannot be used here" "$(cat "$G/err")"
( unset IDD_ALL_UNATTENDED; is_unattended "$G/ro" ); assert_exit "… where the detectors find it" 0 $?
assert_eq "… and git status shows nothing of it" "?? .claude" "$(git -C "$G/ro" status --porcelain)"
git -C "$G/ro" worktree add -q "$G/ro-linked" -b other; ( unset IDD_ALL_UNATTENDED; is_unattended "$G/ro-linked" )
assert_exit "… another working tree of the repository is not marked by it" 1 $?
clear_unattended "$G/ro"; ( unset IDD_ALL_UNATTENDED; is_unattended "$G/ro" ); assert_exit "… and it is cleared" 1 $?
( unset IDD_ALL_UNATTENDED; FAIL=0
  tree old; mark_unattended "$G/old" idd-all; OLDF="$G/old/.claude/.idd/state/unattended.json"
  printf '{"active":true,"by":"idd-all","started_at":"2020-01-01T00:00:00Z"}\n' > "$OLDF"
  printf '{"active":true,"by":"idd-all","started_at":"%s"}\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$G/old/.git/idd-unattended.json"
  is_unattended "$G/old" 2>/dev/null; assert_exit "an old flag in .claude/ does not hide the fresh one in the git directory" 0 $?
  assert_true "… only the old one is removed" "[ ! -e '$OLDF' ] && [ -e '$G/old/.git/idd-unattended.json' ]"
  tree neg; printf '!.claude/\n!.claude/.idd/\n!.claude/.idd/state/\n!.claude/.idd/state/**\n' > "$G/neg/.gitignore"; git -C "$G/neg" add .gitignore; git -C "$G/neg" commit -qm i
  mark_unattended "$G/neg" idd-all 2>/dev/null
  is_unattended "$G/neg"; assert_exit "a .gitignore that shows the state folder: the run is marked" 0 $?
  assert_eq "… and git status shows nothing" "" "$(git -C "$G/neg" status --porcelain)"
  exit "$FAIL" ) || fail "the two places of the flag" "see above"
# #422: a skill that works in one folder and was started from another
( unset IDD_ALL_UNATTENDED; FAIL=0
  tree work; mkdir "$G/work/sub"; tree here; mkdir "$G/here/sub"
  asked() { (cd "$G/here/sub" && is_unattended_for "$1" 2>/dev/null); echo $?; }
  assert_eq "is_unattended_for: no flag anywhere → attended" 1 "$(asked "$G/work/sub")"
  for at in work/sub work here/sub here; do
    mark_unattended "$G/$at" idd-all
    assert_eq "… a flag in $at, the work in work/sub, the session in here/sub → unattended" 0 "$(asked "$G/work/sub")"
    clear_unattended "$G/$at"
  done
  assert_eq "… all cleared → attended" 1 "$(asked "$G/work/sub")"
  exit "$FAIL" ) || fail "is_unattended_for" "see above"
# #918: a list is open and the directive is missing. A run that goes on and one that was broken off look the same
# spec-example: run-questions / what idd_in_run answers
( unset IDD_ALL_UNATTENDED; FAIL=0; export IDD_RUNS_DIR="$G/runs" CLAUDE_CODE_SESSION_ID=in-run; RQ="$HERE/../../run-questions.py"
  tree run; mark_unattended "$G/run" idd-all; say() { (cd "$G" && idd_in_run "$1" "$G/run") 2> "$G/err"; echo $?; }
  open() { python3 -I "$RQ" active > /dev/null && is_unattended "$G/run" && echo open; }
  assert_eq "no list: not in a run, directive or not" "1 1" "$(say yes) $(say no)"
  python3 -I "$RQ" begin --repo o/r > /dev/null
  assert_eq "a list and the directive: in the run" 0 "$(say yes)"
  assert_eq "a list and no directive: stop, and the list and the marker of the run stay" "3 open" "$(say no) $(open)"
  assert_grep "… saying what to do when the run called the skill" "DIRECTIVE='yes'" "$(cat "$G/err")"
  CMD="$(sed -n 's/^ *\(\. ".*idd_end_leftover.*\)$/\1/p' "$G/err")"; assert_grep "… and when a person did" "idd_end_leftover" "$CMD"
  bash -c "$CMD" > /dev/null; assert_eq "… that command ends the list and removes the marker" "1 " "$(say no) $(open)"
  exit "$FAIL" ) || fail "idd_in_run" "see above"
NOGIT="$(git_fixture_mktemp)" || exit 1; touch "$NOGIT/.claude"; mark_unattended "$NOGIT" idd-all 2> "$G/err"; rc=$?
assert_exit "neither can be written: mark_unattended says so with its exit code" 1 "$rc"
assert_grep "… and one line that names the file" "could not be written ($NOGIT/.claude/.idd/state/unattended.json)" "$(cat "$G/err")"
tree init
python3 "$HERE/../../close-stage.py" init --questions unavailable --cwd "$G/init" --repo o/r --issue 5 --path PR --requested-path PR --interaction attended \
  --branch idd/5-x --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none > "$G/out" 2>&1; rc=$?
assert_eq "close-stage.py init: the run state is written and git status shows nothing" "0|yes|" \
  "$rc|$([ -s "$G/init/.claude/.idd/state/idd-all-run-5.json" ] && echo yes)|$(git -C "$G/init" status --porcelain)"

print_summary "unattended-state"
