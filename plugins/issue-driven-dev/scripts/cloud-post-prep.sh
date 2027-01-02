#!/usr/bin/env bash
# cloud-post-prep.sh — make a Claude Code cloud session ready for /idd-comment, /idd-edit (#958) and /idd-reorganize (#959).
#
# Usage: cloud-post-prep.sh --repo OWNER/REPO --for idd-comment|idd-edit|idd-reorganize
#
# Outside a cloud session it prints nothing and exits 0. In a cloud session it does what lib/cloud-post.sh lists
# (security hold, the repository, the packages of the comment check), says what a show-first hold asks for, and ends
# with one line `SCRUB=enforce|warn|light`: the privacy level of the repository (rules/privacy-scrubbing.md), read over
# REST. A repository whose permission cannot be told is `enforce`.
#
# A session nobody attends is not stopped here: whether to go on without a person is #918. It is told that a question
# nobody answers is a no; idd-edit-helper.py refuses the edits that need one, and gh-egress.sh what a person must see first.
#
# /idd-comment and /idd-reorganize run it in Step 0.3, and the reopen of /idd-close before it reopens; the `run-start` of idd-edit-helper.py runs it itself.
# Exit: 0 ready (or not a cloud session) · 1 stopped; the last line is `<skill> stopped: <reason>` · 2 usage,
#   or a file of the plugin is missing.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/lib/cloud-post.sh" || { echo "cloud-post-prep: scripts/lib/cloud-post.sh or cloud-session.sh is missing" >&2; exit 2; }

REPO=""; SKILL=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repo|--for) [ $# -ge 2 ] || { echo "cloud-post-prep: $1 needs a value" >&2; exit 2; }
                  if [ "$1" = --repo ]; then REPO="$2"; else SKILL="$2"; fi; shift 2 ;;
    *) echo "cloud-post-prep: unknown argument '$1'" >&2; exit 2 ;;
  esac
done
case "$SKILL" in idd-comment|idd-edit|idd-reorganize) ;; *) echo "cloud-post-prep: --for is idd-comment, idd-edit or idd-reorganize" >&2; exit 2 ;; esac

idd_is_cloud_session || exit 0
stop() { echo "$SKILL stopped: $1. Nothing was posted or changed."; exit 1; }
[ -n "$REPO" ] || stop "the repository of the issue is not known"

FIRST=""; [ "$SKILL" != idd-edit ] || FIRST=first   # its helper parses with the first python3 on PATH; a comment leaves through gh-egress.sh
idd_cloud_post_ready "$REPO" $FIRST || stop "$IDD_CLOUD_STOP"
[ "$(idd_cloud_hold_kind)" != show-first ] \
  || echo "→ Cloud session: this session shows every text before it is posted ($(idd_cloud_hold_reason)). Show the person the whole text; after they agree, send exactly that text with the digest that was printed for it"
[ "$(idd_cloud_interaction)" = attended ] \
  || echo "→ Cloud session: nobody attends it. A question nobody answers is a no: what has to be asked is not written"

SCRUB=$(python3 "$HERE/idd-edit-helper.py" scrub-tier "$REPO" 2>/dev/null)
case "$SCRUB" in enforce|warn|light) ;; *) SCRUB=enforce ;; esac
echo "SCRUB=$SCRUB"
