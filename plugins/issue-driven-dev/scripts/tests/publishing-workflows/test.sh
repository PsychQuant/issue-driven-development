#!/usr/bin/env bash
# publishing-workflows suite (#983) — what the close stage names when a workflow publishes, and when `not_publishing` counts.
#
# The close stage of idd-all merges without a person only when the merge publishes nothing. lib/workflows.py answers that.
# A text counts wherever it stands, so the reason has to say where, and the user's word that nothing there runs must not
# cover a change that lets it run. walk.py holds the answers about whole repositories. No git, no network.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$(cd "$HERE/../../lib" && pwd)"
. "$LIB/assert-helpers.sh"
W=$(mktemp -d) || exit 1; trap 'rm -rf "$W"' EXIT

echo "publishing-workflows: what the workflows of a repository lead to"
python3 "$HERE/walk.py" "$LIB" > "$W/out" 2> "$W/err"; assert_exit "the checks ran to their end" 0 $?
cat "$W/err"
while IFS=$'\t' read -r verdict what detail; do   # one line per check, ok|bad<TAB>description<TAB>detail
  assert_eq "$what" ok "$verdict${detail:+ $detail}"
done < "$W/out"

print_summary "publishing-workflows"
