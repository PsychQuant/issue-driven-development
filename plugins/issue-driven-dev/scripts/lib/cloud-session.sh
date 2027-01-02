#!/usr/bin/env bash
# cloud-session.sh — is this a Claude Code cloud session, and is a human attending it? (#416)
#
# Source it; it defines functions and prints nothing:
#   idd_is_cloud_session     exit 0 iff CLAUDE_CODE_REMOTE is exactly "true"
#   idd_cloud_interaction    print "attended" iff CLAUDE_CODE_SESSION_ATTENDED is exactly "1", else "unattended"
#
# Exact literals, no normalisation: an unknown value means "not cloud" (the run then meets
# GitHub's own explanatory 403s) or "unattended" (fewer questions, the work still ships as a PR).
# It does not decide whether a run asks or waits (#918: every run prints its questions and waits once). It is a condition
# of the three places where a person's approval lets something out; idd_cloud_released below is the other one.
# Never infer cloud execution from a GitHub API error. Contract: references/claude-code-remote-tools.md.

idd_is_cloud_session() {
  [ "${CLAUDE_CODE_REMOTE:-}" = "true" ]
}

idd_cloud_interaction() {
  if [ "${CLAUDE_CODE_SESSION_ATTENDED:-}" = "1" ]; then
    printf 'attended\n'
  else
    printf 'unattended\n'
  fi
}


# ── what a cloud run checks before it pushes or posts (#778; the rules of the former idd-online) ──────────────────────
#
#   idd_cloud_privacy_scan FILE            print the lines of FILE the mechanical privacy line matches (grep -n);
#                                          exit 0 when none, 1 when some, 2 when FILE cannot be read or grep fails (an
#                                          error of the scan itself: no approval releases it)
#   idd_cloud_secret_scan FILE             the same for the subset that is a credential (a token, a key, a bearer value,
#                                          a URL with a password): a person's consent never publishes one
#   idd_cloud_commit_doubts DIR BASE TIP [PUBLIC]   print one `doubt:` line per thing in the commits BASE..TIP (without
#                                          the ones PUBLIC, a commit that origin has already, holds too) that a person must
#                                          see before a push, then one `identity:` line per author and committer; exit 0
#                                          when there is no doubt, 1 otherwise, 2 when the check itself failed (its lines
#                                          are `doubt: error:`; no approval releases them). Every commit is read, not the final
#                                          difference; of a merge commit, what differs from every parent, because the rest
#                                          is in a commit of the range or public already (#903): what one commit adds and a
#                                          later one removes is pushed too. Doubts: a privacy line in a message or an
#                                          added line (`doubt: secret:` when it is a credential); a binary file, a Git
#                                          LFS pointer; a submodule (mode 160000 in the raw difference, not display text);
#                                          a path below .github/ (NUL-separated, so a quoted name does not slip past); an
#                                          author or committer whose address is not this session's git identity, its own
#                                          `<id>+<login>@users.noreply.github.com`, or `noreply@github.com`; anything of
#                                          this that cannot be read
#   idd_cloud_origin_check DIR REPO        exit 0 when every fetch and push URL of origin, as git will use it, goes to
#                                          github.com or the git proxy of the session (127.0.0.1, localhost) and its path
#                                          ends in REPO (owner/name, `.git` and case ignored); else print the reason, exit
#                                          1. A local path is refused. The URLs are never printed: they can carry a
#                                          credential
#   idd_cloud_outside_authors REPO N       print the logins of the issue's author and commenters whose
#                                          author_association is not OWNER, MEMBER or COLLABORATOR; exit 0 when there are
#                                          none, 1 when there are, 2 when they cannot be read (that counts as outside)
#   idd_cloud_hold_kind                    print the hold of this session: none, show-first or security (a file that
#                                          cannot be read is security)
#   idd_cloud_hold_scope                   print how long it counts: none, run (the whole session) or issue (the issue it was
#                                          written for). A security hold is always run; a file that does not say is run (#995)
#   idd_cloud_hold_set KIND REASON [SCOPE] [N]  write the hold; SCOPE is run (the default) or issue, and N the number of that
#                                          issue. Security is never lowered to show-first, and a hold for the run never
#                                          narrowed to an issue
#   idd_cloud_shown_sum FILE...            the digest --shown names: sha256 of the files joined by NUL (see below)
#   idd_cloud_released SUBJECT [DIR]       whether an approval of this exact commit or digest counts, as far as the question
#                                          list goes (#918): exit 0 when the run of this session has a person's consent for
#                                          SUBJECT (also after its end), or no run goes on here and none
#                                          asked about it; 1 and the reason on stderr otherwise, also when
#                                          that cannot be told. It only refuses: idd_cloud_interaction must say attended too
#   idd_cloud_hold_clear [security]        remove a show-first hold; with `security`, any hold (both only when the person says so)
#   idd_cloud_hold_clear issue N           when issue N begins: remove only a hold written for another issue. One for N itself,
#                                          one that names no issue and any other hold stay, exit 0
#
# The hold is one file per session: ${IDD_CLOUD_HOLD:-$HOME/.claude/.idd/cloud-hold}. gh-egress.sh and publish-gate.sh
# read it. No output of a scan does not mean that a text is clean: the sentence-by-sentence reading of the skill comes first.
#
# TEST OVERRIDE (test-only; never set in production): IDD_TEST_ORIGIN_ROOT — a local path below it passes the origin check.

