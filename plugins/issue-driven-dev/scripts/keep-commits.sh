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
#               and a push publishes it, so nothing is pushed. no: verify judged the commits and found none. unverified:
#               verify has not judged them yet. The last two push; any other value does not.
#   yes is remembered, per branch, in the git configuration of the clone (branch.<B>.iddwithheld). While the record is
#   there every push of the branch is refused, whatever its history looks like by then. Two things clear it:
#     --repo R                 the gate answers `settled` for the present tip (close-stage.py: clean, not degraded, nothing
#                              for a person to settle). A cloud verify is degraded, so there only the person clears it.
#     --person-approved yes    the person said in this session that these commits may be published.
#   --check pushes nothing: exit 0 when the record allows a push, 3 when it does not.
#   --branch    the branch of the run. Lost or empty: the branch named idd/N or idd/N-*, when there is exactly one.
#   In a cloud session, before a push and in --check (#778, the rules of the former idd-online): origin must go to
#   github.com, the session's git proxy or a local path, and name the repository (--repo, else origin's own path); and
#   every commit the branch adds to the default branch is read (scripts/lib/cloud-session.sh, idd_cloud_commit_doubts).
#   A doubt there is withheld like a security finding, with the record above, until the person clears it; its lines
#   follow the `⚠` line. --person-approved yes also records the tip the person approved (branch.<B>.iddapproved): later
#   checks read only the commits after it. The push sends the branch only: no tag (push.followTags) and no submodule.
#
# One `→` or `⚠` line on stdout, for the report (and the `doubt:` and `identity:` lines of a withheld commit). Exit:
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

settled() { # the close stage's own answer about the present tip of the branch, over everything it adds to the default branch
  local def base; [ -n "$REPO" ] && def="$(gh api "repos/$REPO" --jq .default_branch 2>/dev/null)" \
    && base="$(git -C "$CWD" merge-base "origin/$def" "refs/heads/$BRANCH" 2>/dev/null)" && [ "$(python3 -I "$HERE/close-stage.py" gate --cwd "$CWD" --repo "$REPO" --issue "$N" \
    --sha "$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")" --base "$base" --read-only yes 2>/dev/null | jq -r .settled 2>/dev/null)" = true ]; }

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

KEY="branch.$BRANCH.iddwithheld"
if git -C "$CWD" config --local --get "$KEY" > /dev/null; then
  if [ "$APPROVED" = yes ]; then why="the person approved the push"
  elif [ "$SECURITY" != yes ] && settled; then why="verify of its present commit is clean"
  else
    printf '⚠ NOT pushed: commits of %s were withheld because of a security finding or a doubt in its commits. %s. A clean, complete verify of the present commit clears this, or a person who checked them says that they may be published (--person-approved yes).\n' "$BRANCH" "$LOST"
    exit 3
  fi
  git -C "$CWD" config --local --unset-all "$KEY" || lost 3 "the record $KEY could not be cleared"
  echo "→ $BRANCH is no longer withheld: $why."
fi

# #778: in a cloud session no push goes elsewhere than origin's repository, and none publishes a doubt a person has not seen
cloud_gate() {
  local repo why def base doubts
  repo="${REPO:-$(git -C "$CWD" remote get-url origin 2>/dev/null | sed -E 's#/+$##; s#\.git$##; s#^.*[:/]([^/:]+/[^/:]+)$#\1#')}"
  why="$(idd_cloud_origin_check "$CWD" "$repo")" || { printf '⚠ NOT pushed: %s. %s.\n' "$why" "$LOST"; exit 3; }
  local tip seen
  tip="$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")"
  if [ "$APPROVED" = yes ]; then git -C "$CWD" config --local "branch.$BRANCH.iddapproved" "$tip" 2>/dev/null; return 0; fi
  def="$(git -C "$CWD" ls-remote --symref origin HEAD 2>/dev/null | sed -n 's#^ref: refs/heads/\(.*\)[[:space:]]HEAD$#\1#p')"
  # where origin does not answer, the tracking ref stands in: an older one only makes the range longer
  local ref
  if [ -n "$def" ] && git -C "$CWD" fetch -q origin "refs/heads/$def" 2>/dev/null; then ref=FETCH_HEAD
  else
    for ref in "refs/remotes/origin/${def:-HEAD}" refs/remotes/origin/HEAD refs/remotes/origin/main refs/remotes/origin/master ""; do
      [ -z "$ref" ] || ! git -C "$CWD" rev-parse -q --verify "$ref" > /dev/null || break
    done
  fi
  [ -n "$ref" ] && base="$(git -C "$CWD" merge-base "$ref" "refs/heads/$BRANCH" 2>/dev/null)" \
    || lost 1 "origin's default branch cannot be read, so the commits of $BRANCH could not be checked before a push"
  # what the person approved is not asked again: only the commits after it are read
  seen="$(git -C "$CWD" config --local --get "branch.$BRANCH.iddapproved" 2>/dev/null)"
  [ -z "$seen" ] || ! git -C "$CWD" merge-base --is-ancestor "$seen" "$tip" 2>/dev/null \
    || ! git -C "$CWD" merge-base --is-ancestor "$base" "$seen" 2>/dev/null || base="$seen"
  doubts="$(idd_cloud_commit_doubts "$CWD" "$base" "refs/heads/$BRANCH")" && return 0
  git -C "$CWD" config --local "$KEY" "$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")" 2>/dev/null
  printf '⚠ NOT pushed: the commits of %s hold something a person must see before they are published. %s: show these lines, and when the person says that the commits may be published, run this again with --person-approved yes.\n%s\n' \
    "$BRANCH" "$LOST" "$doubts"
  exit 3
}
if [ "$CHECK" = yes ]; then
  ! idd_is_cloud_session || cloud_gate
  exit 0
