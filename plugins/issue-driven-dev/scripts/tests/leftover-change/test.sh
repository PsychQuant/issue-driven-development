#!/usr/bin/env bash
# Test: leftover-change.py and the question idd-plan asks about an open change (#497).
#
# An interrupted run leaves a Spectra change behind. idd-plan put its name into the plan, and idd-implement applied it
# after the plan was approved, although nobody had seen its proposal. idd-plan now asks: discard it, or post it first.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1
LC="$PLUGIN/scripts/leftover-change.py"
export PYTHONDONTWRITEBYTECODE=1
LOCK="$PLUGIN/scripts/idd-tree-lock.sh"
unset CLAUDE_CODE_SESSION_ID CLAUDE_PID; export IDD_SESSION_ID=me   # the session that asks; another one is "other"
sleep 600 & OTHER=$!; trap 'kill "$OTHER" 2>/dev/null; git_fixture_cleanup' EXIT
BIN="$WORK/bin"; mkdir -p "$BIN"
# A stand-in spectra: `list` reads the directories, `unpark NAME` moves $PARK/NAME into changes/ ($FAKE_FAIL=unpark refuses).
cat > "$BIN/spectra" <<'SP'
#!/bin/sh
names() { sep=""; for d in "$1"/*/; do n=$(basename "$d"); [ -d "$d" ] && [ "$n" != archive ] && { printf '%s{"name": "%s"}' "$sep" "$n"; sep=", "; }; done; }
SD=$(sed -n 's/^spec_dir: //p' .spectra.yaml 2>/dev/null); SD=${SD:-openspec}
case "$1 $2" in
  "list --json") printf '{"changes": [%s]}' "$(names "$SD/changes")" ;;
  "list --parked") printf '{"parked": [%s]}' "$(names "$PARK")" ;;
  "unpark "*) [ "${FAKE_FAIL:-}" = unpark ] && { echo "cannot unpark" >&2; exit 1; }; mv "$PARK/$2" "$SD/changes/$2" ;;
  *) exit 1 ;;
esac
SP
chmod +x "$BIN/spectra"
export PATH="$BIN:$PATH"
f() { printf '%s' "$OUT" | jq -r "$1" 2>/dev/null; }
run() { OUT=$(python3 -I "$LC" "$@" --session-of "$$" 2>"$WORK/err"); RC=$?; }
change() { # directory of the change
  mkdir -p "$1/specs/cap"
  printf '## Problem\n\n~~~~\nnot the end\n~~~~\n\nthe proposal\n' > "$1/proposal.md"; printf '## ADDED Requirements\n\nthe delta\n' > "$1/specs/cap/spec.md"
  printf -- '- [ ] 1.1 the task\n' > "$1/tasks.md"; printf 'created_by: A <a@example.invalid>\n' > "$1/.openspec.yaml"
}
repo() { # name [spec directory] → R, PARK: a repository with one commit
  R="$WORK/$1"; PARK="$WORK/$1.parked"; export PARK; SD="${2:-openspec}"
  mkdir -p "$PARK" "$R/$SD/changes/archive"; git_fixture_init "$R" -b main
  printf 'x\n' > "$R/README"; [ "$SD" = openspec ] || printf 'spec_dir: %s\n' "$SD" > "$R/.spectra.yaml"
  git -C "$R" add -A; git -C "$R" commit -q -m base
}
state() { git -C "$R" status --porcelain -uall; }

echo "leftover-change show"
# spectra-scenario: spec-on-every-issue / the open change is shown before the plan is approved / what is shown of an open change
repo show; change "$R/openspec/changes/idd-7-x"; BEFORE="$(state)"
run show --cwd "$R" --issue 7 --out "$WORK/body.md"
assert_exit "an open change: exit 0" 0 "$RC"; assert_eq "… its name and directory" "ok|idd-7-x|openspec/changes/idd-7-x" "$(f '[.status, .change, .dir] | join("|")')"
assert_eq "… the proposal, the delta, then the tasks" "proposal.md specs/cap/spec.md tasks.md" "$(f '.files | join(" ")')"
B="$(cat "$WORK/body.md")"
assert_eq "the comment starts with its own heading" '## Open change `idd-7-x`' "$(sed -n 1p "$WORK/body.md")"
for text in 'the proposal' 'the delta' '1.1 the task'; do assert_grep "… it holds: $text" "$text" "$B"; done
refute_grep "… and not the author's address" 'a@example.invalid' "$B"
assert_eq "a fence is longer than the longest run of tildes in its file" "~~~~~markdown ~~~~~ ~~~markdown ~~~ ~~~markdown ~~~" "$(grep -E '^~{5}|^~{3}(markdown)?$' "$WORK/body.md" | tr '\n' ' ' | sed 's/ $//')"
assert_eq "nothing in the repository changed" "$BEFORE" "$(state)"
repo parked docs/spectra; change "$PARK/idd-7-p"
run show --cwd "$R" --issue 7 --out "$WORK/body.md"
assert_eq "a parked change, another spec directory: unparked and shown" "ok|docs/spectra/changes/idd-7-p" "$(f '[.status, .dir] | join("|")')"
refute_grep "… and its .openspec.yaml no longer has the author's address" 'a@example.invalid' "$(cat "$R/docs/spectra/changes/idd-7-p/.openspec.yaml")"
assert_grep "… only the address is gone" 'created_by: A' "$(cat "$R/docs/spectra/changes/idd-7-p/.openspec.yaml")"
repo parkfail; change "$PARK/idd-7-p"; export FAKE_FAIL=unpark
run show --cwd "$R" --issue 7 --out "$WORK/none.md"; unset FAKE_FAIL
assert_eq "the unpark fails: a stop" "stop|1" "$(f .status)|$RC"; assert_grep "… with the reason" "cannot unpark" "$(f .reason)"; assert_file_absent "… and no file" "$WORK/none.md"
repo long; change "$R/openspec/changes/idd-7-x"; python3 -c 'print("x" * 60000)' >> "$R/openspec/changes/idd-7-x/proposal.md"
run show --cwd "$R" --issue 7 --out "$WORK/none.md"; assert_eq "too long for one comment: a stop, not a part of it" "stop|1" "$(f .status)|$RC"; assert_file_absent "… and no file" "$WORK/none.md"

echo "leftover-change discard"
# spectra-scenario: spec-on-every-issue / the open change is discarded / where a discarded change goes
kept_ok() { [ "$(cat "$(f .kept)/specs/cap/spec.md" 2>/dev/null)" = "$(printf '## ADDED Requirements\n\nthe delta')" ]; }
repo untracked; change "$R/openspec/changes/idd-7-x"; HEAD0=$(git -C "$R" rev-parse HEAD); printf 'mine\n' > "$R/mine"; git -C "$R" add mine
run discard --cwd "$R" --issue 7
assert_exit "a change that was never committed: exit 0" 0 "$RC"; assert_true "… it is kept in the git directory" kept_ok
assert_true "… under a name of its own" "case '$(f .kept)' in */.git/idd-discarded-changes/idd-7-x-*Z) true ;; *) false ;; esac"
assert_eq "… and a name that was not used yet is given" "idd-7-x-2" "$(f .next_name)"
assert_eq "… no commit" "|$HEAD0" "$(f .commit)|$(git -C "$R" rev-parse HEAD)"; assert_eq "… and only the other work is left" "A  mine" "$(state)"
change "$R/openspec/changes/idd-7-x-2"; run discard --cwd "$R" --issue 7; assert_eq "the second one too: the next number" "ok|idd-7-x-3" "$(f '[.status, .next_name] | join("|")')"
change "$R/openspec/changes/idd-7-phase-2"; run discard --cwd "$R" --issue 7; assert_eq "a number that belongs to the slug stays" "idd-7-phase-2-2" "$(f .next_name)"
repo staged; change "$R/openspec/changes/idd-7-x"; git -C "$R" add -A
run discard --cwd "$R" --issue 7; assert_eq "a change that is only staged: out of the index too" "ok||" "$(f .status)|$(f .commit)|$(state)"
repo tracked; change "$R/openspec/changes/idd-7-x"; git -C "$R" add -A; git -C "$R" commit -q -m "propose (#7)"
printf 'mine\n' > "$R/mine"; git -C "$R" add mine; printf 'y\n' >> "$R/openspec/changes/idd-7-x/tasks.md"
run discard --cwd "$R" --issue 7
assert_eq "a change that was committed: its removal is one commit on this branch" "ok|$(git -C "$R" rev-parse HEAD)|main" "$(f '[.status, .commit, .branch] | join("|")')"
assert_eq "… with the issue in the subject" "chore: discard the unfinished change idd-7-x (#7)" "$(git -C "$R" log -1 --format=%s)"
assert_eq "… that holds nothing else" "" "$(git -C "$R" show --name-only --format= HEAD | grep -v '^openspec/changes/idd-7-x/')"
assert_eq "… and the other staged work stays staged" "A  mine" "$(state)"; assert_true "… what was not committed is kept too" "grep -q y '$(f .kept)/tasks.md'"
repo refused; change "$R/openspec/changes/idd-7-x"; git -C "$R" add -A; git -C "$R" commit -q -m "propose (#7)"
mkdir -p "$R/.git/hooks"; printf '#!/bin/sh\necho no >&2\nexit 1\n' > "$R/.git/hooks/pre-commit"; chmod +x "$R/.git/hooks/pre-commit"; git -C "$R" config core.hooksPath "$R/.git/hooks"
run discard --cwd "$R" --issue 7
assert_eq "the commit is refused: a stop, and the change is back as it was" "stop|1|" "$(f .status)|$RC|$(state)"
require "… its files too" test -f "$R/openspec/changes/idd-7-x/proposal.md"
repo globhook "doc[s]"; change "$R/doc[s]/changes/idd-7-x"; change "$R/docs/changes/idd-7-x"; git -C "$R" add -A; git -C "$R" commit -q -m "propose (#7)"
mv "$R/docs" "$WORK/globhook.docs"   # a path that `doc[s]` matches as a pattern: not this change's
mkdir -p "$R/.git/hooks"; printf '#!/bin/sh\ngit ls-files -- "READ*" | grep -q README || { echo "the glob of the hook matched nothing" >&2; exit 1; }\n[ -z "${GIT_CONFIG_PARAMETERS:-}" ] || { echo "a setting of the script reached the hook" >&2; exit 1; }\n' > "$R/.git/hooks/pre-commit"; chmod +x "$R/.git/hooks/pre-commit"; git -C "$R" config core.hooksPath "$R/.git/hooks"
run discard --cwd "$R" --issue 7
assert_eq "a hook that uses a glob pathspec finds its files, as in any other commit" "ok|" "$(f .status)|$(f '.reason // ""')"
assert_eq "… and the path of the change is still no pattern" "" "$(git -C "$R" show --name-only --format= HEAD | grep -v '^doc\[s\]/')"
repo linked; git -C "$R" worktree add -q -b side "$WORK/linked.wt"; MAINR="$R"; R="$WORK/linked.wt"; change "$R/openspec/changes/idd-7-x"
run discard --cwd "$R" --issue 7; git -C "$MAINR" worktree remove --force "$R"
assert_true "in a linked worktree: the copy is in the git directory of the repository, so it outlives the worktree" \
  "kept_ok && case '$(f .kept)' in */linked/.git/idd-discarded-changes/idd-7-x-*Z) true ;; *) false ;; esac"