# a home or temporary path, a credential, an email address; the credential part is IDD_CLOUD_SECRET_RE as well
IDD_CLOUD_SECRET_RE='gh[opsur]_[A-Za-z0-9]|github[_]pat_|sk-[A-Za-z0-9_-]{8}|AKIA[0-9A-Z]{8}|Bearer +[A-Za-z0-9]|PRIVATE[ ]KEY|://[^/@[:space:]]+:[^/@[:space:]]+@'
IDD_CLOUD_PRIVACY_RE='/(Users|home)/[^/<[:space:]]|/(root|mnt|private|tmp|var/folders)/|'"$IDD_CLOUD_SECRET_RE"'|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z]'

_idd_cloud_grep() { # pattern file [plain] → the matching lines (with line numbers unless plain); 0 none, 1 some, 2 the
                   # scan itself failed (the file cannot be read, grep exits 2): an error no approval releases (#778)
  [ -r "${2:-}" ] || { printf 'cannot read %s\n' "${2:-}"; return 2; }
  local out rc
  if [ "${3:-}" = plain ]; then out="$(grep -E -- "$1" "$2")"; else out="$(grep -nE -- "$1" "$2")"; fi; rc=$?
  case "$rc" in
    0) printf '%s\n' "$out"; return 1 ;;
    1) return 0 ;;
    *) printf 'grep could not scan %s (exit %s)\n' "$2" "$rc"; return 2 ;;
  esac
}
idd_cloud_privacy_scan() { _idd_cloud_grep "$IDD_CLOUD_PRIVACY_RE" "${1:-}"; }
idd_cloud_secret_scan() { _idd_cloud_grep "$IDD_CLOUD_SECRET_RE" "${1:-}"; }

_idd_cloud_merge_lines() { # the combined difference of merge commits → the lines that no parent has, each with one +
  LC_ALL=C awk '/^diff / { n = 0 } /^@@@+ / { n = index($0, " ") - 2; next }
    /^Binary files / { print "Binary files of a merge differ" }
    !n && /^\+\+\+ / { print }
    n && substr($0, 1, n) ~ /^\++$/ { print "+" substr($0, n + 1) }'
}

