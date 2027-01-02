# Sourced by test.sh once per shell ($sh). Before #414, run as written:
#   idd-implement Step 0.5   the flags and the issues came from "$@", which is empty: no --no-pr was seen and two issues
#                            were no cluster; the question was the command ask_user, which does not exist
#   idd-implement Step 5.5   PATH_CHOICE was empty, which is not "pr": no push, no pull request, exit 0 and no word of it
IM="$SK/idd-implement/SKILL.md"

echo "idd-implement Step 0.5: PR or direct-commit ($sh)"
gh_knows_nothing
require "M1 the block was found" block "$IM" "PR_FLAG="
as_written M1 "→ Path"
R="$(git_fixture_mktemp)" || exit 1; git_fixture_init "$R"; mkdir -p "$R/.claude/.idd"
while IFS='|' read -r flag issues policy fork want; do
  if [ "$policy" = - ]; then rm -f "$R/.claude/.idd/local.json"; else printf '{"github_repo":"o/r","pr_policy":"%s"}\n' "$policy" > "$R/.claude/.idd/local.json"; fi
  gh_answers "repo view o/r --json isFork -q .isFork" "$fork"
  new_shell "$sh" "$TMP/work" "$FILL_REPO" "s|'<CWD>'|'$R'|" "s|'<pr, no-pr or none>'|'$flag'|" "s|'<N …>'|'$issues'|"
  assert_eq "M1 flag $flag, issues $issues, pr_policy $policy, fork $fork → $want" "0|→ Path: $want" "$RC|$(printf '%s\n' "$OUT" | tail -1)"
done <<'ROWS'
pr|7|never|false|PR
no-pr|7|always|false|direct-commit
none|7|always|false|PR
none|7|never|false|direct-commit
none|7|ask|false|ask
none|7|-|false|ask
none|7|never|true|PR
no-pr|7 8|never|false|PR
no-pr|7 7|ask|false|direct-commit
ROWS
new_shell "$sh" "$TMP/work" "$FILL_REPO" "s|'<CWD>'|'$R'|" "s|'<pr, no-pr or none>'|'no-pr'|" "s|'<N …>'|'7 8'|"
assert_grep "M1 two issues with --no-pr → the notice says what it overrides" "cluster mode (2 issues) → PR path enforced (overriding --no-pr)" "$OUT"
new_shell "$sh" "$TMP/work" "$FILL_REPO" "s|'<CWD>'|'$R'|" "s|'<pr, no-pr or none>'|'--pr'|" "s|'<N …>'|'7'|"
assert_exit "M1 a flag that is none of the three words → stops" 1 "$RC"
new_shell "$sh" "$TMP/work" "$FILL_REPO" "s|'<CWD>'|'$R'|" "s|'<pr, no-pr or none>'|'none'|" "s|'<N …>'|'7 42abc'|"
assert_exit "M1 an entry that is no issue number → stops, it is not left out" 1 "$RC"
printf '{"github_repo":' > "$R/.claude/.idd/local.json"
new_shell "$sh" "$TMP/work" "$FILL_REPO" "s|'<CWD>'|'$R'|" "s|'<pr, no-pr or none>'|'none'|" "s|'<N …>'|'7'|"
assert_true "M1 a configuration that cannot be read → stops, no path is taken from it (exit $RC)" "[ $RC -ne 0 ]"; refute_grep "M1 … none is printed" "→ Path" "$OUT"

echo "idd-implement Step 5.5: push and pull request ($sh)"
gh_knows_nothing
require "M2 the block was found" block "$IM" "PR_BY_CALLER="
as_written M2 "skipping creation"
O="$(git_fixture_mktemp)/o.git"; git_fixture_init "$O" --bare -b main
C="$(git_fixture_mktemp)" || exit 1; git_fixture_init "$C" -b main
git -C "$C" remote add origin "$O"; git -C "$C" commit -q --allow-empty -m one; git -C "$C" push -q origin main 2>/dev/null
git -C "$C" checkout -q -b idd/42-x; git -C "$C" commit -q --allow-empty -m "two (#42)"
on_origin() { git -C "$O" for-each-ref --format='%(refname:short)' refs/heads | tr '\n' ' '; }
open_pr() { # path, by the caller, branch
  new_shell "$sh" "$TMP/work" "$FILL_N" "$FILL_REPO" "s|'<CWD>'|'$C'|" "s|'<SCRUB>'|'warn'|" \
    "s|'<PR or direct-commit>'|'$1'|" "s|'<yes or no>'|'$2'|" "s|'<BRANCH>'|'$3'|"; }
open_pr direct-commit no none
assert_eq "M2 direct-commit → ends, and says that there is no pull request" "0|main |→ direct-commit path: no push and no PR here" "$RC|$(on_origin)|$OUT"
open_pr PR yes idd/42-x
assert_exit "M2 --pr-by-caller → ends" 0 "$RC"; assert_grep "M2 … and says so" "--pr-by-caller: not pushing" "$OUT"
for b in none main; do
  gh_answers "api repos/o/r --jq .default_branch" main
  open_pr PR no $b; assert_true "M2 the PR path on the branch '$b' → stops (exit $RC)" "[ $RC -ne 0 ]"; assert_grep "M2 … and says why" "needs a feature branch" "$OUT"
done
gh_knows_nothing; open_pr PR no idd/42-x
assert_true "M2 the default branch cannot be read → stops (exit $RC)" "[ $RC -ne 0 ]"
assert_eq "M2 … and none of these pushed or wrote" "main |" "$(on_origin)|$(cat "$WROTE" 2>/dev/null)"
gh_answers "api repos/o/r --jq .default_branch" main
gh_answers "pr list --repo o/r --head idd/42-x --state open --json number -q .[0].number" 9
open_pr PR no idd/42-x
assert_eq "M2 a pull request is open → no second one" "0|→ PR #9 already open for idd/42-x; skipping creation.|" "$RC|$OUT|$(cat "$WROTE" 2>/dev/null)"
gh_answers "pr list --repo o/r --head idd/42-x --state open --json number -q .[0].number" ""
gh_answers "issue view 42 --repo o/r --json title -q .title" "A title"
open_pr PR no idd/42-x
assert_exit "M2 filled in, run from another folder → 0" 0 "$RC"
assert_eq "M2 … the branch is pushed" "idd/42-x main " "$(on_origin)"
SENT="$(cat "$WROTE" 2>/dev/null)"
assert_grep "M2 … the pull request has the title and refers to the issue" "pr-create --title A title --body Refs #42" "$SENT"
assert_grep "M2 … counts the commits of the branch" "Implement (1 commits)" "$SENT"
assert_grep "M2 … and goes to the default branch of that repository" "--base main --head idd/42-x --repo o/r --scrub-attested warn" "$SENT"
