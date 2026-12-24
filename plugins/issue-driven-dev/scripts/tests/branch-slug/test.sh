#!/usr/bin/env bash
# Test: the branch name of an issue is made in one place, and it is one that close-stage.py pushes (#388, #935).
#
# WHY THIS EXISTS
#
# The slug was built by a pipeline that was written out in every place that needs it. Three of them stripped a trailing
# `-` and THEN cut to 40 characters, so a cut that landed on a separator left a new one (#388: #383's run made
# `idd/383-bug-type-meeting-issue-idd-all-idd-plan-`). And they wrote `idd/<N>-` before the slug without looking at it: a
# title in Chinese has none, the branch was `idd/19-`, and `close-stage.py push` refused that name after implement and
# verify (#935).
#
# The name is made in scripts/lib/branchname.py now. This suite runs that program, requires that no second pipeline
# comes back, and runs the blocks of the skills that make a branch as they are written, with a stand-in gh. The branch
# setup of idd-all is run in tests/take-branch, the check of a rest run in tests/rest-queue.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
TMP=$(git_fixture_mktemp) || exit 1
export CLAUDE_PLUGIN_ROOT="$PLUGIN" LC_ALL=C
BN="$PLUGIN/scripts/lib/branchname.py"
make() { printf '%s\n' "$2" | python3 -I "$BN" make "$1"; }

# slugify from idd-worktree.sh, for comparison (the function only, not the script): its --slug goes through it
{
  printf 'GH_REST=%s/scripts/lib/gh-rest.sh\n' "$PLUGIN"
  awk '/^slugify\(\) \{/ { on = 1 } on { print } on && /^\}/ { exit }' "$PLUGIN/scripts/idd-worktree.sh"
  printf 'slugify "$1"\n'
} > "$TMP/helper.sh"
require "helper: slugify was found in idd-worktree.sh" grep -q '^slugify() {' "$TMP/helper.sh"

check() { # label title expected-slug
  assert_eq "slug: $1" "$3" "$(printf '%s\n' "$2" | python3 -I "$BN" slug)"
  assert_eq "idd-worktree: $1" "$3" "$(bash "$TMP/helper.sh" "$2")"
  assert_eq "name: $1" "idd/19${3:+-$3}" "$(make 19 "$2")"
}

echo "the slug"
# 39 characters, then a separator at position 40 (#383's title, as it ran).
check "the 40th character is a separator (#383)" \
  "bug: type meeting issue idd-all idd-plan never runs" \
  "bug-type-meeting-issue-idd-all-idd-plan"
# several separators in a row straddle the cut: collapsed first, so one is left to strip
check "a run of separators at the cut" \
  "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa -- :: bbb" \
  "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
# the cut lands in the middle of a word: nothing to strip, exactly 40 kept
check "the cut lands inside a word" \
  "abcdefghij abcdefghij abcdefghij abcdefghij abcdefghij" \
  "abcdefghij-abcdefghij-abcdefghij-abcdefg"
check "a short title" "Fix login button race condition" "fix-login-button-race-condition"
check "punctuation at both ends" "  [bug] Fix: the thing!  " "bug-fix-the-thing"
check "upper case and digits" "IDD v2 Step 3.6 FAILS" "idd-v2-step-3-6-fails"
check "exactly 40 characters" \
  "abcdefghij abcdefghij abcdefghij abcdefg" \
  "abcdefghij-abcdefghij-abcdefghij-abcdefg"
# spectra-scenario: idd-pr-hitl-modes / a title in Chinese gives a branch that can be pushed / the branch name of a title
check "a title in Chinese has no slug (#935)" "修正匯出時的錯誤" ""
check "a title of both keeps the ASCII words" "修正 PDF 匯出" "pdf"
check "full-width letters and digits are not ASCII" "ＡＢＣ１２３" ""
check "only punctuation" "--- !! ---" ""
check "a letter with an accent is not ASCII" "Café 錯誤" "caf"
check "a letter that is ASCII only in lower case (the Kelvin sign)" "$(printf '\342\204\252') 溫度" ""

