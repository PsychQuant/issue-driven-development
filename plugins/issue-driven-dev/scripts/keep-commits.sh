#!/usr/bin/env bash
# keep-commits.sh — a cloud run of /idd-all ends before Phase 5: keep its commits (#416, capability cloud-session-runtime).
#
# A commit that was not pushed is lost with the container of a Claude Code cloud session. Every way a cloud run ends
# without Phase 5 calls this one step: it pushes the branch of the issue and opens no pull request. Outside a cloud
# session it does nothing and prints nothing — the commits stay on the local branch, as before.
#
#   keep-commits.sh --cwd DIR --issue N --security yes|no|unverified [--branch B] [--repo R] [--person-approved yes]
#   keep-commits.sh --check yes --cwd DIR --issue N --branch B --repo R      (Phase 5, before its own push; cloud or not)
#
#   --security  yes when verify reported a security vulnerability among the findings to fix: a commit can carry a secret,
#               and a push publishes it, so nothing is pushed. unverified: verify has not judged the commits yet; a branch
#               that was resumed (branch.<B>.iddresumed, set where it is checked out) is then of unknown content and not
#               pushed, a new one is pushed. no: verify judged them and found none. Any other value does not push.
#   yes is remembered: the tip of the branch goes into the git configuration of the clone (branch.<B>.iddwithheld). A later
#   push that would publish any commit withheld then is refused, whatever --security says, until
#     --repo R                 a clean verify report of the present tip, over all its commits, clears the record (asked here,
#                              of close-stage.py gate), or
#     --person-approved yes    the person said in this session that these commits may be published.
#   --check pushes nothing: exit 0 when the record allows a push, 3 when it does not.
#   --branch    the branch of the run. Lost or empty: the branch named idd/N or idd/N-*, when there is exactly one.
#
# One `→` or `⚠` line on stdout, for the report. Exit:
#   0  nothing to do, or pushed          1  the push failed          3  not pushed on purpose
#   2  which branch to push could not be told (no branch, another name, more than one)
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/cloud-session.sh"

CWD="" N="" BRANCH="" SECURITY="" REPO="" APPROVED="" CHECK=""
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
while [ $# -gt 0 ]; do
  case "$1" in
    --cwd) CWD="${2-}" ;; --issue) N="${2-}" ;; --branch) BRANCH="${2-}" ;; --security) SECURITY="${2-}" ;;
    --repo) REPO="${2-}" ;; --person-approved) APPROVED="${2-}" ;; --check) CHECK="${2-}" ;;
    *) echo "keep-commits.sh: unknown argument '$1'" >&2; exit 2 ;;
  esac
  shift; [ $# -eq 0 ] || shift
done
[ "$CHECK" = yes ] || idd_is_cloud_session || exit 0

unpushed() { git -C "$CWD" rev-list --count "$1" --not --remotes=origin 2>/dev/null; }
withheld() { # does the branch hold a commit that was withheld and is not on origin? Prints the recorded tips that say so
  local sha base
  git -C "$CWD" config --local --get-regexp '^branch\..*\.iddwithheld$' 2>/dev/null | sed 's/.* //' | while IFS= read -r sha; do
    base="$(git -C "$CWD" merge-base "$sha" "refs/heads/$BRANCH" 2>/dev/null)" || continue
    [ "$(unpushed "$base")" = 0 ] || echo "$sha"
  done; }
release() { # forget the records that hold for this branch
  local sha; for sha in $(withheld); do
    git -C "$CWD" config --local --get-regexp '^branch\..*\.iddwithheld$' | grep -F " $sha" | sed "s/ $sha\$//" \
      | while IFS= read -r key; do git -C "$CWD" config --local --unset-all "$key" "^$sha\$"; done
  done; }
cleared() { # a clean verify of the present tip, of everything that is not on the default branch
  local tip def base
  [ -n "$REPO" ] && tip="$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")" \
    && def="$(gh api "repos/$REPO" --jq .default_branch 2>/dev/null)" && base="$(git -C "$CWD" merge-base "origin/$def" "$tip" 2>/dev/null)" \
    && [ "$(python3 -I "$HERE/close-stage.py" gate --cwd "$CWD" --repo "$REPO" --issue "$N" --sha "$tip" --base "$base" --read-only yes 2>/dev/null \
            | jq -r '"\(.status) \(.rejected // 0)"' 2>/dev/null)" = "clean 0" ]; }

LOST="They exist only in this container and are lost when the session ends"
lost() { printf '⚠ The commits of this run were not pushed: %s. %s.\n' "$2" "$LOST"; exit "$1"; }

case "$N" in ''|*[!0-9]*) lost 2 "the issue number is '$N'" ;; esac
[ -n "$CWD" ] && git -C "$CWD" rev-parse --git-dir > /dev/null 2>&1 || lost 2 "'$CWD' is not a git repository (--cwd)"
if [ -z "$BRANCH" ]; then
  BRANCH="$(git -C "$CWD" for-each-ref --format='%(refname:short)' "refs/heads/idd/$N" "refs/heads/idd/$N-*")"