idd_cloud_commit_doubts() {
  # exit 0 no doubt; 1 doubts a person may see and approve; 2 the check itself failed (`doubt: error:` lines): no approval
  # releases that (#778). Every git call is checked on its own, never through a pipe whose last command hides it.
  local dir="$1" range="$2..$3" public="${4:+^$4}" rc=0 err=0 tmp hits self ids own k
  local g=(git -C "$dir" -c core.quotepath=false log --no-color --no-textconv --no-ext-diff --submodule=short --ignore-submodules=none)
  tmp="$(mktemp -d)" || { echo "doubt: error: no temporary directory for the check"; return 2; }
  if ! "${g[@]}" --format=%B "$range" ${public:+"$public"} > "$tmp/msgs" 2>/dev/null \
     || ! "${g[@]}" -p --no-merges --format= "$range" ${public:+"$public"} > "$tmp/diff" 2>/dev/null \
     || ! "${g[@]}" -p --merges -c --format= "$range" ${public:+"$public"} > "$tmp/merges" 2>/dev/null \
     || ! _idd_cloud_merge_lines < "$tmp/merges" >> "$tmp/diff" \
     || ! "${g[@]}" -c --raw --no-abbrev --no-renames --format= "$range" ${public:+"$public"} > "$tmp/raw" 2>/dev/null \
     || ! "${g[@]}" -c --no-renames --name-only --format= -z "$range" ${public:+"$public"} > "$tmp/names" 2>/dev/null \
     || ! "${g[@]}" --format='%an <%ae>%n%cn <%ce>' "$range" ${public:+"$public"} > "$tmp/ids" 2>/dev/null \
     || ! LC_ALL=C sed -E 's/^(Co-[Aa]uthored-[Bb]y: [^<]*)<noreply@anthropic\.com>[[:space:]]*$/\1/' "$tmp/msgs" > "$tmp/msgs1" || ! mv "$tmp/msgs1" "$tmp/msgs"; then
    rm -rf "$tmp"; echo "doubt: error: the commits $range cannot be read"; return 2
  fi
  # (the sed above: the address in the trailer that Claude Code writes is nobody's; the rest of that line is read)
  # the messages, and the lines the range adds: a removed or unchanged line is not published by this push
  if ! { cat "$tmp/msgs" && { grep -E '^\+' "$tmp/diff"; [ $? -le 1 ]; }; } > "$tmp/added"; then
    rm -rf "$tmp"; echo "doubt: error: the added lines of $range cannot be collected"; return 2
  fi
  _idd_cloud_scan_as() { # label pattern file
    hits="$(_idd_cloud_grep "$2" "$3" plain)"; k=$?
    case "$k" in 0) ;; 1) printf '%s\n' "$hits" | sed "s/^/doubt: $1: /"; rc=1 ;; *) printf '%s\n' "$hits" | sed 's/^/doubt: error: /'; err=1 ;; esac
  }
  _idd_cloud_scan_as secret "$IDD_CLOUD_SECRET_RE" "$tmp/added"
  _idd_cloud_scan_as "privacy line" "$IDD_CLOUD_PRIVACY_RE" "$tmp/added"
  _idd_cloud_scan_as "content not shown, open it in that commit" '^Binary files .* differ$|^\+version https://git-lfs\.github\.com/spec' "$tmp/diff"
  # a submodule: mode 160000 on either side of a raw line, of a merge one that no parent has
  _idd_cloud_scan_as "submodule, its commits are not read here" '^::*([0-7]{6} )*160000 ' "$tmp/raw"
  if hits="$(python3 -I -c 'import sys; names = open(sys.argv[1], "rb").read().split(b"\0")