# spectra-scenario: spec-on-every-issue / the open change is discarded / when nothing is discarded
repo nested; change "$R/openspec/changes/idd-7-x"; git -C "$R" add -A; git -C "$R" commit -q -m "propose (#7)"
mkdir -p "$R/.git/hooks"; printf '#!/bin/sh\nmkdir -p openspec/changes/idd-7-x\necho no >&2\nexit 1\n' > "$R/.git/hooks/pre-commit"; chmod +x "$R/.git/hooks/pre-commit"; git -C "$R" config core.hooksPath "$R/.git/hooks"
run discard --cwd "$R" --issue 7
KEPT="$(ls -d "$R"/.git/idd-discarded-changes/idd-7-x-*Z 2>/dev/null)"
assert_eq "the commit is refused and the directory is there again: a stop, nothing is put into it" "stop|1|" "$(f .status)|$RC|$(ls -A "$R/openspec/changes/idd-7-x")"
assert_grep "… and the reason names where the change is" "${KEPT:-no kept copy}" "$(f .reason)"; require "… which is whole" test -f "$KEPT/proposal.md"
repo index; change "$R/openspec/changes/idd-7-x"; git -C "$R" add -A; printf 'y\n' >> "$R/openspec/changes/idd-7-x/tasks.md"; BEFORE="$(state)"
run discard --cwd "$R" --issue 7
assert_eq "a staged version that is neither in HEAD nor in the working tree: a stop, nothing moves" "stop|1|$BEFORE" "$(f .status)|$RC|$(state)"; assert_grep "… that names the file" "openspec/changes/idd-7-x/tasks.md" "$(f .reason)"
repo slow; change "$R/openspec/changes/idd-7-x"; git -C "$R" add -A; git -C "$R" commit -q -m "propose (#7)"
mkdir -p "$R/.git/hooks"; printf '#!/bin/sh\nsleep 4\n' > "$R/.git/hooks/pre-commit"; chmod +x "$R/.git/hooks/pre-commit"; git -C "$R" config core.hooksPath "$R/.git/hooks"
OUT=$(python3 -c 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("lc", sys.argv[1]); lc = importlib.util.module_from_spec(spec); spec.loader.exec_module(lc)
lc.TIMEOUT = 3; sys.exit(lc.main(sys.argv[2:]))' "$LC" discard --cwd "$R" --issue 7 --session-of "$$" 2>/dev/null)
assert_eq "a hook that takes longer than the limit of the other calls is waited for" "ok||no lock" "$(f .status)|$(state)|$([ -e "$R/.git/index.lock" ] && echo index.lock || echo no lock)"
repo held; change "$PARK/idd-7-x"; bash "$LOCK" acquire --repo "$R" --id other --pid "$OTHER"
for v in show discard; do
  if [ "$v" = show ]; then run show --cwd "$R" --issue 7 --out "$WORK/none.md"; else run discard --cwd "$R" --issue 7; fi
  assert_eq "$v while another live session holds the tree lock: a stop" "stop|1" "$(f .status)|$RC"; assert_grep "… that says so" "another live session holds the tree lock" "$(f .reason)"
done
require "… and the change is still parked" test -d "$PARK/idd-7-x"

echo "leftover-change: what it does not guess"
repo none; for v in show discard; do
  if [ "$v" = show ]; then run show --cwd "$R" --issue 7 --out "$WORK/none.md"; else run discard --cwd "$R" --issue 7; fi
  assert_eq "$v without an open change: a stop" "stop|1" "$(f .status)|$RC"
done
repo two; change "$R/openspec/changes/idd-7-a"; change "$R/openspec/changes/idd-7-b"
run discard --cwd "$R" --issue 7; assert_eq "two open changes: a stop" "stop|1" "$(f .status)|$RC"; assert_grep "… that names both" "idd-7-b" "$(f .reason)"
require "… and both stay" test -d "$R/openspec/changes/idd-7-a" -a -d "$R/openspec/changes/idd-7-b"
repo twice; change "$R/openspec/changes/idd-7-x"; change "$R/other/changes/idd-7-x"
run discard --cwd "$R" --issue 7; assert_eq "two directories of that name: a stop" "stop|1" "$(f .status)|$RC"
run discard --cwd "$R"; assert_exit "a flag is missing: usage" 64 "$RC"
run show --cwd "$R" --issue 7 --file x; assert_exit "a flag it does not have: usage" 64 "$RC"
run; assert_exit "no verb: usage" 64 "$RC"

echo "idd-plan asks before it goes on with an open change"
# spectra-scenario: spec-on-every-issue / the open change is shown before the plan is approved / what idd-plan does with the answer
PLAN="$PLUGIN/skills/idd-plan/SKILL.md"
ASK="$(sed -n '/^\*\*開著的 change 先問（#497）\*\*/,/^格式：$/p' "$PLAN")"
assert_grep "Step 2 asks once, with two choices and no other" '選項是封閉列舉，只有這兩個' "$ASK"
assert_grep "… discard it" '丟掉它，核准計畫後重新 propose' "$ASK"; assert_grep "… or see it first" '先把內容貼到 issue 上看' "$ASK"
assert_grep "… and says what a discard does" '在目前的 branch 加一個移除它的 commit' "$ASK"
assert_grep "a name that was discarded is not used again" '或另取一個與丟掉的那個不同的' "$ASK"
assert_grep "… in the contract too, for every later run" '`idd-discarded-changes/` 底下，`idd-plan` 留的，#497）名稱不再用' "$(cat "$PLUGIN/references/spec-wrapper.md")"
assert_grep "a discard has the time its hooks need" 'timeout 設 600000' "$ASK"
assert_grep "no answer: Aborted, and the change stays" '以 Aborted 結束：不貼 plan、不進 plan mode、change 原封不動' "$ASK"
assert_grep "the name goes into the plan only after it was posted" '貼出之後 plan 行寫 `**Spec plan**: proposed (change <那個名稱>)`' "$ASK"
assert_grep "Step 4 presents the same text for approval" '`## Open change` 全文，核准包含它' "$(sed -n '/^### Step 4: /,/^### Step 5: /p' "$PLAN")"
refute_grep "Step 2 no longer writes the name unasked" '就寫那個名稱，不另取名' "$(cat "$PLAN")"
for doc in references/spec-wrapper.md skills/idd-implement/SKILL.md; do
  assert_grep "$doc says what /idd-plan does with it" '先問要丟掉這個 change，還是先貼出它的內容' "$(cat "$PLUGIN/$doc")"
done
STEP2="$(sed -n '/^### Step 2: /,/^### Step 2.5: /p' "$PLAN")"
at() { printf '%s\n' "$STEP2" | grep -nF -- "$1" | sed -n '1s/:.*//p'; }
assert_true "the direction is judged before the open change is asked about (#443): a run that ends there touches no change" \
  "[ '$(at '**方向在哪裡定案（#443')' -lt '$(at '**開著的 change 先問（#497）**')' ] && [ '$(at 'DIAG_URL=$(gh api')' -lt '$(at 'leftover-change.py" discard')' ]"
