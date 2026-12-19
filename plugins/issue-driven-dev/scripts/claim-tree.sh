#!/usr/bin/env bash
# claim-tree.sh — the folder a PR-mode /idd-all run works in, settled before it makes or checks out a branch (#842).
#
# Usage: claim-tree.sh --cwd <dir> --issue <N or empty> --session-of <pid>
#
# Asks for the tree lock of <dir>. Free, or this session's own: <dir>. Held by another live session: the standalone
# clone of issue N (idd-clone.py create), locked in turn, so that the branch is not switched under the other session.
# stdout: the folder, on one line, and only on exit 0 and 5. stderr: what was decided.
#
# Exit (closed list):
#   0  work in the folder on stdout. A lock that cannot be written gives <dir> with a warning, as idd-implement Step 0.4 does (fail open).
#   2  usage
#   3  another live session works on this issue in its clone, or <dir> is such a clone and is held: two sessions on
#      one issue
#   5  the tree is held and the issue has no number yet (from scratch): stdout is <dir>, which belongs to the other
#      session. Write nothing there, the unattended marker included, until the branch setup asked again
#   4  the tree is held and the clone could not be made (the reason is above). Going on would change the branch under
#      the other session.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
say() { printf 'claim-tree: %s\n' "$*" >&2; }
usage() { echo "usage: claim-tree.sh --cwd <dir> --issue <N or empty> --session-of <pid>" >&2; exit 2; }

DIR="" N="" SESSION="" HAVE_N=""
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || usage
  case "$1" in
    --cwd) DIR="$2" ;;
    --issue) N="$2"; HAVE_N=1 ;;
    --session-of) SESSION="$2" ;;
    *) usage ;;
  esac
  shift 2
done
[ -n "$DIR" ] && [ -d "$DIR" ] && [ -n "$HAVE_N" ] && [ -n "$SESSION" ] || usage
case "$N" in *[!0-9]*) usage ;; esac

acquire() { bash "$HERE/idd-tree-lock.sh" acquire --repo "$1" --session-of "$SESSION"; }

acquire "$DIR"; rc=$?
case "$rc" in
  0) say "this session holds the tree lock of $DIR"; printf '%s\n' "$DIR"; exit 0 ;;
  2) usage ;;
  3) ;;
  *) say "⚠ the tree lock cannot be written (exit $rc) — working in $DIR without it"; printf '%s\n' "$DIR"; exit 0 ;;
esac

if python3 "$HERE/idd-clone.py" in-clone --cwd "$DIR" >/dev/null 2>&1; then
  say "another live session works in this clone ($DIR); end that session or let it finish"
  exit 3
fi
if [ -z "$N" ]; then
  say "$DIR is held by another live session; the issue has no number yet, so the folder is settled when the branch is made. Until then nothing of this run is written there"
  printf '%s\n' "$DIR"; exit 5
fi
CLONE="$(python3 "$HERE/idd-clone.py" create "$N" --repo-root "$DIR" | tail -1)"
if [ -z "$CLONE" ] || [ ! -d "$CLONE" ]; then
  say "$DIR is held by another live session and no clone could be made for #$N (the reason is above)"
  exit 4
fi
acquire "$CLONE"; rc=$?
if [ "$rc" = 3 ]; then
  say "another live session already works on #$N in $CLONE"
  exit 3
fi
[ "$rc" = 0 ] || say "⚠ the tree lock of the clone cannot be written (exit $rc) — going on without it"
say "$DIR is held by another live session → every phase of this run works in $CLONE, a clone of its own"
printf '%s\n' "$CLONE"
