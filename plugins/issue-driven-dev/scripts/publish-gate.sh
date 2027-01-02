#!/usr/bin/env bash
# publish-gate.sh — the one place a cloud run's commits leave the container (#778, capability cloud-session-runtime).
#
# Used by scripts/keep-commits.sh (an early stop) and by /idd-all Phase 5 (after pr-check said open). Only exit 0 means
# that the push may happen or happened; every other code stops it.
#
#   publish-gate.sh --cwd DIR --issue N --branch B --repo OWNER/NAME --sha SHA [--person-approved SHA]
#                   [--title-file F --body-file F [--shown SHA256]] [--push yes]
#
#   --sha              the frozen commit: what is checked is what is pushed, as SHA:refs/heads/B, never the branch. It
#                      must be the branch's tip now: a branch that moved or is gone stops (exit 2)
#   --person-approved  the commit the person was shown and said may be published; another commit is checked and shown
#                      again. It releases a privacy doubt, a show-first hold and the branch's withheld record; never a
#                      credential found in the commits, and never a security hold. In an unattended session
#                      --person-approved and --shown count for nothing: what needs an approval stops there. While a
#                      /idd-all run goes on each of them counts only with a consent for that commit or digest in the
#                      question list of the session (#918, idd_cloud_released). A failed
#                      scan (`doubt: error:`) is never released. A credential also writes the session's security hold
#   --title-file/--body-file  the pull request text, scanned with the same privacy line; --shown names
#                      idd_cloud_shown_sum of the title file and the body file the person saw (a show-first hold, or a
#                      doubt in that text): a doubt in the title is released only when the title was shown too
#
# Checks, in order: the hold of the session (idd_cloud_hold_kind: security stops; show-first stops unattended, and
# attended unless both the commit and the text were approved); origin (idd_cloud_origin_check); the default branch,
# confirmed by GitHub and by origin (unknown stops: no guessed tracking ref); every commit from the merge-base with it
# to SHA (idd_cloud_commit_doubts); the pull request text. Outside a cloud session it refuses (exit 64).
#
# Exit: 0 allowed (or pushed with --push yes) · 1 the push failed · 2 the state cannot be read (stop) · 3 refused on
# purpose: show the lines to the person · 64 usage
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/lib/cloud-session.sh"

