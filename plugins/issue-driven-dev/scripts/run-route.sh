#!/usr/bin/env bash
# run-route.sh — what did the run of an issue do: code, or a meeting that waits for a person? (#384)
#
# Usage: run-route.sh --cwd <clone> --repo <owner/repo> --issue <N> [--base <ref>]
#
# the chain of /idd-all asks after each issue (chain-outcome.sh), and its Phase 6 for the Action items, so that both go by the same
# answer. One word on stdout, always with exit 0 (2 is usage). Closed list, first match wins:
#   code     the branch checked out in <clone> has a commit of this issue that is not on <ref>: its subject ends with
#            (#N), or a line of its message is `Refs #N`. The commit that records the attachment manifest of a meeting
#            does not count. Without --base, <ref> is origin's copy of the default branch GitHub names. Whatever the Diagnosis says by now, this run was implemented
#   meeting  no such commit, and the latest trusted Diagnosis records the type meeting
#   other    no such commit, and the Diagnosis records another type, or there is none
#   unknown  git or GitHub did not answer: never read it as a meeting
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CWD_ARG="" REPO="" N="" BASE=""
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || { echo "run-route: $1 needs a value" >&2; exit 2; }
  case "$1" in
    --cwd) CWD_ARG="$2" ;; --repo) REPO="$2" ;; --issue) N="$2" ;; --base) BASE="$2" ;;
    *) echo "run-route: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift 2
done
case "$N" in ''|*[!0-9]*) echo "run-route: --issue '$N' is not a number" >&2; exit 2 ;; esac
[ -n "$BASE" ] || { BASE=$(gh api "repos/$REPO" --jq .default_branch 2>/dev/null) && [ -n "$BASE" ] && BASE="origin/$BASE"; } || { echo unknown; exit 0; }
[ -n "$CWD_ARG" ] && LOG=$(git -C "$CWD_ARG" log --format='%x1e%s%n%b' "$BASE..HEAD" 2>/dev/null) || { echo unknown; exit 0; }
if printf '%s\n' "$LOG" | python3 -c '
import re, sys
n = sys.argv[1]
for c in sys.stdin.read().split("\x1e"):
    subject, _, body = c.lstrip("\n").partition("\n")
    if subject.startswith("chore: record the attachment manifest of a meeting issue"):
        continue
    if re.search(r"\(#%s\)\s*$" % n, subject) or re.search(r"(?mi)^refs\b.*#%s(?!\d)" % n, body):
        sys.exit(0)
sys.exit(1)' "$N"; then echo code; exit 0; fi
. "$HERE/lib/actionability.sh" 2>/dev/null \
  && PAGES=$(gh api "repos/$REPO/issues/$N/comments" --paginate --jq '[.[] | {body, author_association, login: .user.login}]' 2>/dev/null) \
  && LATEST=$(python3 "$HERE/latest-diagnosis.py" <<<"$PAGES" 2>/dev/null) || { echo unknown; exit 0; }
[ "$(idd_diagnosis_type "$LATEST")" = meeting ] && echo meeting || echo other
