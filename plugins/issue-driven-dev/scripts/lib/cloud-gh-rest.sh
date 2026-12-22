#!/usr/bin/env bash
# cloud-gh-rest.sh — the shell function `gh` of a cloud session. Sourced by cloud-gh.sh, which describes it; never on its
# own. Works in bash and zsh.

_idd_gh_read() {   # <gh-rest subcommand> <jq program or empty> <arguments…>
  local sub="$1" prog="$2" json me
  shift 2
  json=$(bash "$IDD_CLOUD_GH_LIB/gh-rest.sh" "$sub" "$@") || return 1
  if [ "$sub" = issue-view ] && printf '%s' "$json" | jq -e 'has("comments")' >/dev/null 2>&1 \
     && me=$(command gh api user --jq .login 2>/dev/null) && [ -n "$me" ]; then
    json=$(printf '%s' "$json" | jq -c --arg me "$me" '.comments |= map(. + {viewerDidAuthor: (.author.login == $me)})') || return 1
  fi
  if [ -n "$prog" ]; then printf '%s' "$json" | jq -r "($prog) | if . == null then \"\" else . end"; else printf '%s\n' "$json"; fi
}

_idd_gh_state() {   # <N> <R> <open|closed> <state_reason>
  local got who="${2#github.com/}"
  set -- "${1#\#}" "$who" "$3" "$4"   # the spellings the reads take: #7, github.com/o/r
  case "$1" in ''|*[!0-9]*) echo "cloud-gh: '$1' is not an issue number" >&2; return 1 ;; esac
  case "$2" in ''|*[!A-Za-z0-9._/-]*|*/*/*|*..*) echo "cloud-gh: --repo OWNER/REPO is needed to change the state of #$1" >&2; return 1 ;; */*) ;; *) echo "cloud-gh: --repo OWNER/REPO is needed to change the state of #$1" >&2; return 1 ;; esac
  [ "$(idd_cloud_interaction)" = attended ] || { echo "cloud-gh: nobody attends this cloud session: the state of #$1 is not changed" >&2; return 1; }
  [ "$(idd_cloud_hold_kind)" != security ] || { echo "cloud-gh: this session has a security hold: the state of #$1 is not changed ($(idd_cloud_hold_reason))" >&2; return 1; }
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
