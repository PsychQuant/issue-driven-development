# Sourced by test.sh once per shell ($sh). Before #414, run as written:
#   idd-close, the gate of a meeting   asked GitHub for an address without an issue, and printed neither the answer nor its code
#   idd-close Step 3.6                 the list of picked items was empty: no follow-up issue, exit 0
CL="$SK/idd-close/SKILL.md"

echo "idd-close: which comment the gate of a meeting reads ($sh)"
gh_knows_nothing
require "L1 the block was found" block "$CL" 'meeting-deliverable.py'
as_written L1 "MEETING_RC="
meeting() { new_shell "$sh" "$TMP/work" "$FILL_N" "$FILL_REPO"; }
meeting; assert_grep "L1 the comments cannot be read → 2 is printed, which blocks the close" "MEETING_RC=2" "$OUT"
plan() { printf '[{"id":%s,"author_association":"%s","created_at":"2027-01-0%sT00:00:00Z","body":"## Meeting Plan\\n- [ ] call them"}]' "$1" "$2" "$1"; }
gh_answers "api repos/o/r/issues/42/comments --paginate" "$(plan 1 NONE)"
meeting; assert_grep "L1 only a stranger wrote a plan → 3 is printed" "MEETING_RC=3" "$OUT"
gh_answers "api repos/o/r/issues/42/comments --paginate" "$(plan 2 OWNER)"
meeting; assert_grep "L1 a plan of the owner → 0" "MEETING_RC=0" "$OUT"
assert_eq "L1 … and the comment itself is printed: the gate scans its Phase C" "2 ## Meeting Plan" \
  "$(printf '%s\n' "$OUT" | sed 1d | jq -r '"\(.comment_id) \(.body | split("\n")[0])"' 2>/dev/null)"

echo "idd-close Step 3.6: the follow-up issues of a residue ($sh)"
gh_knows_nothing; gh_answers "api repos/o/r/labels/bug --jq .name" bug
require "L2 the block was found" block "$CL" '(residue from #'
as_written L2 "Filed:"
printf 'body one\n' > "$TMP/one.md"; printf 'body two\n' > "$TMP/two.md"
file_items() { printf '%s' "$1" > "$TMP/items.json"; new_shell "$sh" "$TMP/work" "$FILL_N" "$FILL_REPO" "s|'<SCRUB>'|'warn'|" "s|'<FILE>'|'$TMP/items.json'|"; }
TWO='[{"type":"bug","title":"old logs stay","body_file":"'"$TMP"'/one.md"},{"type":"docs","title":"say \"so\" in C:\\new","body_file":"'"$TMP"'/two.md"}]'
file_items "$TWO"
assert_exit "L2 two items → 0" 0 "$RC"
assert_eq "L2 … two issues, each with its title, its body and the label the repository has" \
  'create --repo o/r --title [bug] old logs stay (residue from #42) --body-file '"$TMP"'/one.md --label bug --scrub-attested warn
| body one
create --repo o/r --title [docs] say "so" in C:\new (residue from #42) --body-file '"$TMP"'/two.md --scrub-attested warn
| body two' "$(cat "$WROTE" 2>/dev/null)"
assert_eq "L2 … and both addresses are printed for the closing summary" "Filed: https://github.com/o/r/issues/101|Filed: https://github.com/o/r/issues/102" \
  "$(printf '%s\n' "$OUT" | grep '^Filed: ' | tr '\n' '|' | sed 's/|$//')"
FAIL_WRITE=1; file_items "$TWO"; FAIL_WRITE=""
assert_grep "L2 the first one is refused → said, with its title" "Not filed: old logs stay — gh-egress exit 1" "$OUT"
assert_grep "L2 … and the second one is still filed" "Filed: https://github.com/o/r/issues/102" "$OUT"
FAIL_WRITE=2; file_items "$TWO"; FAIL_WRITE=""
assert_grep "L2 a title with a backslash is printed as it is" 'Not filed: say "so" in C:\new — gh-egress exit 1' "$OUT"
file_items '[{"type":"bug","title":"<details> is not closed","body_file":"/no-such.md"}]'
assert_exit "L2 a title that only begins like a placeholder is one" 0 "$RC"
while IFS= read -r bad; do
  file_items "$bad"
  assert_true "L2 the list is $bad → stops (exit $RC)" "[ $RC -ne 0 ]"
  assert_eq "L2 … and files nothing" "" "$(cat "$WROTE" 2>/dev/null)"
  assert_grep "L2 … says so" "nothing was filed" "$OUT"
done <<ROWS
[]
{}
not json
$TWO $TWO
[{"type":"bug","title":"x"}]
[{"type":"bug","title":"","body_file":"$TMP/one.md"}]
[{"type":"bug","title":" ","body_file":"$TMP/one.md"}]
[{"type":"bug","title":"<description>","body_file":"$TMP/one.md"}]
[{"type":"bug","title":"x\\nFiled: y","body_file":"$TMP/one.md"}]
[{"type":"<type>","title":"x","body_file":"$TMP/one.md"}]
[{"type":"task","title":"x","body_file":"$TMP/one.md"}]
[{"type":"bug","title":"x","body_file":"one.md"}]
[{"type":"bug","title":"x","body_file":"<absolute path of the body>"}]
[{"type":"bug","title":"x","body_file":"$TMP/one.md\\n"}]
ROWS
