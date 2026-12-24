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
run() { OUT=$(python3 -I "$LC" "$@" 2>"$WORK/err"); RC=$?; }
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
assert_eq "… no commit" "|$HEAD0" "$(f .commit)|$(git -C "$R" rev-parse HEAD)"; assert_eq "… and only the other work is left" "A  mine" "$(state)"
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
assert_grep "no answer: Aborted, and the change stays" '以 Aborted 結束：不貼 plan、不進 plan mode、change 原封不動' "$ASK"
assert_grep "the name goes into the plan only after it was posted" '貼出之後 plan 行寫 `**Spec plan**: proposed (change <那個名稱>)`' "$ASK"
assert_grep "Step 4 presents the same text for approval" '`## Open change` 全文，核准包含它' "$(sed -n '/^### Step 4: /,/^### Step 5: /p' "$PLAN")"
refute_grep "Step 2 no longer writes the name unasked" '就寫那個名稱，不另取名' "$(cat "$PLAN")"
for doc in references/spec-wrapper.md skills/idd-implement/SKILL.md; do
  assert_grep "$doc says what /idd-plan does with it" '先問要丟掉這個 change，還是先貼出它的內容' "$(cat "$PLUGIN/$doc")"
done
# The blocks as they stand in the skill, with the values filled in.
printf '%s\n' "$ASK" | awk -v d="$WORK" '/^```bash$/{b=1; n++; next} /^```$/{b=0; next} b{print > (d "/ask" n ".sh")}'
fill() { sed "s|'<N>'|'7'|; s|'<CWD>'|'$R'|; s|'<OWNER/REPO>'|'o/r'|; s|'<FILE>'|'$WORK/body.md'|; s|'<SCRUB>'|'warn'|" "$WORK/$1" > "$WORK/run.sh"; }
export CLAUDE_PLUGIN_ROOT="$PLUGIN"
for b in ask1.sh ask2.sh ask3.sh; do bash "$WORK/$b" >/dev/null 2>&1; assert_exit "$b with the placeholders left in: stops" 1 $?; done
repo blocks; change "$R/openspec/changes/idd-7-x"
fill ask2.sh; OUT=$(bash "$WORK/run.sh" 2>/dev/null); assert_eq "the second block shows" "ok|yes" "$(f .status)|$([ -s "$(f .out)" ] && echo yes)"
fill ask1.sh; OUT=$(bash "$WORK/run.sh" 2>/dev/null); assert_eq "the first block discards" "ok|" "$(f .status)|$(state)"
assert_grep "the third block posts through gh-egress.sh and stops when that fails" 'gh-egress.sh" comment "$NUMBER" --repo "$GITHUB_REPO" --body-file "$SHOWN_FILE"' "$(cat "$WORK/ask3.sh")"

print_summary "leftover-change"
