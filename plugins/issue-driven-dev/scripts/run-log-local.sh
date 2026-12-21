#!/usr/bin/env bash
# run-log-local.sh — keep a multi-finding run log that quotes a third party on this machine (#421).
#
# The run log of /idd-issue multi-finding mode keeps each finding's quote verbatim and is committed by default (so a
# run can be continued on another machine). A quote from a chat, a transcript or a letter is someone else's words, and
# third-party verbatim content does not go to the remote, even in a private repository. The maintainer's decision
# (2026-12-17): when any finding is marked third-party in the Stage 3 preview, the whole run log is written locally
# only — no schema change, no side file. Old run logs that were committed are left as they are. The general
# "content entering the repository" gate is #395; this covers the run log only.
#
# Usage: run-log-local.sh --count <N> --run-id <id> --path <jsonl path, relative to the working directory>
#   --count  how many rows of the confirmed Stage 3 preview are marked [third party]. Anything but a whole number
#            (empty, for example, when it was never set) counts as third-party: when it cannot be told, nothing is
#            committed.
#
# stdout: `third-party-local` when the run log must stay local, nothing when the count is 0.
# When it prints `third-party-local` inside a git work tree, the path is added to <git dir>/info/exclude (one block
# per run id, scripts/git-ignore-block.sh), so `git add -A` does not take it either; .gitignore is not touched.
# Outside a git work tree there is nothing to commit and nothing is written.
# Exit: 0; 2 on a usage error (stdout empty — the caller treats that as third-party too).

set -u

COUNT="" COUNT_SET="" RUN_ID="" JPATH=""
while [ $# -gt 0 ]; do
  case "$1" in
    --count)  [ $# -ge 2 ] || { echo "✗ run-log-local: --count needs a value" >&2; exit 2; }; COUNT="$2"; COUNT_SET=1; shift 2 ;;
    --run-id) [ $# -ge 2 ] || { echo "✗ run-log-local: --run-id needs a value" >&2; exit 2; }; RUN_ID="$2"; shift 2 ;;
    --path)   [ $# -ge 2 ] || { echo "✗ run-log-local: --path needs a value" >&2; exit 2; }; JPATH="$2"; shift 2 ;;
    *) echo "✗ run-log-local: unknown argument '$1'" >&2; exit 2 ;;
  esac
done
[ -n "$COUNT_SET" ] && [ -n "$RUN_ID" ] && [ -n "$JPATH" ] \
  || { echo "✗ run-log-local: --count, --run-id and --path are all needed" >&2; exit 2; }

case "$COUNT" in
  0) exit 0 ;;
esac

echo "third-party-local"
case "$COUNT" in
  [1-9]|[1-9][0-9]|[1-9][0-9][0-9]) WHY="a finding quotes a third party" ;;
  *) WHY="the number of third-party findings was not given (THIRD_PARTY_FINDINGS='$COUNT'), so it cannot be told that none does" ;;
esac
if GITDIR=$(git rev-parse --absolute-git-dir 2>/dev/null); then
  PREFIX=$(git rev-parse --show-prefix 2>/dev/null) || PREFIX=""
  bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/git-ignore-block.sh" --target "$GITDIR/info/exclude" \
      --marker "IDD run log with third-party words $RUN_ID (#421)" --direction exclude -- "/$PREFIX$JPATH" >/dev/null \
    || echo "⚠ Stage 4.5: could not add $JPATH to .git/info/exclude — do not commit it" >&2
fi
echo "ℹ Stage 4.5: $WHY, so the run log stays on this machine and is not committed (#421)." >&2
exit 0