fi
# the naming rule of check-existing-work.sh; it also keeps the default branch out
case "$BRANCH" in
  '') echo "→ No branch of #$N in this clone: no commits to keep."; exit 0 ;;
  *$'\n'*) lost 2 "#$N has more than one branch here ($(printf '%s' "$BRANCH" | tr '\n' ' ')); name one with --branch" ;;
  "idd/$N"|"idd/$N-"*) ;;
  *) lost 2 "'$BRANCH' is not a branch of #$N (idd/$N-…)" ;;
esac
git -C "$CWD" show-ref --verify --quiet "refs/heads/$BRANCH" || lost 2 "there is no local branch '$BRANCH'"

# the record of an earlier refusal comes before everything else
if [ -n "$(withheld)" ]; then
  if [ "$APPROVED" = yes ]; then release; echo "→ The record of withheld commits on $BRANCH was cleared: the person approved the push."
  elif [ "$SECURITY" != yes ] && cleared; then release; echo "→ The record of withheld commits on $BRANCH was cleared: verify of its present tip is clean."; [ "$SECURITY" != unverified ] || SECURITY=no
  else
    [ "$SECURITY" != yes ] || git -C "$CWD" config --local --add "branch.$BRANCH.iddwithheld" "$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")"
    printf '⚠ NOT pushed: %s holds commits that were withheld because of a security finding. %s. A clean verify of the present commit clears this, or a person who checked them says that they may be published (--person-approved yes).\n' "$BRANCH" "$LOST"
    exit 3
  fi
fi
[ "$CHECK" != yes ] || exit 0
[ "$APPROVED" != yes ] || SECURITY=no
[ "$SECURITY" != unverified ] || [ "$(git -C "$CWD" config --local --get "branch.$BRANCH.iddresumed")" = true ] || SECURITY=no

DIRTY=""
[ -z "$(git -C "$CWD" status --porcelain 2>/dev/null)" ] || DIRTY=" The working tree also holds changes that are not committed: those are not kept."
AHEAD="$(unpushed "refs/heads/$BRANCH")" || AHEAD=unknown
[ "$AHEAD" != 0 ] || { echo "→ $BRANCH has no commit that is not on origin.$DIRTY"; exit 0; }
if [ "$SECURITY" != no ]; then
  case "$SECURITY" in
    yes) why="verify reported a security vulnerability"
         git -C "$CWD" config --local --add "branch.$BRANCH.iddwithheld" "$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")" \
           || why="$why (and that could not be recorded in this clone: do not push it later either)" ;;
    unverified) why="verify has not judged these commits, and the branch comes from an earlier run" ;;
    *) why="--security must be yes, no or unverified (got '$SECURITY')" ;;
  esac
  printf '⚠ NOT pushed: %s, and a push would publish the commits of %s (%s). %s: check them, and push the branch yourself before that if they may be public.%s\n' \
    "$why" "$BRANCH" "$AHEAD" "$LOST" "$DIRTY"
  exit 3
fi
if git -C "$CWD" push -u origin "refs/heads/$BRANCH:refs/heads/$BRANCH" >&2; then
  echo "→ Cloud session: pushed $BRANCH ($AHEAD commit(s)) to keep them; no pull request was opened.$DIRTY"
else
  lost 1 "git push of $BRANCH failed (git's reason is above)"
fi
