#!/usr/bin/env bash
# catch-up.sh — bring the branch of a pull-request run up to the default branch before a verify round (#619).
#
# Usage: catch-up.sh --cwd <clone> --issue <N> --default <branch>
#
# When another pull request landed while the run worked, the close stage stops after verify ("the branch is behind"):
# the merged tree was never reviewed. Merging origin's default branch first makes the round review the tree that will
# be merged. A merge commit, never a rebase or a force push.
#
# stdout: one line, `→ Catch up: <word> — …`. The words (closed list):
#   current    nothing to bring in
#   merged     origin's default branch was merged: run the CI gate on the new HEAD before the verify round
#   conflict   the merge conflicts and was taken back; the branch is as it was. Verify goes on, and the close stage
#              will not merge while the branch is behind
#   skipped    not asked: the working tree has uncommitted changes of tracked files, the branch is not the issue's, or
#              git could not fetch or merge (its reason is on stderr), or a file that is here and not tracked stands
#              where the default branch tracks one; the branch is as it was
# Exit: 0 for each of them — a run goes on to its verify round in any case · 2 usage · 4 a merge that failed could not
# be taken back: stop, the working tree holds a half-made merge
set -u
CWD_ARG="" N="" DEFAULT=""
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || { echo "catch-up: $1 needs a value" >&2; exit 2; }
  case "$1" in
    --cwd) CWD_ARG="$2" ;; --issue) N="$2" ;; --default) DEFAULT="$2" ;;
    *) echo "catch-up: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift 2
done
case "$N" in ''|*[!0-9]*) echo "catch-up: --issue '$N' is not a number" >&2; exit 2 ;; esac
[ -d "$CWD_ARG" ] && [ -n "$DEFAULT" ] || { echo "catch-up: --cwd and --default are needed" >&2; exit 2; }
CWD_ARG=$(git -C "$CWD_ARG" rev-parse --show-toplevel) || { echo "catch-up: --cwd is not a git working tree" >&2; exit 2; }
g() { git -C "$CWD_ARG" "$@"; }
say() { printf '→ Catch up: %s\n' "$*"; exit 0; }

BRANCH=$(g branch --show-current)
case "$BRANCH" in "idd/$N"|"idd/$N-"*) ;; *) say "skipped — on '$BRANCH', not a branch of #$N" ;; esac
[ -z "$(g status --porcelain --untracked-files=no)" ] || say "skipped — tracked files have uncommitted changes"
g fetch -q origin "$DEFAULT" || say "skipped — origin/$DEFAULT could not be fetched"
NEW=$(g rev-parse --verify --quiet 'FETCH_HEAD^{commit}') || say "skipped — the commit of origin/$DEFAULT could not be read"
BASE="origin/$DEFAULT"; BEFORE=$(g rev-parse HEAD)
# $NEW, not the remote-tracking branch: a clone whose refspec leaves the branch out keeps an old one after the fetch
g merge-base --is-ancestor "$NEW" HEAD && say "current — $BRANCH holds all of $BASE"
# --no-overwrite-ignore is honored by a fast-forward only: a true merge writes over a file git ignores. Look first.
WAY=""
while IFS= read -r -d '' f; do
  { [ -e "$CWD_ARG/$f" ] || [ -L "$CWD_ARG/$f" ]; } && { WAY="$WAY$f "; continue; }
  # a file that is not tracked where the new path needs a folder: the merge would delete it
  p="$f"
  while case "$p" in */*) true ;; *) false ;; esac; do
    p="${p%/*}"
    { [ -L "$CWD_ARG/$p" ] || { [ -e "$CWD_ARG/$p" ] && [ ! -d "$CWD_ARG/$p" ]; }; } || continue
    [ -n "$(g --literal-pathspecs ls-files -- "$p")" ] || WAY="$WAY$p "
  done
done < <(g diff --name-only --no-renames --diff-filter=A -z HEAD "$NEW")
[ -z "$WAY" ] || say "skipped — $BASE tracks files that are here and not tracked: ${WAY}— move them away; put this line in the report"
COUNT=$(g rev-list --count "HEAD..$NEW")
if g merge -q --no-edit --no-overwrite-ignore -m "chore: merge $BASE before verify (#$N)" "$NEW" >&2; then
  say "merged — $COUNT commit(s) of $BASE are in $BRANCH now ($BEFORE → $(g rev-parse HEAD))"
fi
FILES=$(g diff --name-only --diff-filter=U | tr '\n' ' ')
g merge --abort 2>/dev/null   # without a merge to take back it does nothing; the next lines check the result
[ "$(g rev-parse HEAD)" = "$BEFORE" ] && [ -z "$(g status --porcelain --untracked-files=no)" ] \
  || { echo "catch-up: the failed merge could not be taken back in $CWD_ARG; stop and look at git status there" >&2; exit 4; }
[ -n "$FILES" ] && say "conflict — $BASE and $BRANCH both changed: ${FILES}— the branch is as it was; put this line in the report"
say "skipped — git did not merge $BASE (its reason is above)"