assert_true "… and the tree lock is asked for before the question" "[ '$(at 'idd-tree-lock.sh" acquire')' -lt '$(at '用 AskUserQuestion 問一次')' ]"
refute_grep "no plan of this run is not the same as no plan" '還沒有貼 plan，所以不貼' "$STEP2"
assert_grep "every Aborted of Step 2 ends with the closing block" "Step 2 裡以 Aborted 結束的每一處都跑這一段" "$ASK"
ALLP="$(grep -F '沒做完就回來（#500）' "$PLUGIN/skills/idd-all/SKILL.md")"
assert_grep "idd-all ends at every Aborted of /idd-plan, not only at one in plan mode" '回報 Aborted，不論原因' "$ALLP"
assert_grep "… and names a comment only when one was posted" '沒有貼就不附' "$ALLP"
assert_grep "the place of the discarded changes is in the list of what the plugin writes" '| `<git dir>/idd-discarded-changes/` |' "$(cat "$PLUGIN/references/working-tree-writers.md")"
# The blocks as they stand in the skill, with the values filled in: lock, discard, show, post, close.
printf '%s\n' "$ASK" | awk -v d="$WORK" '/^```bash$/{b=1; n++; next} /^```$/{b=0; next} b{print > (d "/ask" n ".sh")}'
TAKEN=yes
fill() { sed "s|'<N>'|'7'|; s|'<CWD>'|'$R'|; s|'<OWNER/REPO>'|'o/r'|; s|'<FILE>'|'$WORK/body.md'|; s|'<SCRUB>'|'warn'|; s/'<yes|no>'/'$TAKEN'/" "$WORK/$1" > "$WORK/run.sh"; }
block() { fill "$1"; bash "$WORK/run.sh" 2>/dev/null; }
export CLAUDE_PLUGIN_ROOT="$PLUGIN"
for b in ask1.sh ask2.sh ask3.sh ask4.sh ask5.sh; do bash "$WORK/$b" >/dev/null 2>&1; assert_exit "$b with the placeholders left in: stops" 1 $?; done
repo blocks; change "$R/openspec/changes/idd-7-x"
block ask1.sh >/dev/null; TAKEN='<yes|no>'; fill ask5.sh; ERR=$(bash "$WORK/run.sh" 2>&1 >/dev/null); RC=$?; TAKEN=yes
assert_eq "ask5.sh with only LOCK_TAKEN left in: stops and says so, instead of keeping the lock without a word (#443)" \
  "1|LOCK_TAKEN" "$RC|$(printf '%s' "$ERR" | grep -o LOCK_TAKEN | head -1)"
