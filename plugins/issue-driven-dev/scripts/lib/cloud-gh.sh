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
# close and reopen read the state GitHub answers with: a PATCH that did not change it exits 1.
#
#   idd_cloud_fetch_commit DIR SHA    in a cloud session, fetch the commit SHA from origin when DIR does not have it (the
#                                     head of a squash-merged pull request is on no branch of a new clone); always exits
#                                     0: the caller's own check says what it could not read
#
# Contract: references/claude-code-remote-tools.md. Works in bash and zsh.

IDD_CLOUD_GH_LIB="${CLAUDE_PLUGIN_ROOT:?CLAUDE_PLUGIN_ROOT is not set}/scripts/lib"
. "$IDD_CLOUD_GH_LIB/cloud-session.sh"

idd_cloud_fetch_commit() {
  idd_is_cloud_session || return 0
  case "$2" in ''|*[!0-9a-f]*) return 0 ;; esac
  git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null || git -C "$1" fetch -q origin "$2" 2>/dev/null || :
  return 0
}

if idd_is_cloud_session; then
  _idd_gh_read() {   # <gh-rest subcommand> <jq program or empty> <arguments…>
    local sub="$1" prog="$2" json me
    shift 2
    json=$(bash "$IDD_CLOUD_GH_LIB/gh-rest.sh" "$sub" "$@") || return 1
    if [ "$sub" = issue-view ] && printf '%s' "$json" | jq -e 'has("comments")' >/dev/null 2>&1 \
       && me=$(command gh api user --jq .login 2>/dev/null) && [ -n "$me" ]; then
      json=$(printf '%s' "$json" | jq -c --arg me "$me" '.comments |= map(. + {viewerDidAuthor: (.author.login == $me)})') || return 1
    fi
    if [ -n "$prog" ]; then printf '%s' "$json" | jq -r "$prog"; else printf '%s\n' "$json"; fi
  }

  _idd_gh_state() {   # <N> <R> <open|closed> <state_reason>
    local got
    case "$1" in ''|*[!0-9]*) echo "cloud-gh: '$1' is not an issue number" >&2; return 1 ;; esac
    case "$2" in ''|*[!A-Za-z0-9._/-]*|*/*/*|*..*) echo "cloud-gh: --repo OWNER/REPO is needed to change the state of #$1" >&2; return 1 ;; */*) ;; *) echo "cloud-gh: --repo OWNER/REPO is needed to change the state of #$1" >&2; return 1 ;; esac
    got=$(command gh api "repos/$2/issues/$1" -X PATCH -f "state=$3" -f "state_reason=$4" --jq .state) || return 1
    [ "$got" = "$3" ] || { echo "cloud-gh: GitHub answered, but #$1 of $2 is not $3 (a renamed repository redirects a write and loses it)" >&2; return 1; }
    echo "✓ $2#$1 is $3" >&2
  }

  gh() {
    local verb="${1:-} ${2:-}" repo="" json="" prog="" ref="" state="" head="" limit="" search="" reason="" ok=yes a
    case "$verb" in "issue view"|"pr view"|"pr list"|"repo view"|"issue close"|"issue reopen") ;; *) command gh "$@"; return ;; esac
    local -a whole
    whole=("$@")
    shift 2
    while [ $# -gt 0 ]; do
      a="$1"
      case "$a" in
        --repo|-R|--json|--jq|-q|--state|--head|--limit|--search|--reason)
          [ $# -ge 2 ] || { ok=no; break; }
          case "$a" in
            --repo|-R) repo="$2" ;; --json) json="$2" ;; --jq|-q) prog="$2" ;; --state) state="$2" ;; --head) head="$2" ;;
            --limit) limit="$2" ;; --search) search="$2" ;; --reason) reason="$2" ;;
          esac
          shift 2 ;;
        -*) ok=no; break ;;
        *) [ -z "$ref" ] || { ok=no; break; }; ref="$a"; shift ;;
      esac
    done
    # a flag that belongs to another form, or the text of a search this file does not know: not answered here
    case "$verb" in "pr list") [ -z "$ref$reason" ] || ok=no ;; *) [ -z "$state$head$limit$search" ] || ok=no ;; esac
    case "$verb" in "issue close") [ -z "$json$prog" ] || ok=no ;; "issue reopen") [ -z "$json$prog$reason" ] || ok=no ;; *) [ -z "$reason" ] && [ -n "$json" ] || ok=no ;; esac
    if [ -n "$search" ]; then
      a="${search#in:body \"#}"; a="${a%\"}"
      case "$a" in ''|*[!0-9]*) ok=no ;; esac
      [ "$search" = "in:body \"#$a\"" ] || ok=no
    fi
    [ "$ok" = yes ] || { command gh "${whole[@]}"; return; }
    case "$verb" in
      "issue view") _idd_gh_read issue-view "$prog" "$ref" ${repo:+--repo} ${repo:+"$repo"} --json "$json" ;;
      "pr view")    _idd_gh_read pr-view "$prog" "$ref" ${repo:+--repo} ${repo:+"$repo"} --json "$json" ;;
      "repo view")  [ -z "$ref" ] || repo="$ref"
                    _idd_gh_read repo-view "$prog" ${repo:+--repo} ${repo:+"$repo"} --json "$json" ;;
      "pr list")    _idd_gh_read pr-list "$prog" ${repo:+--repo} ${repo:+"$repo"} --state "${state:-open}" \
                      ${head:+--head} ${head:+"$head"} --limit "${limit:-30}" --json "$json" ;;
      "issue close") case "$reason" in
                       ''|completed) _idd_gh_state "$ref" "$repo" closed completed ;;
                       "not planned") _idd_gh_state "$ref" "$repo" closed not_planned ;;
                       *) command gh "${whole[@]}" ;;
                     esac ;;
      "issue reopen") _idd_gh_state "$ref" "$repo" open reopened ;;
    esac
  }
fi