CWD="" N="" BRANCH="" REPO="" SHA="" APPROVED="" TITLE_F="" BODY_F="" SHOWN="" PUSH=""
while [ $# -gt 0 ]; do
  case "$1" in
    --cwd) CWD="${2-}" ;; --issue) N="${2-}" ;; --branch) BRANCH="${2-}" ;; --repo) REPO="${2-}" ;; --sha) SHA="${2-}" ;;
    --person-approved) APPROVED="${2-}" ;; --title-file) TITLE_F="${2-}" ;; --body-file) BODY_F="${2-}" ;;
    --shown) SHOWN="${2-}" ;; --push) PUSH="${2-}" ;;
    *) echo "publish-gate.sh: unknown argument '$1'" >&2; exit 64 ;;
  esac
  [ $# -ge 2 ] || { echo "publish-gate.sh: $1 needs a value" >&2; exit 64; }
  shift 2
done
idd_is_cloud_session || { echo "publish-gate.sh: a cloud session only (CLAUDE_CODE_REMOTE=true)" >&2; exit 64; }
stop() { printf '⚠ NOT published: %s\n' "$2"; exit "$1"; }
case "$N" in ''|*[!0-9]*) stop 64 "the issue number is '$N'" ;; esac
case "$BRANCH" in "idd/$N"|"idd/$N-"*) ;; *) stop 64 "'$BRANCH' is not a branch of #$N (idd/$N-…)" ;; esac
case "$REPO" in */*) ;; *) stop 64 "--repo must be OWNER/NAME" ;; esac
printf '%s' "$SHA" | grep -qE '^[0-9a-f]{40}$' || stop 64 "--sha must be a full commit id"
[ -z "$APPROVED" ] || printf '%s' "$APPROVED" | grep -qE '^[0-9a-f]{40}$' || stop 64 "--person-approved must be the full commit id the person was shown"
{ [ -z "$TITLE_F" ] && [ -z "$BODY_F" ]; } || { [ -r "$TITLE_F" ] && [ -r "$BODY_F" ]; } || stop 64 "--title-file and --body-file go together and must be readable"
[ "$(git -C "$CWD" rev-parse -q --verify "$SHA^{commit}" 2>/dev/null)" = "$SHA" ] || stop 2 "$SHA is not a commit in $CWD"
# the frozen commit is the branch as it is now: a branch that moved since, or is gone, stops (#778)
TIP_B="$(git -C "$CWD" rev-parse -q --verify "refs/heads/$BRANCH" 2>/dev/null)" || stop 2 "there is no local branch $BRANCH"
[ "$TIP_B" = "$SHA" ] || stop 2 "$BRANCH is at $TIP_B, not at the frozen commit $SHA: freeze again, verify again"
# nobody can approve or be shown anything in an unattended session: an approval there counts for nothing (#778)
if [ "$(idd_cloud_interaction)" != attended ] && { [ -n "$APPROVED" ] || [ -n "$SHOWN" ]; }; then
  echo "→ unattended: --person-approved and --shown do not count" >&2; APPROVED=""; SHOWN=""
fi
[ -z "$APPROVED" ] || idd_cloud_released "$APPROVED" "$CWD" || APPROVED=""
[ -z "$SHOWN" ] || idd_cloud_released "$SHOWN" "$CWD" || SHOWN=""
OK_SHA=no; [ "$APPROVED" = "$SHA" ] && OK_SHA=yes
# what the person saw: the title and the body, as one digest (the algorithm gh-egress uses, idd_cloud_shown_sum)
OK_TEXT=no; [ -n "$BODY_F" ] && [ -n "$SHOWN" ] && [ "$SHOWN" = "$(idd_cloud_shown_sum "$TITLE_F" "$BODY_F")" ] && OK_TEXT=yes
[ -n "$BODY_F" ] || OK_TEXT=yes

# 1. the hold of the session
case "$(idd_cloud_hold_kind)" in
  security) stop 3 "a security hold: $(idd_cloud_hold_reason). Nothing is published until the person checked it and cleared the hold" ;;
  show-first)
    [ "$(idd_cloud_interaction)" = attended ] \
      || stop 3 "a show-first hold: $(idd_cloud_hold_reason). Unattended: nobody can see it first — report it under Stopped:"
    [ "$OK_SHA" = yes ] && [ "$OK_TEXT" = yes ] \
      || stop 3 "a show-first hold: $(idd_cloud_hold_reason). Show the person the commits of $SHA and the pull request text; when they agree, run again with --person-approved $SHA and --shown <idd_cloud_shown_sum of the title and body files>" ;;
esac
# 2. a branch withheld after a security finding or an earlier doubt
HELD="$(git -C "$CWD" config --local --get "branch.$BRANCH.iddwithheld" 2>/dev/null)"
[ -z "$HELD" ] || [ "$OK_SHA" = yes ] || stop 3 "$BRANCH is withheld (a security finding or a doubt in its commits); the person must see $SHA and approve it"
# 3. origin
WHY="$(idd_cloud_origin_check "$CWD" "$REPO")" || stop 3 "$WHY"
# 4. the default branch, as GitHub and origin both say; nothing is guessed
DEF="$(gh api "repos/$REPO" --jq .default_branch 2>/dev/null)" && [ -n "$DEF" ] || stop 2 "the default branch of $REPO cannot be read"
TIP_DEF="$(git -C "$CWD" ls-remote origin "refs/heads/$DEF" 2>/dev/null | cut -f1)"
[ -n "$TIP_DEF" ] && git -C "$CWD" fetch -q origin "refs/heads/$DEF" 2>/dev/null \
  && [ "$(git -C "$CWD" rev-parse FETCH_HEAD 2>/dev/null)" = "$TIP_DEF" ] || stop 2 "origin's $DEF cannot be read"
BASE="$(git -C "$CWD" merge-base "$TIP_DEF" "$SHA" 2>/dev/null)" || stop 2 "$SHA has no merge-base with origin's $DEF"
# 5. every commit from there to SHA
# a credential also writes the session's security hold, so that gh-egress posts nothing about it either (#778)
secret_found() { git -C "$CWD" config --local "branch.$BRANCH.iddwithheld" "$SHA" 2>/dev/null
  idd_cloud_hold_set security "#$N: a credential in what $BRANCH would publish" || echo "⚠ the session's security hold could not be written"; }
DOUBTS="$(idd_cloud_commit_doubts "$CWD" "$BASE" "$SHA")"; D_RC=$?
# the check itself failed: nothing to show a person, so no approval releases it
[ "$D_RC" -le 1 ] || stop 2 "the commits of $BRANCH could not be checked:
$(printf '%s\n' "$DOUBTS" | grep '^doubt: error: ')"
if [ "$D_RC" != 0 ]; then
  if printf '%s\n' "$DOUBTS" | grep -q '^doubt: secret: '; then
    secret_found
    stop 3 "a credential is in the commits of $BRANCH: it is never published, whoever approves. Rewrite the commits, then run again.
$(printf '%s\n' "$DOUBTS" | grep '^doubt: ')"
  fi
  if [ "$OK_SHA" != yes ]; then
    git -C "$CWD" config --local "branch.$BRANCH.iddwithheld" "$SHA" 2>/dev/null
    stop 3 "the commits of $BRANCH hold something a person must see. Show them these lines; when they agree, run again with --person-approved $SHA.
$DOUBTS"
  fi
fi
# 6. the pull request text
if [ -n "$BODY_F" ]; then
  PG_TEXT="$(mktemp)" || stop 2 "no temporary file for the pull request text"
  { cat "$TITLE_F" && printf '\n' && cat "$BODY_F"; } > "$PG_TEXT" 2>/dev/null || { rm -f "$PG_TEXT"; stop 2 "the pull request text cannot be read"; }
  HITS="$(idd_cloud_privacy_scan "$PG_TEXT")"; T_RC=$?
  SEC="$(idd_cloud_secret_scan "$PG_TEXT")"; S_RC=$?
  rm -f "$PG_TEXT"
  [ "$T_RC" -le 1 ] && [ "$S_RC" -le 1 ] || stop 2 "the pull request text could not be scanned: $HITS $SEC"
  [ "$S_RC" = 0 ] || { secret_found; stop 3 "a credential is in the pull request text: $SEC"; }
  [ "$T_RC" = 0 ] || [ "$OK_TEXT" = yes ] || stop 3 "the pull request text has a privacy doubt; show the person the whole text, and when they agree pass --shown <idd_cloud_shown_sum of the title and body files>:
$HITS"
fi
[ "$OK_SHA" != yes ] || git -C "$CWD" config --local --unset-all "branch.$BRANCH.iddwithheld" 2>/dev/null
[ "$PUSH" = yes ] || { echo "→ publish gate: $SHA of $BRANCH may be pushed"; exit 0; }
# 7. the frozen commit, the branch only: no tag, no submodule
git -C "$CWD" push --no-follow-tags --recurse-submodules=no origin "$SHA:refs/heads/$BRANCH" >&2 \
  || stop 1 "git push of $SHA to $BRANCH failed (git's reason is above)"
echo "→ published $SHA as $BRANCH"