print("\n".join(sorted({repr(n.decode("utf-8", "backslashreplace"))[1:-1] for n in names if n == b".github" or n.startswith(b".github/")})))' "$tmp/names")"; then
    [ -z "$hits" ] || { printf '%s\n' "$hits" | sed 's/^/doubt: runs in CI once pushed: /'; rc=1; }
  else echo "doubt: error: the changed paths cannot be read"; err=1; fi
  # someone else: an address that is not exactly this session's git identity, its own noreply address, or noreply@github.com
  self="$(git -C "$dir" var GIT_COMMITTER_IDENT 2>/dev/null | sed -n 's/^.*<\(.*\)>.*$/\1/p')"
  own="$(gh api user --jq '"\(.id)+\(.login)@users.noreply.github.com"' 2>/dev/null)"
  if ids="$(sort -u "$tmp/ids")"; then
    hits="$(printf '%s\n' "$ids" | awk -v self="$self" -v own="$own" 'NF { e = $0; sub(/^.*</, "", e); sub(/>$/, "", e); l = tolower(e)
      if (!((self != "" && e == self) || (own != "" && l == tolower(own)) || l == "noreply@github.com")) print }')"
    [ -z "$hits" ] || { printf '%s\n' "$hits" | sed 's/^/doubt: identity of someone else: /'; rc=1; }
    [ -z "$ids" ] || printf '%s\n' "$ids" | sed 's/^/identity: /'
  else echo "doubt: error: the authors of $range cannot be read"; err=1; fi
  rm -rf "$tmp"
  [ "$err" = 0 ] || return 2
  return "$rc"
}

idd_cloud_origin_check() {
  local dir="$1" repo="$2" urls
  urls="$(git -C "$dir" remote get-url --all origin 2>/dev/null && git -C "$dir" remote get-url --push --all origin 2>/dev/null)" \
    || { echo "origin has no URL here"; return 1; }
  printf '%s\n' "$urls" | IDD_TEST_ORIGIN_ROOT="${IDD_TEST_ORIGIN_ROOT:-}" python3 -I -c '
import os, sys, urllib.parse
repo, root = sys.argv[1].lower(), os.environ.get("IDD_TEST_ORIGIN_ROOT", "")
def check(url):
    if url.startswith("/") or url.startswith("file://"):
        path = urllib.parse.urlsplit(url).path if url.startswith("file://") else url
        if not root or not os.path.realpath(path).startswith(os.path.realpath(root) + "/"):
            sys.exit("an origin URL is a local path, not GitHub or the git proxy of this session")
        host = ""
    elif "://" not in url and ":" in url.split("/")[0]:   # scp form: user@host:owner/name
        host, path = url.split(":", 1)[0].rsplit("@", 1)[-1].lower(), url.split(":", 1)[1]
        if not host:
            sys.exit("an origin URL names no host")
    else:
        parts = urllib.parse.urlsplit(url)
        host, path = (parts.hostname or "").lower(), parts.path
        if not host:
            sys.exit("an origin URL names no host")
    if host not in ("", "github.com", "127.0.0.1", "localhost"):
        sys.exit("an origin URL goes to another host than github.com or the git proxy of this session")
    path = path.rstrip("/")
    path = path[:-4] if path.endswith(".git") else path
    if "/".join(path.split("/")[-2:]).lower() != repo:
        sys.exit("an origin URL names another repository than " + sys.argv[1])
for url in filter(None, sys.stdin.read().split("\n")):
    try:
        check(url)
    except ValueError:
        sys.exit("an origin URL cannot be read")
' "$repo" 2>&1
}

idd_cloud_outside_authors() {
  local got
  got="$(gh api "repos/$1/issues/$2" --jq '"\(.author_association // "NONE") \(.user.login // "?")"' 2>/dev/null \
    && gh api "repos/$1/issues/$2/comments" --paginate --jq '.[] | "\(.author_association // "NONE") \(.user.login // "?")"' 2>/dev/null)" \
    || { echo "the authors of #$2 cannot be read"; return 2; }
  got="$(printf '%s\n' "$got" | awk 'NF && $1 != "OWNER" && $1 != "MEMBER" && $1 != "COLLABORATOR" {print $2}' | sort -u)"
  [ -z "$got" ] || { printf '%s\n' "$got"; return 1; }
}

# What a person saw, as one digest (#778): the sha256 of the given files' bytes joined by one NUL each, in the order given
# — gh-egress: the title, the body, then each other text value it sends (labels, assignees, milestone), in argument
# order; publish-gate: the title, then the body. A missing title is an empty file. One algorithm, used by both.
idd_cloud_shown_sum() {
  python3 -I -c 'import hashlib, sys
print(hashlib.sha256(b"\0".join(open(f, "rb").read() for f in sys.argv[1:])).hexdigest())' "$@"
}

