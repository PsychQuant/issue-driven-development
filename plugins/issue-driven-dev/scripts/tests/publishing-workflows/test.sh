#!/usr/bin/env bash
# publishing-workflows suite (#983) — which text of a workflow, and of the files it leads to, counts as publishing?
#
# The close stage of idd-all merges without a person only when the merge publishes nothing. lib/workflows.py answers that,
# and it leaves comments out (lib/shellcomments.py): a comment with `gh release` in a script two calls deep stopped every
# issue of a repository. A command that is taken for a comment is worse: it is published, and nobody looked. comments.py
# holds the scanner against the shells. No git, no network.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
LIB="$PLUGIN/scripts/lib"
. "$LIB/assert-helpers.sh"
W=$(mktemp -d) || exit 1; trap 'rm -rf "$W"' EXIT

checks() { # name, program and its arguments: one line per check, ok|bad<TAB>description<TAB>detail
  local name="$1" verdict what detail; shift
  python3 "$@" > "$W/out" 2> "$W/err"; assert_exit "$name: the checks ran to their end" 0 $?
  [ ! -s "$W/err" ] || sed 's/^/     /' "$W/err"
  while IFS=$'\t' read -r verdict what detail; do
    [ "$verdict" != ok ] || detail=""
    assert_eq "$what" ok "$verdict${detail:+ $detail}"
  done < "$W/out"
}

echo "publishing-workflows: what the scanner calls a comment"
checks "comments" "$HERE/comments.py" "$LIB" cases
if [ "${BASH_VERSINFO[0]}" -gt 5 ] || { [ "${BASH_VERSINFO[0]}" -eq 5 ] && [ "${BASH_VERSINFO[1]}" -ge 2 ]; }; then
  checks "the scripts of the plugin" "$HERE/comments.py" "$LIB" plugin "$PLUGIN"
  checks "random scripts" "$HERE/comments.py" "$LIB" random 12000
else
  echo "SKIP the scanner against the parser of bash: bash $BASH_VERSION has no --pretty-print as of 5.2"
fi

print_summary "publishing-workflows"
