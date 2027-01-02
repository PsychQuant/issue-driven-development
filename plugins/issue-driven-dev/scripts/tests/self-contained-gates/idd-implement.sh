# Sourced by test.sh once per shell ($sh). Before #414, run as written:
#   idd-implement Step 0.5   the flags and the issues came from "$@", which is empty: no --no-pr was seen and two issues
#                            were no cluster; the question was the command ask_user, which does not exist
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
pr|7|never|false|pr
no-pr|7|always|false|no-pr
none|7|always|false|pr
none|7|never|false|no-pr
none|7|ask|false|ask
none|7|-|false|ask
none|7|never|true|pr
no-pr|7 8|never|false|pr
no-pr|7 7|ask|false|no-pr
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
