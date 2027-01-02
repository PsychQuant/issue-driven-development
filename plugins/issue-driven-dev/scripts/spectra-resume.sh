#!/usr/bin/env bash
# spectra-resume.sh — does the branch of a Spectra-tier issue already have the change of that issue? (#350)
#
# Usage: spectra-resume.sh --cwd <clone> --repo <owner/repo> --issue <N>
#
# Called by Phase 3b of /idd-all before discuss and propose. A run that goes on with a branch would else propose the same
# change a second time. It writes nothing. A change belongs to issue N when it is named idd-<N>-… (references/spec-wrapper.md
# step 3). On stdout the first line that holds (closed list):
#   → Phase 3b: apply <change>       the issue has an open or parked change (spec-change.py open-change)
#   → Phase 3b: archived <change>…   the commits that are not on origin's default branch archived one or more. A second line says when the
#                                    newest was, so that a Diagnosis made after it is not taken for done
#   → Phase 3b: new                  neither
#   → Phase 3b: stop: <reason>       it could not be told
#
# Exit: 0 the first three · 1 stop · 2 usage
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CWD_ARG="" REPO="" N=""
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || { echo "spectra-resume: $1 needs a value" >&2; exit 2; }
  case "$1" in
    --cwd) CWD_ARG="$2" ;; --repo) REPO="$2" ;; --issue) N="$2" ;;
    *) echo "spectra-resume: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift 2
done
case "$N" in ''|0*|*[!0-9]*) echo "spectra-resume: --issue '$N' is not an issue number" >&2; exit 2 ;; esac
[ -n "$CWD_ARG" ] && [ -d "$CWD_ARG" ] && [ -n "$REPO" ] || { echo "spectra-resume: --cwd (a directory) and --repo are needed" >&2; exit 2; }
line() { printf '→ Phase 3b: %s\n' "$*"; }
stop() { line "stop: $*"; exit 1; }

OPEN=$(python3 "$HERE/spec-change.py" open-change --cwd "$CWD_ARG" --issue "$N" 2>/dev/null)
case "$(printf '%s' "$OPEN" | jq -r '.status // "error"' 2>/dev/null)" in
  open) line "apply $(printf '%s' "$OPEN" | jq -r .change)"; exit 0 ;;
  none) ;;
  *) stop "the list of open changes could not be read ($(printf '%s' "$OPEN" | jq -r '.reason // "no answer"' 2>/dev/null))" ;;
esac
DEFAULT=$(gh api "repos/$REPO" --jq .default_branch 2>/dev/null) && [ -n "$DEFAULT" ] || stop "the default branch of $REPO could not be read"
ADDED=$(git -C "$CWD_ARG" -c core.quotePath=false diff --no-renames --diff-filter=A --name-only "origin/$DEFAULT...HEAD" -- ":(top,glob)**/changes/archive/*-idd-$N-*/**" 2>/dev/null) \
  || stop "what this branch adds to origin/$DEFAULT could not be read"
NAMES=$(printf '%s\n' "$ADDED" | sed -nE "s#.*/changes/archive/[0-9]{4}-[0-9]{2}-[0-9]{2}-(idd-$N-[^/]+)/.*#\1#p" | awk '!seen[$(0)]++' | tr '\n' ' ')
[ -z "$NAMES" ] || { line "archived ${NAMES% }"
  AT=$(TZ=UTC git -C "$CWD_ARG" log -1 --no-merges --diff-filter=A --no-renames --date=format-local:%Y-%m-%dT%H:%M:%SZ --format=%cd "origin/$DEFAULT..HEAD" -- ":(top,glob)**/changes/archive/*-idd-$N-*/**" 2>/dev/null)
  line "the newest of them was archived at ${AT:-an unknown time: hold the change against the Diagnosis}"; exit 0; }
line "new"
