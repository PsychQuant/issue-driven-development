#!/usr/bin/env bash
# keep-commits.sh — a cloud run of /idd-all ends before Phase 5: keep its commits (#416, capability cloud-session-runtime).
#
# A commit that was not pushed is lost with the container of a Claude Code cloud session. Every way a cloud run ends
# without Phase 5 calls this one step: it pushes the branch of the issue and opens no pull request. Outside a cloud
# session it does nothing and prints nothing — the commits stay on the local branch, as before.
#
#   keep-commits.sh --cwd DIR --issue N --security yes|no|unverified [--branch B] [--repo R] [--person-approved SHA]
#   keep-commits.sh --check yes --cwd DIR --issue N --branch B --repo R      (Phase 5, before its own push; cloud or not)
#
#   --security  yes when verify reported a security vulnerability among the findings to fix: a commit can carry a secret,
#               and a push publishes it, so nothing is pushed. no: verify judged the commits and found none. unverified:
#               verify has not judged them yet. The last two push; any other value does not.
#   yes is remembered, per branch, in the git configuration of the clone (branch.<B>.iddwithheld). While the record is
#   there every push of the branch is refused, whatever its history looks like by then. Two things clear it:
#     --repo R                 the gate answers `settled` for the present tip (close-stage.py: clean, not degraded, nothing
#                              for a person to settle). A cloud verify is degraded, so there only the person clears it.
#     --person-approved SHA    the person was shown the commits up to SHA (the tip) and said that they may be published.
#   --check pushes nothing: exit 0 when the record allows a push, 3 when it does not. It also exits 3 while an issue of a
#   chain of #N runs or its outcome was not recorded, and when the state of that chain cannot be read (#457): nobody said
#   yet whether its commits hold a security vulnerability. --person-approved for the present tip answers that too.
#   A run without a branch (#662, lib/no-branch-run.sh) has no commits: the branch checked out, idd/N-… or not, is the
#   user's. One line and exit 0, whatever --branch says; a security finding still holds the session. --check does not ask.
#   --branch    the branch of the run. Lost or empty: the branch named idd/N or idd/N-*, when there is exactly one.
#   In a cloud session the push is made by scripts/publish-gate.sh (#778): it checks the session's hold, origin and every
#   commit from the confirmed default branch to the tip, and pushes that tip as TIP:refs/heads/B, without tags or
#   submodules; anything but its exit 0 is not a push. A security finding also writes the session's security hold.
#
# One `→` or `⚠` line on stdout, for the report (and the lines of the publish gate when it said no). Exit:
#   0  nothing to do, or pushed          1  the push failed          3  not pushed on purpose
#   2  which branch to push could not be told (no branch, another name, more than one)
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/cloud-session.sh"
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/no-branch-run.sh"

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
if idd_is_cloud_session; then
  # #778: a security finding holds the session first, before the branch is looked at, before any approval and before the
  # early end when nothing is ahead of origin: nothing of this session is published until the person clears it
  if [ "$SECURITY" = yes ]; then
    idd_cloud_hold_set security "#$N: verify reported a security vulnerability" \
      || echo "⚠ the session's security hold could not be written: post nothing about this run"
  fi
  # nobody can approve anything in an unattended session (#778)
  if [ -n "$APPROVED" ] && [ "$(idd_cloud_interaction)" != attended ]; then
    echo "→ unattended: --person-approved does not count" >&2; APPROVED=""
  fi
fi

settled() { # the close stage's own answer about the present tip of the branch, over everything it adds to the default branch
  # the record of another issue of a chain on this branch (#457): a verify of this issue says nothing about it
  ! git -C "$CWD" config --local --get-all "$KEY" | grep '^#[0-9]' | grep -qvx "#$N" || return 1
  local def base; [ -n "$REPO" ] && def="$(gh api "repos/$REPO" --jq .default_branch 2>/dev/null)" \
    && base="$(git -C "$CWD" merge-base "origin/$def" "refs/heads/$BRANCH" 2>/dev/null)" && [ "$(python3 -I "$HERE/close-stage.py" gate --cwd "$CWD" --repo "$REPO" --issue "$N" \
    --sha "$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")" --base "$base" --read-only yes 2>/dev/null | jq -r .settled 2>/dev/null)" = true ]; }

LOST="They exist only in this container and are lost when the session ends"
lost() { printf '⚠ The commits of this run were not pushed: %s. %s.\n' "$2" "$LOST"; exit "$1"; }

case "$N" in ''|*[!0-9]*) lost 2 "the issue number is '$N'" ;; esac
[ -n "$CWD" ] && git -C "$CWD" rev-parse --git-dir > /dev/null 2>&1 || lost 2 "'$CWD' is not a git repository (--cwd)"
if [ "$CHECK" != yes ]; then
  idd_no_branch_run "$CWD" "$N"
  case $? in 1) ;; 0) echo "→ This run of #$N made no branch: there is nothing of it to keep."; exit 0 ;;
    *) lost 2 "whether this run of #$N made a branch cannot be told" ;; esac