rm -f "$R/.claude/.idd/tree-lock"
assert_eq "the first block takes the tree lock" "→ tree lock: taken|me" "$(block ask1.sh)|$(sed -n 's/^holder=//p' "$R/.claude/.idd/tree-lock" 2>/dev/null)"
assert_eq "… and says when it was there before" "→ tree lock: held (it was there before)" "$(block ask1.sh)"
OUT=$(block ask3.sh); assert_eq "the third block shows" "ok|yes" "$(f .status)|$([ -s "$(f .out)" ] && echo yes)"
OUT=$(block ask2.sh); assert_eq "the second block discards" "ok|" "$(f .status)|$(state)"
repo other; change "$R/openspec/changes/idd-7-x"; bash "$LOCK" acquire --repo "$R" --id other --pid "$OTHER"
assert_grep "the lock is held by another live session: Aborted before the question" "→ idd-plan: Aborted: another live session holds the tree lock of $R" "$(block ask1.sh)"

# spectra-scenario: spec-on-every-issue / the run ends before it posts a plan / which lock is given back
# The first block says `taken` or `held`; the closing block then runs with LOCK_TAKEN as the skill says to fill it in.
gives_back() { # → what the first block said, and who holds the lock after the closing block
  local said; said="$(block ask1.sh)"; TAKEN=no; [ "$said" != "→ tree lock: taken" ] || TAKEN=yes
  block ask5.sh >/dev/null; printf '%s|%s' "${said%% (*}" "$(sed -n 's/^holder=//p' "$R/.claude/.idd/tree-lock" 2>/dev/null)"; }
