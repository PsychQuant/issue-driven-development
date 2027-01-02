# Sourced by test.sh once per shell ($sh). Before #414, run as written:
#   idd-verify Step 0.5   REFD_ISSUES was set and not printed: the blocks that read it got nothing; the check whether the
#                         issue is a tracker was skipped, because NUMBER was empty
#   idd-verify Step 0.7   the pull request was not read; AskUserQuestion stood there as a command of the shell
VF="$SK/idd-verify/SKILL.md"; vf() { new_shell "$sh" "$TMP/work" "$FILL_REPO" "$@"; }

echo "idd-verify Step 0.5: the issues under review ($sh)"
gh_knows_nothing
require "V1 the block was found" block "$VF" 'REFD_ISSUES="$NUMBER"'
as_written V1 "REFD_ISSUES="
vf "s|'<N … or none>'|'42'|"; assert_eq "V1 one issue → printed for the blocks that read it" "0|REFD_ISSUES=42" "$RC|$OUT"
vf "s|'<N … or none>'|'42 7 42'|"; assert_eq "V1 more than one → each once" "0|REFD_ISSUES=42 7" "$RC|$OUT"
vf "s|'<N … or none>'|'none'|"; assert_exit "V1 no issue was named → 0" 0 "$RC"; assert_grep "V1 … and says where the issues come from" "Step 0.7" "$OUT"
vf "s|'<N … or none>'|''|"; assert_true "V1 an empty value is not \"no issue\" → stops (exit $RC)" "[ $RC -ne 0 ]"

echo "idd-verify Step 0.5: a tracker is not verified ($sh)"
require "V2 the block was found" block "$VF" 'tracker-check.py" check'
as_written V2 "tracker-check"
issue() { gh_answers "api repos/o/r/issues/$1 -H Accept: application/vnd.github.full+json" "{\"number\":$1,\"title\":\"t\",\"body\":\"$2\",\"body_html\":\"<h2>$2</h2>\",\"labels\":[{\"name\":\"$3\"}]}"; }
issue 42 "Problem" bug; issue 7 "Children" epic
vf "s|'<N … or none>'|'42'|"; assert_eq "V2 an ordinary issue → goes on, and says so" "0|tracker-check: #42 is not a tracker" "$RC|$OUT"
vf "s|'<N … or none>'|'42 7'|"; assert_exit "V2 a tracker among the issues → stops" 1 "$RC"; assert_grep "V2 … before a reviewer starts" "Verify stopped: tracker-check exited 3 — no reviewer was started" "$OUT"
vf "s|'<N … or none>'|'9'|"; assert_exit "V2 an issue that cannot be read → stops" 1 "$RC"
# spec: idd-verify, "A review without an issue SHALL get its reviewers" (--pr, --file, --dir, --branch, --commits, --since alone)
vf "s|'<N … or none>'|'none'|"; assert_eq "V2 no issue was named → nothing to check, goes on" "0|tracker-check: no issue was named, nothing to check|" "$RC|$OUT|$(calls)"
vf "s|'<N … or none>'|''|"; assert_true "V2 an empty value is not \"no issue\" → stops (exit $RC)" "[ $RC -ne 0 ]"

echo "idd-verify Step 0.7: the pull request belongs to the issue ($sh)"
require "V3 the block was found" block "$VF" 'correspondence broken'
as_written V3 "REFD_ISSUES="
pr_is() { vf "s|'<PR>'|'9'|" "s|'<N … or none>'|'$1'|"; }
gh_knows_nothing; pr_is 42
assert_exit "V3 the pull request cannot be read → stops" 1 "$RC"; refute_grep "V3 … and is not said to have no Refs" "has no Refs" "$OUT"
body() { gh_answers "pr view 9 --repo o/r --json body -q .body" "$1"; }
body "no reference"; pr_is 42; assert_exit "V3 no Refs → stops" 1 "$RC"; assert_grep "V3 … says that" "has no Refs #N" "$OUT"
body "Refs #420"; pr_is 42; assert_exit "V3 another issue whose number starts the same → stops" 1 "$RC"; assert_grep "V3 … says that" "does not ref #42" "$OUT"
body "Refs #42"; pr_is 42; assert_eq "V3 the one issue → goes on, nothing extra" "0|REFD_ISSUES=42|EXTRA=" "$RC|$(printf '%s\n' "$OUT" | tr '\n' '|' | sed 's/|$//')"
body "Refs #42, #7 and #42"; pr_is 42
assert_eq "V3 the pull request names one more → printed, for the question" "0|REFD_ISSUES=42 7|EXTRA=7" "$RC|$(printf '%s\n' "$OUT" | tr '\n' '|' | sed 's/|$//')"
pr_is none
assert_eq "V3 no issue was named → all of them, and nothing to ask" "0|REFD_ISSUES=42 7|EXTRA=" "$RC|$(printf '%s\n' "$OUT" | tr '\n' '|' | sed 's/|$//')"
pr_is "42 7"; assert_eq "V3 both were named → nothing extra" "0|REFD_ISSUES=42 7|EXTRA=" "$RC|$(printf '%s\n' "$OUT" | tr '\n' '|' | sed 's/|$//')"
