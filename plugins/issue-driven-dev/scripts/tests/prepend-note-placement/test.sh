#!/usr/bin/env bash
# Test: `/idd-edit --prepend-note` puts its note below the IDD heading or marker a comment opens with (#365).
#
# Many readers recognise a comment by its first line. A note above that line hid the comment from them: a
# prepend-noted Implementation Complete was not selected, so the archive check of idd-close did not run. The note now
# goes below the opening heading or marker, and the readers stay as they are. Each reader below is the real one, run
# on the comment before and after the note.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/version-under-test.sh"  # IDD_TEST_BIN: the Swift version (#744)
PLUGIN="$(cd "$HERE/../../.." && pwd)"
WORK=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$WORK"' EXIT
RUN_ROOT="$(plugin_under_test "$PLUGIN" "$WORK")" || exit 1

# The --jq program of idd-close Step 3.6, as written (the same cut as the residue-prepend-note suite).
awk '
  /^DIAG_PICK=\$\(gh issue view/ { on = 1; next }
  on {
    line = $0
    if (!started) { sub(/^[[:space:]]*--jq \047/, "", line); started = 1 }
    if (line ~ /\047\)[[:space:]]*$/) { sub(/\047\)[[:space:]]*$/, "", line); print line; exit }
    print line
  }
' "$PLUGIN/skills/idd-close/SKILL.md" > "$WORK/diag.jq"
require "the Step 3.6 program was found" test -s "$WORK/diag.jq"

# One line per check: `ok|bad<TAB>description<TAB>detail`
python3 "$HERE/check.py" "$RUN_ROOT" "$WORK" > "$WORK/out" 2> "$WORK/err"
assert_exit "the checks ran to their end" 0 $?
[ ! -s "$WORK/err" ] || sed 's/^/     /' "$WORK/err"
while IFS=$'\t' read -r verdict what detail; do
  assert_eq "$what" ok "$verdict${detail:+ $detail}"
done < "$WORK/out"

# spec-example: append-vs-modify-discipline / where a prepended note goes
# spec-example: in-place-correction / the errata pointer on the user's own comment
# The errata pointer of idd-comment goes through this mode; it was not proposed for a comment that opens with a
# heading, because the note would have hidden that heading.
refute_output_grep "idd-comment proposes the pointer for a comment that opens with a heading too" "IDD 標記時" "$PLUGIN/skills/idd-comment/SKILL.md"
refute_output_grep "and idd-edit describes no exception" "IDD 標記時不加" "$PLUGIN/skills/idd-edit/SKILL.md"

print_summary