fi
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

if [ "$CHECK" = yes ] && { [ -z "$APPROVED" ] || [ "$APPROVED" != "$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")" ]; }; then
  RUNS="$(python3 -I "$HERE/chain-queue.py" report --cwd "$CWD" --issue "$N" 2>/dev/null | jq -r '.in_flight // "none"' 2>/dev/null)"
  if [ "$RUNS" != none ]; then
    case "$RUNS" in ''|unknown) why="the state of the chain of #$N cannot be read" ;; *) why="the run of #$RUNS in the chain of #$N has no recorded outcome" ;; esac
    printf '⚠ NOT pushed: %s, so nobody said whether the commits of %s leave a security vulnerability. Record how that run ended (/idd-all Phase 4.2, step 3), or a person who checked the commits says that they may be published (--person-approved <the tip>).\n' "$why" "$BRANCH"
    exit 3
  fi
fi

KEY="branch.$BRANCH.iddwithheld"
if git -C "$CWD" config --local --get "$KEY" > /dev/null; then
  if [ -n "$APPROVED" ] && [ "$APPROVED" = "$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")" ]; then why="the person approved $APPROVED"
  elif [ "$SECURITY" != yes ] && settled; then why="verify of its present commit is clean"
  else
    OF="$(git -C "$CWD" config --local --get-all "$KEY" | grep -oE '^#[0-9]+' | sort -u | grep -vx "#$N" | tr '\n' ' ' | sed 's/ $//')"   # issues of a chain (#457)
    printf '⚠ NOT pushed: commits of %s were withheld because of a security finding or a doubt in its commits'"${OF:+ (of $OF, which ran in the chain of #$N)}"'. %s. A clean, complete verify of the present commit '"${OF:+for $OF }"'clears this, or a person who checked them says that they may be published (--person-approved <the tip>).\n' "$BRANCH" "$LOST"
    exit 3
  fi
  git -C "$CWD" config --local --unset-all "$KEY" || lost 3 "the record $KEY could not be cleared"
  echo "→ $BRANCH is no longer withheld: $why."
fi

[ "$CHECK" != yes ] || exit 0
# an approval names the tip the person saw; another commit is checked and shown again. It never overrides --security yes:
# that writes the security hold below, which only the person clears (#778)
TIP_NOW="$(git -C "$CWD" rev-parse "refs/heads/$BRANCH")"
if [ -n "$APPROVED" ] && [ "$APPROVED" != "$TIP_NOW" ]; then
  echo "→ the approval names $APPROVED, not the tip $TIP_NOW of $BRANCH: it does not count" >&2; APPROVED=""
fi
[ -z "$APPROVED" ] || [ "$SECURITY" = yes ] || SECURITY=no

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
# #778: the one publish gate, for the tip as it is now (TIP); only its exit 0 pushes
GATE_REPO="${REPO:-$(git -C "$CWD" remote get-url origin 2>/dev/null | sed -E 's#/+$##; s#\.git$##; s#^.*[:/]([^/:]+/[^/:]+)$#\1#')}"
GATE_OUT="$(bash "$HERE/publish-gate.sh" --cwd "$CWD" --issue "$N" --branch "$BRANCH" --repo "$GATE_REPO" --sha "$TIP" \
  ${APPROVED:+--person-approved "$APPROVED"} --push yes)"; GATE_RC=$?
case "$GATE_RC" in
  0) echo "→ Cloud session: pushed $BRANCH ($AHEAD commit(s), at $TIP) to keep them; no pull request was opened.$DIRTY" ;;
  1) lost 1 "git push of $BRANCH failed (git's reason is above)" ;;
  *) printf '%s\n' "$GATE_OUT"; printf '⚠ NOT pushed: the publish gate said no (exit %s). %s.%s\n' "$GATE_RC" "$LOST" "$DIRTY"; exit 3 ;;
esac