repo back; mkdir -p "$R/.claude/.idd"; L="$R/.claude/.idd/tree-lock"
assert_eq "no lock before: taken, and given back" "→ tree lock: taken|" "$(gives_back)"
printf 'holder=ghost\npid=999999\nheartbeat=z\nepoch=100\n' > "$L"
assert_eq "the lock of a session that is gone: taken over, and given back" "→ tree lock: taken|" "$(gives_back)"
printf 'holder=ghost\npid=\nheartbeat=z\nepoch=100\n' > "$L"
assert_eq "… also one without a pid that is too old" "→ tree lock: taken|" "$(gives_back)"
bash "$LOCK" acquire --repo "$R" --session-of "$$"
assert_eq "this session's own, from before: it stays" "→ tree lock: held|me" "$(gives_back)"
rm -f "$L"; bash "$LOCK" acquire --repo "$R" --id other --pid "$OTHER"
assert_grep "another live session's: Aborted before the question" "→ idd-plan: Aborted: another live session" "$(gives_back)"
assert_eq "… and it stays" "other" "$(sed -n 's/^holder=//p' "$L")"
TAKEN=yes
STEP5="$(grep -F '| Aborted | phase' "$PLAN")"
assert_grep "Step 5 releases with the directory filled in, not with a variable of another call" "idd-tree-lock.sh\" release --repo '<CWD>' --session-of" "$STEP5"

