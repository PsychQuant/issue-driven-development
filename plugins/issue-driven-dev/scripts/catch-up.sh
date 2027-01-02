#!/usr/bin/env bash
# catch-up.sh — bring the branch of a pull-request run up to the default branch before a verify round (#619).
#
# Usage: catch-up.sh --cwd <clone> --issue <N> --default <branch> [--keep-conflict yes]
#
# When another pull request landed while the run worked, the close stage stops after verify ("the branch is behind"):
# the merged tree was never reviewed. Merging origin's default branch first makes the round review the tree that will
# be merged. A merge commit, never a rebase or a force push.
#
# stdout: `→ Catch up: <word> — …`, one line. The words (closed list):
#   current    nothing to bring in
#   merged     origin's default branch was merged: run the CI gate on the new HEAD before the verify round
#   conflict   the merge conflicts and was taken back; the branch is as it was. Verify goes on, and the close stage
#              will not merge while the branch is behind
#   conflict-kept   only with --keep-conflict yes (a pull request that a run took over, #996): the merge conflicts and is left
#              half made, with the files named. Resolve them and commit the merge, or take it back with git merge --abort
#              (references/pr-takeover.md)
#   skipped    not asked: the working tree has uncommitted changes of tracked files, the branch is not the issue's (by its
#              name, or as the branch of the pull request the run took over: close-stage.py own-branch), or
#              git could not fetch or merge (its reason is on stderr), or a file that is here and not tracked stands
#              where the default branch tracks one; the branch is as it was
# After `merged`, one more line for each CHANGELOG.md where what the branch added is now below a version that the default
# branch has released (#897): `→ Changelog: <path> line <n> is below [<version>] — …`, with every such place, and
# `lines <n>-<m> are below` where the branch replaced lines and added some in one place. A release turned [Unreleased] into
# that version while the branch was open, and git merges such an entry without a conflict. It is advice: nothing is moved.
# Exit: 0 for each of them — a run goes on to its verify round in any case · 2 usage · 4 a merge that failed could not
# be taken back: stop, the working tree holds a half-made merge
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CWD_ARG="" N="" DEFAULT="" KEEP=no
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || { echo "catch-up: $1 needs a value" >&2; exit 2; }
  case "$1" in
    --cwd) CWD_ARG="$2" ;; --issue) N="$2" ;; --default) DEFAULT="$2" ;; --keep-conflict) KEEP="$2" ;;
    *) echo "catch-up: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift 2
done
case "$N" in ''|*[!0-9]*) echo "catch-up: --issue '$N' is not a number" >&2; exit 2 ;; esac
[ -d "$CWD_ARG" ] && [ -n "$DEFAULT" ] || { echo "catch-up: --cwd and --default are needed" >&2; exit 2; }
case "$KEEP" in yes|no) ;; *) echo "catch-up: --keep-conflict is yes or no" >&2; exit 2 ;; esac
RUN_AT="$CWD_ARG"   # the folder the run was started in, which has its record: it can be below the top of the clone
CWD_ARG=$(git -C "$CWD_ARG" rev-parse --show-toplevel) || { echo "catch-up: --cwd is not a git working tree" >&2; exit 2; }
g() { git -C "$CWD_ARG" "$@"; }
say() { printf '→ Catch up: %s\n' "$*"; exit 0; }
# #897: where the merged file has lines with text over $NEW's below a version heading $NEW has too. A hunk that adds no more
# lines than it takes away is a correction, not an entry. One that only adds is named by its first line. One that also takes
# lines away is named with all of its lines: git does not say which of them are the entry. Where git or awk fails, no line.
changelog_note() {
  local f at
  while IFS= read -r -d '' f; do
    at=$(awk '
      part == 1 { if ($0 ~ /^## +\[?v?[0-9]/) released[$0] = 1; next }
      part == 2 { if ($0 !~ /^@@ /) next
                  was = split($2, a, ",") > 1 ? a[2] + 0 : 1; now = split($3, b, ",") > 1 ? b[2] + 0 : 1
                  if (now > was) for (i = 0; i < now; i++) added[substr(b[1], 2) + i] = was ? "mixed " NR : NR
                  next }
      /^## / { head = $0 }
      (FNR in added) && /[^ \t\r]/ && (head in released) {
        if (added[FNR] head != place) { place = added[FNR] head; n++; from[n] = FNR; mixed[n] = added[FNR] ~ /^mixed/
          ver[n] = head; sub(/^## +\[?/, "", ver[n]); sub(/[^0-9A-Za-z.+_-].*/, "", ver[n]) }
        last[n] = FNR }
      END { for (i = 1; i <= n; i++) { many = mixed[i] && last[i] > from[i]; any = any || many
              printf "%s%s below [%s]", (i > 1 ? ", " : ""), many ? "lines " from[i] "-" last[i] " are" : "line " from[i] " is", ver[i] }
            if (n) print (any ? " (a range can also hold text this branch only corrected)" : "") }
    ' part=1 <(g show "$NEW:$f") part=2 <(g diff --no-color --no-ext-diff --no-textconv -U0 --inter-hunk-context=0 "$NEW" HEAD -- ":(top,literal)$f") \
      part=3 <(g show "HEAD:$f") 2>/dev/null)
    [ -z "$at" ] || printf '→ Changelog: %s %s — git merged what this branch added below a released version. Unless an entry belongs to that version, move it back to [Unreleased] and commit before the verify round\n' "$f" "$at"
  done < <(g diff --name-only --no-renames --diff-filter=M -z "$NEW" HEAD -- ':(top,glob)**/CHANGELOG.md')
}

BRANCH=$(g branch --show-current)
case "$BRANCH" in "idd/$N"|"idd/$N-"*) ;;
  *) python3 "$HERE/close-stage.py" own-branch --cwd "$RUN_AT" --issue "$N" --branch "$BRANCH" > /dev/null 2>&1 || say "skipped — on '$BRANCH', not a branch of #$N" ;; esac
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
  printf '→ Catch up: %s\n' "merged — $COUNT commit(s) of $BASE are in $BRANCH now ($BEFORE → $(g rev-parse HEAD))"
  changelog_note; exit 0
fi
FILES=$(g diff --name-only --diff-filter=U | tr '\n' ' ')
if [ "$KEEP" = yes ] && [ -n "$FILES" ]; then
  say "conflict-kept — $BASE and $BRANCH both changed: ${FILES}— the merge is half made: resolve these files, or take it back with git merge --abort"
fi
g merge --abort 2>/dev/null   # without a merge to take back it does nothing; the next lines check the result
[ "$(g rev-parse HEAD)" = "$BEFORE" ] && [ -z "$(g status --porcelain --untracked-files=no)" ] \
  || { echo "catch-up: the failed merge could not be taken back in $CWD_ARG; stop and look at git status there" >&2; exit 4; }
[ -n "$FILES" ] && say "conflict — $BASE and $BRANCH both changed: ${FILES}— the branch is as it was; put this line in the report"
say "skipped — git did not merge $BASE (its reason is above)"