echo "a name that cannot be made stops"
for t in "" "   "; do
  OUT=$(make 19 "$t" 2> "$TMP/err"); RC=$?
  assert_eq "a blank title [$t] was lost on the way: exit 1, no name" "1|" "$RC|$OUT"
  assert_output_grep "… and it says so" "no title was given" "$TMP/err"
done
for n in "" "0" "019" "x" "19-"; do
  OUT=$(make "$n" "Weekly sync" 2>/dev/null); RC=$?
  assert_eq "[$n] is no issue number: exit 2, no name" "2|" "$RC|$OUT"
done

echo "which names are a branch of #19"
own() { python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import branchname; print("yes" if branchname.is_own(19, sys.argv[2]) else "no")' "$PLUGIN/scripts/lib" "$1"; }
for b in idd/19 idd/19-x idd/19-weekly-sync-2 idd/19-2 idd/19-A_b.c; do assert_eq "$b is one" yes "$(own "$b")"; done
assert_eq "idd/19- is one: a run that began before #935 is on it" yes "$(own idd/19-)"
for b in "" main idd/190 idd/190-x idd/1 idd/19x idd/19-中文 "idd/19-a b" idd/19-a/b idd/19-a..b idd/19-x. idd/19-x.lock "idd/19
"; do assert_eq "[$(printf '%s' "$b" | tr '\n' '~')] is not" no "$(own "$b")"; done

echo "pick: a name to work on (the rows with git are run through the blocks of idd-all and idd-implement)"
pick() { OUT=$(printf '%s\n' "$1" | python3 -I "$BN" pick 19 "$2" "$3" 2> "$TMP/err"); RC=$?; }
pick "Weekly sync" "$TMP" main;       assert_eq "a title with a slug asks git nothing" "0|idd/19-weekly-sync|" "$RC|$OUT|$(cat "$TMP/err")"
pick "修正" "$TMP" main;              assert_eq "a folder that is no repository: exit 3, no name" "3|" "$RC|$OUT"; assert_output_grep "… and it says so" "git ls-remote" "$TMP/err"
pick " " "$TMP" main;                 assert_eq "a blank title: exit 1, no name" "1|" "$RC|$OUT"
for d in "" "-x"; do pick "修正" "$TMP" "$d"; assert_eq "[$d] is no default branch: exit 2, no name" "2|" "$RC|$OUT"; done

echo "one implementation"
for s in idd-all idd-implement; do
  assert_eq "$s takes the name from pick, in one place" 1 "$(grep -c 'scripts/lib/branchname.py" pick' "$PLUGIN/skills/$s/SKILL.md")"
done
OUT=$(grep -rnE "s/\[\^a-z0-9\]" "$PLUGIN/skills" "$PLUGIN/references" "$PLUGIN"/scripts/*.sh "$PLUGIN"/scripts/lib/*.sh); RC=$?
assert_eq "no skill, reference or script builds a slug by itself" "1|" "$RC|$OUT"
OUT=$(grep -rnE '"idd/[^"]*-\$\{SLUG\}"' "$PLUGIN/skills" "$PLUGIN/references" "$PLUGIN"/scripts/*.sh); RC=$?
assert_eq "… and none joins a slug to a name without looking whether it is empty" "1|" "$RC|$OUT"
assert_output_grep "close-stage.py asks the same module" "branchname.is_own(n, branch)" "$PLUGIN/scripts/close-stage.py"

echo "the blocks of the skills, as they are written"
mkdir "$TMP/bin"
cat > "$TMP/bin/gh" <<'GH'
#!/usr/bin/env bash
# the title is the text of $GH_TITLE; without that file the read fails, with an error body on stdout as gh prints it.
# The default branch is main, and cannot be read while $GH_TITLE.down exists
case "$*" in
  *defaultBranchRef*|*default_branch*) [ ! -f "$GH_TITLE.down" ] || { echo '{"message":"Not Found"}'; exit 1; }; echo main ;;
  *title*) [ -f "$GH_TITLE" ] || { echo '{"message":"Not Found"}'; echo "gh: Not Found (HTTP 404)" >&2; exit 1; }; cat "$GH_TITLE" ;;
  *) exit 1 ;;
esac
GH
chmod 755 "$TMP/bin/gh"; export PATH="$TMP/bin:$PATH" GH_TITLE="$TMP/title"
block() { # file text-inside-the-block → the first bash block that holds it
  python3 - "$1" "$2" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
print(next(b for b in re.findall(r"(?ms)^```bash\n(.*?)^```", text) if sys.argv[2] in b))
PY
}
block "$PLUGIN/skills/idd-implement/SKILL.md" 'EXPECTED=' | sed "s#'<N>'#'19'#; s#'<OWNER/REPO>'#'o/r'#" > "$TMP/implement.sh"
block "$PLUGIN/skills/idd-all-chain/SKILL.md" 'CLUSTER_BRANCH=' > "$TMP/chain.sh"
{ block "$PLUGIN/references/pr-flow.md" 'BRANCH=$(' | sed 's/^N=42 .*/N=19/'; echo 'echo "$BRANCH"'; } > "$TMP/pr-flow.sh"
SHELLS=bash; command -v zsh > /dev/null 2>&1 && SHELLS="bash zsh"
SEQ=0
save() { git -C "$R" -c user.email=t@example.test -c user.name=t commit -q --allow-empty -m "$1"; }
repo() { # title → R, a repository on main with its origin
  SEQ=$((SEQ + 1)); R="$TMP/r$SEQ"; git_fixture_init "$R" -b main; git_fixture_init "$TMP/o$SEQ.git" --bare -b main
  save a; git -C "$R" remote add origin "$TMP/o$SEQ.git"; git -C "$R" push -q origin main
  printf '%s\n' "$1" > "$GH_TITLE"
}
run() { # block; zsh -f: without it zsh reads ~/.zshenv, which can put the real gh before the stand-in
  local f=""; [ "$SH_" != zsh ] || f=-f
  OUT=$(cd "$R" && env -u DEFAULT_BRANCH GITHUB_REPO=o/r CWD="$R" "$SH_" $f "$1" 2>&1); RC=$?; ON=$(git -C "$R" branch --show-current)
}
chain() { # roots, lowest first
  { printf 'ROOT_ISSUES_SORTED=(%s); N_ROOTS=%s; LOWEST_ROOT=%s; TRAVERSAL=dfs\n' "$*" "$#" "$1"; cat "$TMP/chain.sh"; } > "$TMP/chain-run.sh"
  run "$TMP/chain-run.sh"
}
HASH=$(printf '44-45-50' | shasum -a 256 | cut -c1-8)
for SH_ in $SHELLS; do
  for row in '修正匯出時的錯誤|' '修正 PDF 匯出|-pdf' 'Weekly sync|-weekly-sync'; do
    t="${row%%|*}"; s="${row#*|}"
    repo "$t"; run "$TMP/implement.sh";  assert_eq "$SH_, idd-implement: [$t]" "0|idd/19$s" "$RC|$ON"
    run "$TMP/implement.sh";             assert_eq "$SH_, idd-implement again, on that branch: goes on" "0|idd/19$s" "$RC|$ON"
    repo "$t"; run "$TMP/pr-flow.sh";    assert_eq "$SH_, pr-flow: [$t]" "0|idd/19$s" "$RC|$OUT"
    # spectra-scenario: idd-all-chain / the lowest root's title has no slug
    repo "$t"; chain 28;                 assert_eq "$SH_, idd-all-chain, one root: [$t]" "0|idd/chain-28$s" "$RC|$ON"
    repo "$t"; chain 44 45 50;           assert_eq "$SH_, idd-all-chain, three roots: [$t]" "0|idd/chain-multi-$HASH$s" "$RC|$ON"
  done
  for b in implement pr-flow; do
    repo x; rm "$GH_TITLE"; run "$TMP/$b.sh"; assert_eq "$SH_, $b: the title cannot be read → stops, no branch" "1|main" "$RC|$ON"
  done
  repo x; rm "$GH_TITLE"; chain 28;      assert_eq "$SH_, idd-all-chain: the title cannot be read → stops, no branch" "1|main" "$RC|$ON"
  repo x; : > "$GH_TITLE.down"; run "$TMP/implement.sh"; rm "$GH_TITLE.down"
  assert_eq "$SH_, idd-implement: the default branch cannot be read → stops, no branch" "1|main|" "$RC|$ON|$(git -C "$R" branch --list 'idd/*')"
  # spectra-scenario: idd-worktree-isolation / Non-matching branch is not auto-accepted / the branch the folder is on
  repo x; git -C "$R" checkout -q --detach; run "$TMP/implement.sh"
  assert_eq "$SH_, idd-implement on a detached HEAD: stops, no branch" "1||" "$RC|$ON|$(git -C "$R" for-each-ref 'refs/heads/idd/')"
  for b in idd/999-unrelated idd/190 idd/190-x; do
    repo x; git -C "$R" checkout -q -b "$b"; run "$TMP/implement.sh"; assert_eq "$SH_, idd-implement on $b: not the branch of #19, stops there" "1|$b" "$RC|$ON"
  done
  for s in parallel-isolation 中文; do
    repo x; WT=$(bash "$PLUGIN/scripts/idd-worktree.sh" create 19 --slug "$s" --repo-root "$R" 2> /dev/null); MAINR=$R; R=$WT; run "$TMP/implement.sh"; R=$MAINR
    case "$s" in 中文) b=idd/19 ;; *) b="idd/19-$s" ;; esac
    assert_eq "$SH_, idd-implement in a worktree that idd-worktree.sh made on $b: goes on there" "0|$b|main" "$RC|$(git -C "$WT" branch --show-current)|$(git -C "$R" branch --show-current)"
  done
  repo "修正匯出時的錯誤"; git -C "$R" checkout -q -b idd/19-; save w; run "$TMP/implement.sh"
  assert_eq "$SH_, idd-implement on idd/19-, the name before #935: goes on there" "0|idd/19-" "$RC|$ON"
  git -C "$R" checkout -q main; run "$TMP/implement.sh"
  assert_eq "$SH_, … and from main it stops at that branch, which the skill then asks about; no second branch" "1|main|0" "$RC|$ON|$(git -C "$R" branch --list idd/19 | grep -c .)"
  assert_grep "$SH_, … and names it" "Could not make idd/19-" "$OUT"
  # the same judgement as idd-all (tests/take-branch): branchname.py pick
  git -C "$R" branch idd/19 main; run "$TMP/implement.sh"
  assert_eq "$SH_, … also with an empty idd/19 beside it" "1|main" "$RC|$ON"; assert_grep "$SH_, … … and names the one with the work" "Could not make idd/19-" "$OUT"
  git -C "$R" push -q origin idd/19-; git -C "$R" branch -q -D idd/19- idd/19; git -C "$R" update-ref -d refs/remotes/origin/idd/19-; run "$TMP/implement.sh"
  assert_eq "$SH_, … and when it is only on origin: no branch of that name is made from main" "1|main|" "$RC|$ON|$(git -C "$R" branch --list 'idd/*')"
  assert_grep "$SH_, … … and says where it is" "idd/19- is on origin already" "$OUT"
  git -C "$R" fetch -q origin; git -C "$R" checkout -q -b idd/19; save v; git -C "$R" checkout -q main; run "$TMP/implement.sh"
  assert_eq "$SH_, idd-implement, both with commits of their own: stops" "1|main" "$RC|$ON"
  assert_grep "$SH_, … and names both" "idd/19 and idd/19- both have commits that are not on origin/main" "$OUT"
  repo "修正匯出時的錯誤"; git -C "$R" branch idd/19-; run "$TMP/implement.sh"
  assert_eq "$SH_, idd-implement, an idd/19- without a commit of its own: idd/19" "0|idd/19" "$RC|$ON"
done

print_summary "branch-slug"
exit $?
