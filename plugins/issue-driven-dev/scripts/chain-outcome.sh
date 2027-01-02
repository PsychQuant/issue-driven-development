#!/usr/bin/env bash
# chain-outcome.sh — how did the run of one issue in a chain end, and may its cluster branch be published? (#384, #891)
#
# Usage: chain-outcome.sh --cwd <clone> --repo <owner/repo> --issue <N> --base <ref> --branch <cluster branch>
#          --before <commit> --security-left <yes|no|"">
#
# chain-queue.py record calls it after each issue of a chain (#457). --before is the commit at HEAD when the sub-run began. --security-left is the
# judgement only the model can make: `no` when none of the Blocking, In-scope fix and Needs decision rows of the newest
# verify report about HEAD is a security vulnerability; anything but `no` counts as yes.
#
# Stdout: `<outcome> <phase>`, for `open` also a line with the rows that are left. Closed list, the first that holds:
#   verified  the Phase field says verified, close-stage.py gate says clean for HEAD, and nobody said `yes`. The issue body is
#             written by its author too, so the Phase field alone is no answer
#   meeting   run-route.sh says that the run took the route of a meeting
#   open      the Phase is needs-fix, and the report about HEAD has 0 Blocking, 0 Needs decision, every requirement met and an
#             In-scope fix row, none of them a security vulnerability (#891)
#   failed    everything else
# The phase is that of the one `## Current Status` section (lib/current_status_splice.py), `unknown` when it has none.
#
# A run that is not a meeting, whose commit the gate does not call clean, and whose rows nobody cleared is recorded in the
# clone, `branch.<cluster branch>.iddwithheld`: Phase 3 pushes nothing while that is there. What the Phase field says does not
# matter for it. Only a run that surely added nothing is left out: HEAD is still --before, no commit of the branch names the
# issue, and this account posted no verify report.
#
# Exit: 0 answered, and the record is written where it is due · 1 the record is due and could not be written · 2 usage
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CWD_ARG="" REPO="" N="" BASE="" BRANCH="" BEFORE="" SEC=""
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || { echo "chain-outcome: $1 needs a value" >&2; exit 2; }
  case "$1" in
    --cwd) CWD_ARG="$2" ;; --repo) REPO="$2" ;; --issue) N="$2" ;; --base) BASE="$2" ;;
    --branch) BRANCH="$2" ;; --before) BEFORE="$2" ;; --security-left) SEC="$2" ;;
    *) echo "chain-outcome: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift 2
done
case "$N" in ''|*[!0-9]*) echo "chain-outcome: --issue '$N' is not a number" >&2; exit 2 ;; esac
[ -n "$CWD_ARG" ] && [ -n "$REPO" ] && [ -n "$BASE" ] && [ -n "$BRANCH" ] \
  || { echo "chain-outcome: --cwd, --repo, --base and --branch are needed" >&2; exit 2; }

TIP=$(git -C "$CWD_ARG" rev-parse HEAD 2>/dev/null)
PHASE=$(gh api "repos/$REPO/issues/$N" --jq '.body // ""' 2>/dev/null | python3 "$HERE/lib/current_status_splice.py" phase 2>/dev/null)
[ -n "$PHASE" ] || PHASE=unknown
GATE=$(python3 "$HERE/close-stage.py" gate --cwd "$CWD_ARG" --repo "$REPO" --issue "$N" --sha "$TIP" --read-only yes)
said() { printf '%s' "$GATE" | jq -r "$1" 2>/dev/null; }   # a jq expression over the answer of the gate; nothing when there is none
CLEAN=no; [ "$(said .status)" != clean ] || CLEAN=yes

[ "$PHASE:$CLEAN" != verified:yes ] || [ "$SEC" = yes ] || { echo "verified verified"; exit 0; }
ROUTE=$(bash "$HERE/run-route.sh" --cwd "$CWD_ARG" --repo "$REPO" --issue "$N" --base "$BASE")
[ "$ROUTE" != meeting ] || [ "$SEC" = yes ] || { echo "meeting $PHASE"; exit 0; }

HELD=no
if [ "$SEC" = yes ]; then HELD=yes
elif [ "$CLEAN" = no ] && [ "$SEC" != no ]; then
  HELD=yes
  # the reason close-stage.py gives when it read the comments and found no report; any other reason leaves the doubt
  if [ "$ROUTE" = other ] && [ -n "$TIP" ] && [ "$TIP" = "$BEFORE" ] \
     && [ "$(said '.reason | startswith("no verify report by this account")')" = true ]; then HELD=no; fi
fi
if [ "$HELD" = yes ]; then
  echo "failed $PHASE"
  echo "⚠ #$N left a security vulnerability open, or nobody could say that it did not (--security-left '$SEC', gate: $(said '.status // "no answer"')): its root fails, and Phase 3 pushes nothing" >&2
  git -C "$CWD_ARG" config --local --add "branch.$BRANCH.iddwithheld" "#$N" \
    || { echo "⚠ the record for Phase 3 could not be written: do not push $BRANCH" >&2; exit 1; }
  exit 0
fi

OPEN=""
[ "$PHASE" != needs-fix ] || [ "$SEC" != no ] || OPEN=$(said 'select(.status == "not_clean" and .blocking == 0 and .needs_decision == 0 and .coverage_complete == true and .in_scope > 0)
    | (.in_scope_rows | map("row \(.row) (\(.severity)): \(.finding[:80])") | join("; ")) + " — " + .verify_url')
if [ -n "$OPEN" ]; then printf 'open %s\n%s\n' "$PHASE" "$OPEN"; else echo "failed $PHASE"; fi
