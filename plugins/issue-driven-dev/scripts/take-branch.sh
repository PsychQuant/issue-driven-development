#!/usr/bin/env bash
# take-branch.sh — the name idd/<N>-<slug> (or idd/<N>) is taken: which branch does this run of /idd-all work on? (#391)
#
# Usage: take-branch.sh --cwd <clone> --repo <owner/repo> --branch <name> --default <branch>
#
# Called by Phase 0.5 of idd-all when <name> is a branch of the clone or of origin and the existing-work check did not
# name it as work to continue. Nobody is asked, and no commit is dropped. It checks the branch out and prints its name
# as the last line of stdout; stderr says which row applied. The rows, first match wins (closed list):
#   the branch is here and all its commits are on origin's default branch, and origin has no branch of that name
#       → it is moved to origin's default branch as it is now, and used
#   the tip, here or on origin, is the head of a merged pull request (a leftover of work that landed)
#       → it is left as it is; a new branch <name>-2, -3, …
#   the branch is here with other commits
#       → it is used, as a resumed run uses it, and brought up to origin's when origin only added to it
#   the branch is only on origin, the list of merged pull requests was read whole, and a commit of it that is not on the
#   default branch names the issue ((#N) at the end of its subject, or a line `Refs #N`)
#       → it is checked out and used: work of this issue that never landed
#   the branch is only on origin otherwise (nothing unmerged, or it cannot be told)
#       → it is left as it is; a new branch <name>-2, -3, …
#
# Exit: 0 done · 2 usage · 1 stop, nothing lost: git or GitHub did not answer; the branch here and on origin have
# different commits; or a checkout would write over a file git ignores (git names it).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CWD_ARG="" REPO="" BRANCH="" DEFAULT=""
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || { echo "take-branch: $1 needs a value" >&2; exit 2; }
  case "$1" in
    --cwd) CWD_ARG="$2" ;; --repo) REPO="$2" ;; --branch) BRANCH="$2" ;; --default) DEFAULT="$2" ;;
    *) echo "take-branch: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift 2
done
[ -d "$CWD_ARG" ] && [ -n "$REPO" ] && [ -n "$BRANCH" ] && [ -n "$DEFAULT" ] || { echo "take-branch: --cwd, --repo, --branch and --default are needed" >&2; exit 2; }

g() { git -C "$CWD_ARG" "$@"; }
say() { printf 'take-branch: %s\n' "$*" >&2; }
stop() { say "$*"; exit 1; }
tip() { g rev-parse --verify --quiet "$1^{commit}"; }
MOVE="git's reason is above; when it names files, they are files git ignores here and that branch tracks: move them away first"

g fetch -q origin "$DEFAULT" || stop "could not fetch origin/$DEFAULT (git's reason is above)"
BASE="origin/$DEFAULT"
LOCAL=$(tip "refs/heads/$BRANCH") || LOCAL=""
REMOTE=$(tip "refs/remotes/origin/$BRANCH") || REMOTE=""
[ -n "$LOCAL$REMOTE" ] || stop "there is no branch $BRANCH, here or on origin"

new_branch() { # why
  local n=2 stem="${BRANCH%-}"   # idd/<N>-, the name a title without a slug had before #935, gives idd/<N>-2
  while [ -n "$(tip "refs/heads/$stem-$n")$(tip "refs/remotes/origin/$stem-$n")" ]; do n=$((n + 1)); done
  g checkout -q --no-overwrite-ignore --no-track -b "$stem-$n" "$BASE" >&2 || stop "could not make $stem-$n from $BASE ($MOVE)"
  say "$BRANCH $1 → left as it is; a new branch $stem-$n from $BASE"
  printf '%s\n' "$stem-$n"; exit 0
}

if [ -n "$LOCAL" ] && [ -z "$REMOTE" ] && g merge-base --is-ancestor "$LOCAL" "$BASE"; then
  OTHER=$(g worktree list --porcelain | awk -v b="branch refs/heads/$BRANCH" '/^worktree /{w=substr($0, 10)} $0 == b {print w}')
  [ -z "$OTHER" ] || [ "$(g branch --show-current)" = "$BRANCH" ] || new_branch "is checked out in $OTHER"
  g checkout -q --no-overwrite-ignore --no-track -B "$BRANCH" "$BASE" >&2 || stop "could not move $BRANCH to $BASE ($MOVE)"
  g branch --unset-upstream "$BRANCH" 2>/dev/null   # the meeting unwind reads the upstream
  say "$BRANCH holds no commit of its own → used again, from $BASE"
  printf '%s\n' "$BRANCH"; exit 0
fi

HEADS="" READ_WHOLE=""
if PRS=$(bash "$HERE/lib/gh-rest.sh" pr-list --repo "$REPO" --state merged --limit 100 --json headRefOid 2>/dev/null) \
   && COUNT=$(printf '%s' "$PRS" | jq -er 'length' 2>/dev/null) && HEADS=$(printf '%s' "$PRS" | jq -r '.[].headRefOid' 2>/dev/null); then
  [ "$COUNT" -ge 100 ] || READ_WHOLE=yes
fi
for t in "$LOCAL" "$REMOTE"; do
  [ -n "$t" ] && printf '%s\n' "$HEADS" | grep -qxF "$t" && new_branch "is the head of a merged pull request"
done
if [ -z "$LOCAL" ]; then
  N="${BRANCH#idd/}"; N="${N%%-*}"
  if [ -n "$READ_WHOLE" ] && g log --format='%x1e%s%n%b' "$BASE..$REMOTE" | python3 -c '
import re, sys
n = sys.argv[1]
for c in sys.stdin.read().split("\x1e"):
    subject, _, body = c.lstrip("\n").partition("\n")
    if n.isdigit() and (re.search(r"\(#%s\)\s*$" % n, subject) or re.search(r"(?mi)^refs\b.*#%s(?!\d)" % n, body)):
        sys.exit(0)
sys.exit(1)' "$N"; then
    g checkout -q --no-overwrite-ignore -b "$BRANCH" "origin/$BRANCH" >&2 || stop "could not check out $BRANCH from origin ($MOVE)"
    say "$BRANCH is on origin with commits of #$N that never landed → the run goes on with it"
    printf '%s\n' "$BRANCH"; exit 0
  fi
  new_branch "is on origin, and it cannot be told that it holds unmerged work of this issue"
fi

g checkout -q --no-overwrite-ignore "$BRANCH" >&2 || stop "could not check out $BRANCH ($MOVE)"
if [ -n "$REMOTE" ] && ! g merge-base --is-ancestor "$REMOTE" HEAD; then
  g merge -q --ff-only --no-overwrite-ignore "$REMOTE" >&2 || stop "$BRANCH here and on origin have different commits, or bringing it up to date would write over a file (git's reason is above): bring them together by hand"
fi
say "$BRANCH holds commits that are not on $BASE → the run goes on with it"
printf '%s\n' "$BRANCH"
