#!/usr/bin/env bash
# Test: a SKILL.md that was made smaller does not grow back without a stated reason (#781).
#
# WHY THIS EXISTS
#
# The SKILL.md files grew from 905 KB to 1.4 MB in two months. Since 2026-12-18 an issue that adds more than 1 KB to one
# of them has to say so, and nothing checked it. A skill whose steps were moved into scripts/ and references/ gets a row
# in limits.tsv; check.py measures the files. This suite
#   A. proves the check finds what it exists to stop;
#   B. runs it on the skills of the plugin.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT
size() { mkdir -p "$TMP/skills/$1"; python3 -I -c 'import sys; open(sys.argv[1], "w", encoding="utf-8").write("字" * (int(sys.argv[2]) // 3) + "x" * (int(sys.argv[2]) % 3))' "$TMP/skills/$1/SKILL.md" "$2"; }
check() { # one argument for each row, the columns separated by | → OUT, RC
  printf '# a comment\n\n' > "$TMP/limits.tsv"; printf '%s\n' "$@" | tr '|' '\t' >> "$TMP/limits.tsv"
  OUT=$(python3 -I "$HERE/check.py" "$TMP/skills" "$TMP/limits.tsv" 2>&1); RC=$?; }
WHY='8 KB since #7: two steps are scripts now'

echo "A. the check"
# spectra-scenario: skill-size / a shortened skill grows / what the check says about a size
size idd-a 8192; size idd-b 99999
check "idd-a|8192|$WHY";          assert_eq "as many bytes as the limit: passes" "0 OK" "$RC $(printf '%s\n' "$OUT" | awk '/idd-a/{print $1}')"
size idd-a 8193; check "idd-a|8192|$WHY"; assert_exit "one byte more, in a text of three-byte characters: fails" 1 "$RC"
assert_grep "… and names the skill, its size and the limit" "FAIL   idd-a: 8193 bytes, and its limit is 8192" "$OUT"
assert_grep "… and where the text belongs instead" "steps belong in scripts/, reasons in references/" "$OUT"
size idd-a 4096; check "idd-a|8192|$WHY"; assert_eq "a whole step below the limit: passes, and says how far it can be lowered" "0 1" "$RC $(printf '%s\n' "$OUT" | grep -c 'LOWER  idd-a: 4096 bytes; the limit can be 4096')"
size idd-a 4097; check "idd-a|8192|$WHY"; assert_eq "less than a step below it: nothing to lower" "0 OK" "$RC $(printf '%s\n' "$OUT" | awk '/idd-a/{print $1}')"

# spectra-scenario: skill-size / a limit is raised / the reason has to be that of this limit
size idd-a 9000
check "idd-a|12288|$WHY";                                        assert_exit "raised, and the reason is that of the old limit: fails" 1 "$RC"
assert_grep "… and says what the reason has to begin with" "12 KB since #" "$OUT"
check "idd-a|12288|12 KB since #9: a new step asks two questions"; assert_exit "raised with its own reason: passes" 0 "$RC"
check "idd-a|12288|12 KB since #7: two steps are scripts now";     assert_exit "raised, and only the KB in the reason was changed: passes, which the spec says" 0 "$RC"
check "idd-a|12288";                                              assert_exit "no reason: fails" 1 "$RC"
check "idd-a|12288|12 KB since #9: ";                             assert_exit "an issue and no words: fails" 1 "$RC"
check "idd-a|12288|12 KB: a new step";                            assert_exit "words and no issue: fails" 1 "$RC"
check "idd-a|9000|8 KB since #7: two steps are scripts now";       assert_exit "a limit that is not a multiple of 4096: fails" 1 "$RC"

# spectra-scenario: skill-size / a skill has no row / it is named and not judged
size idd-a 100
check "idd-a|8192|$WHY";   assert_eq "a large skill without a row does not fail, and is named" "0 1" "$RC $(printf '%s\n' "$OUT" | grep -c 'not judged, no row yet: idd-b$')"
check "idd-a|8192|$WHY" "idd-gone|8192|$WHY"; assert_eq "a row without a skill: fails" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c 'FAIL   idd-gone: there is no such SKILL.md')"
check "idd-a|8192|$WHY" "idd-a|12288|12 KB since #9: twice"; assert_exit "two rows for one skill: fails" 1 "$RC"
check "idd-a|many|$WHY";   assert_exit "a limit that is no number: fails" 1 "$RC"
check "";                  assert_exit "no row at all: fails, the check would hold nothing" 1 "$RC"
check "idd-a|8192|$WHY"
for args in "skills none.tsv" "none limits.tsv"; do
  OUT=$(cd "$TMP" && python3 -I "$HERE/check.py" ${args% *} ${args#* } 2>&1); RC=$?
  assert_eq "what cannot be read is exit 2 and not a pass: $args" "2 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^skill-size: cannot read')"
done

echo "B. the skills"
OUT=$(python3 -I "$HERE/check.py" "$PLUGIN/skills" "$HERE/limits.tsv" 2>&1); RC=$?
printf '%s\n' "$OUT" | sed 's/^/    /'
assert_exit "every skill with a row is within its limit" 0 "$RC"
assert_grep "idd-close has one" "idd-close" "$(cut -f1 "$HERE/limits.tsv" 2> /dev/null)"

print_summary "skill-size (#781)"