fi
[ "$APPROVED" != yes ] || SECURITY=no

DIRTY=""
[ -z "$(git -C "$CWD" status --porcelain 2>/dev/null)" ] || DIRTY=" The working tree also holds changes that are not committed: those are not kept."
# Are the commits safe without a push? Ask origin, not the tracking refs, which can be old: it has the branch at this tip, or
# the tip is in its default branch. When origin does not answer, push.
TIP="$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")"; AHEAD="an unknown number of"
DEF="$(git -C "$CWD" ls-remote --symref origin HEAD 2>/dev/null | sed -n 's#^ref: refs/heads/\(.*\)[[:space:]]HEAD$#\1#p')"
if [ "$(git -C "$CWD" ls-remote origin "refs/heads/$BRANCH" 2>/dev/null | cut -f1)" = "$TIP" ]; then AHEAD=0
elif [ -n "$DEF" ] && git -C "$CWD" fetch -q origin "refs/heads/$DEF" 2>/dev/null; then
  AHEAD="$(git -C "$CWD" rev-list --count "FETCH_HEAD..$TIP" 2>/dev/null)" || AHEAD="an unknown number of"
fi
[ "$AHEAD" != 0 ] || { echo "→ $BRANCH has no commit that is not on origin.$DIRTY"; exit 0; }
if [ "$SECURITY" != no ] && [ "$SECURITY" != unverified ]; then
  if [ "$SECURITY" = yes ]; then
    why="verify reported a security vulnerability"
    git -C "$CWD" config --local "$KEY" "$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")" \
      || why="$why (and that could not be recorded in this clone: do not push the branch later either)"
  else why="--security must be yes, no or unverified (got '$SECURITY')"; fi
  printf '⚠ NOT pushed: %s, and a push would publish the commits of %s (%s). %s: check them, and push the branch yourself before that if they may be public.%s\n' \
    "$why" "$BRANCH" "$AHEAD" "$LOST" "$DIRTY"
  exit 3
fi
cloud_gate
if git -C "$CWD" push --no-follow-tags --recurse-submodules=no -u origin "refs/heads/$BRANCH:refs/heads/$BRANCH" >&2; then
  echo "→ Cloud session: pushed $BRANCH ($AHEAD commit(s)) to keep them; no pull request was opened.$DIRTY"
else
  lost 1 "git push of $BRANCH failed (git's reason is above)"
fi
