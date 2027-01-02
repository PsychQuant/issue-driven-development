#!/usr/bin/env bash
# cloud-gh.sh — the `gh` porcelain that /idd-close's own bash blocks use, over REST in a cloud session (#779).
#
# Source it at the top of a block. Outside a Claude Code cloud session it changes nothing: `gh` stays the command, and
# the function below that reads git does nothing. In a cloud session GitHub GraphQL is blocked, and every `gh issue …`,
# `gh pr …` and `gh repo view` is GraphQL underneath; there it defines a shell function `gh` that answers these forms:
#
#   gh issue view N --repo R --json F [--jq E|-q E]           lib/gh-rest.sh issue-view
#   gh pr view P --repo R --json F [--jq E|-q E]              lib/gh-rest.sh pr-view
#   gh pr list --repo R [--state S] [--head B] [--limit K] [--search 'in:body "#N"'] --json F [--jq E|-q E]
#                                                             lib/gh-rest.sh pr-list
#   gh repo view R --json F [--jq E|-q E]                     lib/gh-rest.sh repo-view
#   gh issue close N --repo R [--reason completed|"not planned"]    PATCH issues/N
#   gh issue reopen N --repo R                                PATCH issues/N
#
# So a block is written once, and a gate decides the same way in both places. Everything else (`gh api`, and a form that
# is not in this list, a flag that is not in its line included) goes to the real `gh`, whose 403 says what is blocked:
# nothing is answered by a guess.
#
# --search: only the text `in:body "#N"` is known. The search API is blocked, so the list is read without it, newest
# first, up to --limit, and a caller that asks for a body that names #N gets the whole list to choose from. That is
# what the callers do anyway: for them the search is a coarse filter in front of an exact one of their own.
# `viewerDidAuthor` of a comment is added when the login of the session can be read, and left out otherwise.
# close and reopen are refused when the session has a security hold (#778). When nobody attends it, reopen is refused, and
# close is refused unless all twelve conditions of close-conditions.py hold (#918). They read the state GitHub answers with: a PATCH that did not change it exits 1. An
# issue that is closed already is left as it is, reason included, as `gh issue close` leaves it.
#
#   idd_cloud_issue_branches DIR N    in a cloud session, print `branch:<name> <commit>` (the name without characters that
#                                     are not plain text) for every branch idd/N or idd/N-* origin has,
#                                     and fetch those commits: a new clone lists no branch but its own, and a branch
#                                     whose run stopped is on origin only. Exit 1 when origin did not answer.
#   idd_cloud_may_change_state close N REPO [DIR SUMMARY LEVEL]
#   idd_cloud_may_change_state reopen in a cloud session, exit 1 with the reason when it has a security hold, or when nobody
#                                     attends it and this is not a close of an issue on which close-conditions.py finds
#                                     that everything holds. Asked before the summary is posted (SUMMARY is its file, LEVEL
#                                     the privacy level), and again by close and reopen; a close that was let through is
#                                     not checked a second time in the same shell
#   idd_cloud_list_reaches JSON TIME  in a cloud session, exit 0 when the oldest entry of a list that filled its limit was
#                                     created before TIME: nothing newer than TIME was cut off. Else 1. The list is read
#                                     newest first there; the order of a search is not known, so never 0 outside.
#   idd_cloud_fetch_commit DIR SHA    in a cloud session, fetch the commit SHA from origin when DIR does not have it (the
#                                     head of a squash-merged pull request is on no branch of a new clone); always exits
#                                     0: the caller's own check says what it could not read
#
# Contract: references/claude-code-remote-tools.md. Works in bash and zsh.

# This file finds its own folder: Claude Code replaces ${CLAUDE_PLUGIN_ROOT} in the text of a skill, and the shell that runs
# the block has no such variable (#401). In zsh a sourced file has its own path in $0.
IDD_CLOUD_GH_LIB="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null && pwd)"
. "$IDD_CLOUD_GH_LIB/cloud-session.sh"

idd_cloud_fetch_commit() {
  idd_is_cloud_session || return 0
  case "$2" in ''|*[!0-9a-f]*) return 0 ;; esac
  git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null || git -C "$1" fetch -q origin "$2" 2>/dev/null || :
  return 0
}

_IDD_CLOUD_CLOSE=""   # the close this shell was let through for; never taken from the environment
idd_cloud_may_change_state() {
  idd_is_cloud_session || return 0
  [ "$(idd_cloud_hold_kind)" != security ] || { echo "cloud-gh: this session has a security hold: nothing is posted and no issue is closed or reopened ($(idd_cloud_hold_reason))" >&2; return 1; }
  [ "$(idd_cloud_interaction)" != attended ] || return 0
  [ "${1:-}" = close ] || { echo "cloud-gh: nobody attends this cloud session: nothing is posted and no issue is reopened" >&2; return 1; }
  [ "$_IDD_CLOUD_CLOSE" != "$2 $3" ] || return 0
  python3 -I "$IDD_CLOUD_GH_LIB/../close-conditions.py" --repo "$3" --issue "$2" --cwd "${4:-$PWD}" --summary "${5:-none}" --scrub-level "${6:-enforce}" >&2 \
    || { echo "cloud-gh: nobody attends this cloud session, and not every condition for closing #$2 holds: nothing is posted and the issue stays open" >&2; return 1; }
  _IDD_CLOUD_CLOSE="$2 $3"
}

idd_cloud_list_reaches() {
  idd_is_cloud_session || return 1
  printf '%s' "$1" | jq -e --arg t "$2" 'length > 0 and (.[-1].createdAt < $t)' >/dev/null 2>&1
}

idd_cloud_issue_branches() {
  local refs sha ref
  idd_is_cloud_session || return 0
  refs=$(git -C "$1" ls-remote origin "refs/heads/idd/$2" "refs/heads/idd/$2-*" 2>/dev/null) || return 1
  [ -n "$refs" ] || return 0
  while read -r sha ref; do
    idd_cloud_fetch_commit "$1" "$sha"
    printf 'branch:%s %s\n' "$(printf '%s' "${ref#refs/heads/}" | LC_ALL=C tr -cd 'A-Za-z0-9._/-')" "$sha"
  done <<EOF
$refs
EOF
}

# A file of its own, read only in a cloud session: a shell expands an alias `gh` while it parses `gh() {`, so with the
# function here a person whose `gh` is an alias would get a syntax error locally.
if idd_is_cloud_session; then
  unalias gh 2>/dev/null || :
  . "$IDD_CLOUD_GH_LIB/cloud-gh-rest.sh"
fi