_IDD_CLOUD_LIB="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)"   # zsh: $0 is the sourced file
idd_cloud_released() { # subject [dir]
  local rc
  python3 -I "$_IDD_CLOUD_LIB/../run-questions.py" released --subject "$1" > /dev/null 2>&1; rc=$?
  case "$rc" in
    0) return 0 ;;
    4) # no list that asked about it: then no run either, unless the marker of one is here (a run whose list could not be written)
       ( . "$_IDD_CLOUD_LIB/unattended-state.sh" && ! is_unattended_for "${2:-$PWD}" ) 2> /dev/null && return 0
       echo "→ a run is going on here without a question list: an approval does not count (#918)" >&2 ;;
    1) echo "→ the question list has no consent for $1 (every question about it needs a yes): record the question (run-questions.py ask --subject) and the person's answer first (#918)" >&2 ;;
    *) echo "→ the question list of this session cannot be read, or could not be written: an approval does not count (#918); when that run is over, run-questions.py end" >&2 ;;
  esac
  return 1
}

idd_cloud_hold_file() { printf '%s\n' "${IDD_CLOUD_HOLD:-${HOME:-/nonexistent}/.claude/.idd/cloud-hold}"; }
idd_cloud_hold_kind() {
  local f kind; f="$(idd_cloud_hold_file)"
  [ -e "$f" ] || { echo none; return 0; }
  kind="$(sed -n 's/^kind=//p' "$f" 2>/dev/null | head -1)"
  case "$kind" in show-first|security) echo "$kind" ;; *) echo security ;; esac   # unreadable or malformed: the strict one
}
idd_cloud_hold_reason() { sed -n 's/^reason=//p' "$(idd_cloud_hold_file)" 2>/dev/null | head -1; }
idd_cloud_hold_scope() {
  case "$(idd_cloud_hold_kind) $(sed -n 's/^scope=//p' "$(idd_cloud_hold_file)" 2>/dev/null | head -1)" in
    none*) echo none ;; "show-first issue") echo issue ;; *) echo run ;; esac
}
idd_cloud_hold_set() {
  local f scope="${3:-run}" issue=""; f="$(idd_cloud_hold_file)"
  case "${1:-}" in show-first|security) ;; *) echo "hold kind must be show-first or security" >&2; return 64 ;; esac
  case "$scope" in run|issue) ;; *) echo "hold scope must be run or issue" >&2; return 64 ;; esac
  if [ "$1" = security ]; then scope=run
  elif [ "$(idd_cloud_hold_kind)" = security ] || { [ "$scope" = issue ] && [ "$(idd_cloud_hold_scope)" = run ]; }; then return 0; fi   # never lowered, never narrowed
  [ "$scope" != issue ] || case "${4:-}" in ""|*[!0-9]*) ;; *) issue="issue=$4"$'\n' ;; esac   # without a number it stays until the person clears it
  mkdir -p "$(dirname "$f")" && printf 'kind=%s\nscope=%s\n%sreason=%s\n' "$1" "$scope" "$issue" "$(printf '%s' "${2:-}" | tr '\n' ' ')" > "$f"
}
idd_cloud_hold_clear() {
  if [ "${1:-}" = issue ]; then
    local was; was=$(sed -n 's/^issue=//p' "$(idd_cloud_hold_file)" 2>/dev/null | head -1)
    [ "$(idd_cloud_hold_scope)" = issue ] && [ -n "$was" ] && [ -n "${2:-}" ] && [ "$was" != "$2" ] || return 0
  fi
  [ "$(idd_cloud_hold_kind)" != security ] || [ "${1:-}" = security ] || { echo "a security hold is cleared only when the person says so (idd_cloud_hold_clear security)" >&2; return 3; }
  rm -f "$(idd_cloud_hold_file)"
}
