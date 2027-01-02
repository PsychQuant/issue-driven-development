#!/usr/bin/env bash
# cloud-close-prep.sh — make a Claude Code cloud session ready for /idd-close, so that nobody has to (#779).
#
# Usage: cloud-close-prep.sh --repo OWNER/REPO [--cwd DIR]
#
# Outside a cloud session it prints nothing and exits 0. In a cloud session it takes these steps, in this order:
#   1. nobody attends the session                → stop. A closing summary notifies the people who follow the issue and
#                                                  cannot be called back, and the warnings of Steps 1.55 and 1.6 need a
#                                                  person's judgement (the questions of a run never time out).
#   2. this session holds its posts (#778)       → a security hold stops; show-first is said, because gh-egress.sh will
#                                                  refuse every text the person has not seen.
#   3. the repository cannot be read over REST   → stop, with the hint of gh-rest.sh (attach the repository).
#   4. no python3 on PATH loads the Markdown parser that gh-egress.sh scans with → install the versions pinned in
#      requirements-egress.txt into the first python3 on PATH, and look again. The container is thrown away with the
#      session. The gate itself is unchanged: when the install fails this stops, before anything is posted.
#   5. the clone is shallow                      → fetch the rest of the history once. When that fails it says so and goes
#                                                  on; the steps that read commits ask again (exit 0 is not "whole").
#
# Exit: 0 ready (or not a cloud session) · 1 stopped; the last line is `Close stopped: Step 0 — <reason>` · 2 usage, or a
#       file of the plugin is missing.
#   cloud-close-prep.sh history [--cwd DIR]   only step 5, silent when the history is whole: exit 0 when it is whole (or
#                                             this is not a cloud session), 3 when it is not and could not be fetched.
#   cloud-close-prep.sh tip [--cwd DIR]       in a cloud session, fetch the default branch and print its commit when HEAD
#                                             does not contain it: a clone made before the merge has the issue's commit only
#                                             there. Prints nothing when HEAD has it (or outside a cloud session); exit 3,
#                                             with a line on stderr, when origin did not answer.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# steps 2 (security), 3 and 4 are shared with /idd-comment and /idd-edit (#958)
. "$HERE/lib/cloud-post.sh" || { echo "cloud-close-prep: scripts/lib/cloud-post.sh or cloud-session.sh is missing" >&2; exit 2; }

MODE=all; REPO=""; DIR="$PWD"
case "${1:-}" in history|tip) MODE="$1"; shift ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    --repo|--cwd) [ $# -ge 2 ] || { echo "cloud-close-prep: $1 needs a value" >&2; exit 2; }
                  if [ "$1" = --repo ]; then REPO="$2"; else DIR="$2"; fi; shift 2 ;;
    *) echo "cloud-close-prep: unknown argument '$1'" >&2; exit 2 ;;
  esac
done

idd_is_cloud_session || exit 0
stop() { echo "Close stopped: Step 0 — $1"; exit 1; }

whole_history() {
  local was
  was=$(git -C "$DIR" rev-parse --is-shallow-repository 2>/dev/null) || { echo "⚠ cloud session: $DIR is not a git repository, so the commits of the issue cannot be read"; return 3; }
  [ "$was" = true ] || return 0
  # HEAD when the configured refspec fails: a single-branch clone of a branch that was deleted after its merge has none left
  git -C "$DIR" fetch -q --unshallow origin 2>/dev/null || git -C "$DIR" fetch -q --unshallow origin HEAD 2>/dev/null
  if [ "$(git -C "$DIR" rev-parse --is-shallow-repository 2>/dev/null)" = false ]; then
    echo "→ Cloud session: the clone was shallow; the whole history was fetched"
    return 0
  fi
  echo "⚠ cloud session: the clone is shallow and the rest of the history could not be fetched. A commit that is not found is not known to be missing: the commit checks (Steps 1, 1.55, 1.6) are reported as not done"
  return 3
}

if [ "$MODE" = history ]; then whole_history; exit $?; fi
if [ "$MODE" = tip ]; then
  TIP=""
  git -C "$DIR" fetch -q origin HEAD 2>/dev/null && TIP=$(git -C "$DIR" rev-parse -q --verify 'FETCH_HEAD^{commit}' 2>/dev/null)
  [ -n "$TIP" ] || { echo "⚠ cloud session: origin did not answer, so only the commits of this clone are read; one merged since is not known to be missing" >&2; exit 3; }
  git -C "$DIR" merge-base --is-ancestor "$TIP" HEAD 2>/dev/null || printf '%s\n' "$TIP"
  exit 0
fi
[ -n "$REPO" ] || stop "the repository of the issue is not known (GITHUB_REPO is empty)"

[ "$(idd_cloud_interaction)" = attended ] || stop "nobody attends this cloud session. A closing summary notifies people and cannot be called back, and its warnings need a person: run /idd-close in a session you are in, cloud or local"

[ "$(idd_cloud_hold_kind)" != show-first ] \
  || echo "→ Cloud session: this session shows every text before it is posted ($(idd_cloud_hold_reason)). Show the whole closing summary, and after the person agrees fill in CLOSING_SHOWN in Step 4; the later writes ask the same way"
idd_cloud_post_ready "$REPO" || stop "$IDD_CLOUD_STOP"

whole_history || :
exit 0