# spectra-scenario: spec-on-every-issue / the run ends before it posts a plan / what the closing block says
printf '#!/bin/sh\n[ "$1 $2" = "api user" ] && { echo runner; exit 0; }\n[ -f "$FAKE_COMMENTS" ] || exit 1\ncat "$FAKE_COMMENTS"\n' > "$BIN/gh"; chmod +x "$BIN/gh"
planned() { jq -n --arg b "## Implementation Plan (Plan tier)

**Spec plan**: $1" '[{id: 1, body: $b, author_association: "OWNER", user: {login: "u"}}]' > "$WORK/plan.json"; export FAKE_COMMENTS="$WORK/plan.json"; }
repo closing; change "$R/openspec/changes/idd-7-x"; block ask1.sh >/dev/null
planned 'change idd-7-x'; OUT=$(block ask5.sh)
assert_grep "an earlier approved plan names the open change: the person is told" 'names the open change idd-7-x: /idd-implement #7 would still apply it; run /idd-plan #7 again and choose' "$OUT"
assert_file_absent "… and the lock that was taken for the question is given back" "$R/.claude/.idd/tree-lock"
block ask1.sh >/dev/null; TAKEN=no
planned 'proposed (change idd-7-x)'; assert_eq "a plan that is only proposed: nothing to tell" "→ idd-plan: no earlier plan names an open change" "$(block ask5.sh)"
assert_file_exists "… and a lock that was there before stays" "$R/.claude/.idd/tree-lock"
planned 'change idd-7-old'; assert_eq "it names a change that is not open: the same" "→ idd-plan: no earlier plan names an open change" "$(block ask5.sh)"
planned 'change idd-7-x'; mv "$BIN/spectra" "$BIN/spectra.off"; printf '#!/bin/sh\nexit 1\n' > "$BIN/spectra"; chmod +x "$BIN/spectra"
assert_grep "the list of changes cannot be read: it says so" 'whether it is open could not be read' "$(block ask5.sh)"; mv "$BIN/spectra.off" "$BIN/spectra"
FAKE_COMMENTS="$WORK/no-such-file"; assert_grep "GitHub cannot be read: it says so" 'whether an earlier plan names an open change could not be read' "$(block ask5.sh)"
assert_grep "the fourth block posts through gh-egress.sh and stops when that fails" 'gh-egress.sh" comment "$NUMBER" --repo "$GITHUB_REPO" --body-file "$SHOWN_FILE"' "$(cat "$WORK/ask4.sh")"

print_summary "leftover-change"
