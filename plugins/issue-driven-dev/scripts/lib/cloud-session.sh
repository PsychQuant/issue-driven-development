#!/usr/bin/env bash
# cloud-session.sh — is this a Claude Code cloud session, and is a human attending it? (#416)
#
# Source it; it defines two functions and prints nothing:
#   idd_is_cloud_session     exit 0 iff CLAUDE_CODE_REMOTE is exactly "true"
#   idd_cloud_interaction    print "attended" iff CLAUDE_CODE_SESSION_ATTENDED is exactly "1", else "unattended"
#
# Exact literals, no normalisation: an unknown value means "not cloud" (the run then meets
# GitHub's own explanatory 403s) or "unattended" (fewer questions, the work still ships as a PR).
# Unattended is the safe side because attended sub-skill questions have no timeout
# (spec idd-pr-hitl-modes, "No silent timeout") — a cloud session nobody watches would wait forever.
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
#   idd_cloud_commit_doubts DIR BASE TIP   print one `doubt:` line per thing in the commits BASE..TIP that a person must
#                                          see before a push, then one `identity:` line per author and committer; exit 0
#                                          when there is no doubt, 1 otherwise, 2 when the check itself failed (its lines
#                                          are `doubt: error:`; no approval releases them). Every commit is read against each parent
#                                          (merge commits included), not the final difference: what one commit adds and a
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
#   idd_cloud_hold_set KIND REASON         write the hold (security is never lowered to show-first)
#   idd_cloud_shown_sum FILE...            the digest --shown names: sha256 of the files joined by NUL (see below)
#   idd_cloud_hold_clear [security]        remove a show-first hold; with `security`, any hold (only when the person says so)
#   idd_cloud_may_post FILE [SHOWN]        what gh-egress.sh would answer (exits 12, 16 and 17) to a call that sends FILE as
#                                          its body and no other text, asked before the write (#958): exit 0 it may be
#                                          sent (always, outside a cloud session); 3 a person has to see the whole text
#                                          first, and the digest --shown names is printed; 1 refused, the reason is
#                                          printed. It never prints a line of FILE. gh-egress.sh still decides by itself
#
# The hold is one file per session: ${IDD_CLOUD_HOLD:-$HOME/.claude/.idd/cloud-hold}. gh-egress.sh and publish-gate.sh
# read it. No output of a scan does not mean that a text is clean: the sentence-by-sentence reading of the skill comes first.
#
# TEST OVERRIDE (test-only; never set in production): IDD_TEST_ORIGIN_ROOT — a local path below it passes the origin check.

# a home or temporary path, a credential, an email address; the credential part is IDD_CLOUD_SECRET_RE as well
# The two letters and the hyphen an API key starts with also stand in ordinary compounds: risk, task, disk or kiosk and a
# second word (#989). Nearly every English word that ends in them has a vowel before them, so behind a byte that is no
# vowel eight characters are enough. Behind a vowel only two long forms count, which prose hardly has: the word of a
# known vendor and 32 characters, or 24 letters and digits in a row anywhere in the key, because a vendor that is not
# named here may put a word of its own first.
IDD_CLOUD_KEY_RE='(^|[^AEIOUaeiou])sk-[A-Za-z0-9_-]{8}|sk-(ant|proj|svcacct|admin|or-v1|lf)-[A-Za-z0-9_-]{32}|sk-[A-Za-z0-9_-]*[A-Za-z0-9]{24}'
IDD_CLOUD_SECRET_RE='gh[opsur]_[A-Za-z0-9]|github[_]pat_|'"$IDD_CLOUD_KEY_RE"'|AKIA[0-9A-Z]{8}|Bearer +[A-Za-z0-9]|PRIVATE[ ]KEY|://[^/@[:space:]]+:[^/@[:space:]]+@'
IDD_CLOUD_PRIVACY_RE='/(Users|home)/[^/<[:space:]]|/(root|mnt|private|tmp|var/folders)/|'"$IDD_CLOUD_SECRET_RE"'|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z]'

_idd_cloud_grep() { # pattern file [plain] → the matching lines (with line numbers unless plain); 0 none, 1 some, 2 the
                   # scan itself failed (the file cannot be read, grep exits 2): an error no approval releases (#778).
                   # LC_ALL=C and -a: it reads bytes in every locale, so neither a byte that is no valid character nor a
                   # NUL hides a line (#989)
  [ -r "${2:-}" ] || { printf 'cannot read %s\n' "${2:-}"; return 2; }
  local out rc opts=-anE
  [ "${3:-}" != plain ] || opts=-aE
  # bash leaves the NUL bytes of a line out of $(…) and warns about it: that warning is dropped, what grep says is not
  { out="$(LC_ALL=C grep "$opts" -- "$1" "$2" 2>&3)"; rc=$?; } 3>&2 2> /dev/null
  case "$rc" in
    0) printf '%s\n' "$out"; return 1 ;;
    1) return 0 ;;
    *) printf 'grep could not scan %s (exit %s)\n' "$2" "$rc"; return 2 ;;
  esac
}
idd_cloud_privacy_scan() { _idd_cloud_grep "$IDD_CLOUD_PRIVACY_RE" "${1:-}"; }
idd_cloud_secret_scan() { _idd_cloud_grep "$IDD_CLOUD_SECRET_RE" "${1:-}"; }

idd_cloud_commit_doubts() {
  # exit 0 no doubt; 1 doubts a person may see and approve; 2 the check itself failed (`doubt: error:` lines): no approval
  # releases that (#778). Every git call is checked on its own, never through a pipe whose last command hides it.
  local dir="$1" range="$2..$3" rc=0 err=0 tmp hits self ids own k
  local g=(git -C "$dir" -c core.quotepath=false log --no-color --no-textconv --no-ext-diff --submodule=short --ignore-submodules=none
           --root --no-show-signature)
  tmp="$(mktemp -d)" || { echo "doubt: error: no temporary directory for the check"; return 2; }
  if ! "${g[@]}" --format=%B "$range" > "$tmp/msgs" 2>/dev/null \
     || ! "${g[@]}" --no-merges -p -U3 --format= "$range" > "$tmp/diff" 2>/dev/null \
     || ! "${g[@]}" --merges --format='%H %P' "$range" > "$tmp/merges" 2>/dev/null \
     || ! "${g[@]}" -c --raw --no-abbrev --no-renames --format= "$range" > "$tmp/raw" 2>/dev/null \
     || ! "${g[@]}" -c --no-renames --name-only --format= -z "$range" > "$tmp/names" 2>/dev/null \
     || ! "${g[@]}" --format='%an <%ae>%n%cn <%ce>' "$range" > "$tmp/ids" 2>/dev/null; then
    rm -rf "$tmp"; echo "doubt: error: the commits $range cannot be read"; return 2
  fi
  # of a merge commit only what none of its parents has (#1046): the lines here, the modes and the paths through -c above
  if ! python3 -I "$(dirname "${BASH_SOURCE[0]}")/mergelines.py" "$dir" "$tmp/merges" >> "$tmp/diff" 2>/dev/null; then
    rm -rf "$tmp"; echo "doubt: error: the merge commits of $range cannot be read"; return 2
  fi
  # the messages, the lines the range adds and the names it gives by a rename (read as bytes, as in _idd_cloud_grep): a
  # removed or unchanged line is not published by this push
  if ! { cat "$tmp/msgs" && { LC_ALL=C grep -aE '^(\+|(rename|copy) to )' "$tmp/diff"; [ $? -le 1 ]; }; } > "$tmp/added"; then
    rm -rf "$tmp"; echo "doubt: error: the added lines of $range cannot be collected"; return 2
  fi
  _idd_cloud_scan_as() { # label pattern file
    hits="$(_idd_cloud_grep "$2" "$3" plain)"; k=$?
    case "$k" in 0) ;; 1) printf '%s\n' "$hits" | LC_ALL=C sed "s/^/doubt: $1: /"; rc=1 ;; *) printf '%s\n' "$hits" | sed 's/^/doubt: error: /'; err=1 ;; esac
  }
  _idd_cloud_scan_as secret "$IDD_CLOUD_SECRET_RE" "$tmp/added"
  _idd_cloud_scan_as "privacy line" "$IDD_CLOUD_PRIVACY_RE" "$tmp/added"
  _idd_cloud_scan_as "content not shown, open it in that commit" '^Binary files .* differ$|^[+ ]version https://git-lfs\.github\.com/spec' "$tmp/diff"
  # a submodule: mode 160000 on either side of a raw line, which begins with a colon per parent
  _idd_cloud_scan_as "submodule, its commits are not read here" '^:+([0-7]{6} )*160000 ' "$tmp/raw"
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

idd_cloud_hold_file() { printf '%s\n' "${IDD_CLOUD_HOLD:-${HOME:-/nonexistent}/.claude/.idd/cloud-hold}"; }
idd_cloud_hold_kind() {
  local f kind; f="$(idd_cloud_hold_file)"
  [ -e "$f" ] || { echo none; return 0; }
  kind="$(sed -n 's/^kind=//p' "$f" 2>/dev/null | head -1)"
  case "$kind" in show-first|security) echo "$kind" ;; *) echo security ;; esac   # unreadable or malformed: the strict one
}
idd_cloud_hold_reason() { sed -n 's/^reason=//p' "$(idd_cloud_hold_file)" 2>/dev/null | head -1; }
idd_cloud_hold_set() {
  local f; f="$(idd_cloud_hold_file)"
  case "${1:-}" in show-first|security) ;; *) echo "hold kind must be show-first or security" >&2; return 64 ;; esac
  [ "$1" = security ] || [ "$(idd_cloud_hold_kind)" != security ] || return 0   # never lowered
  mkdir -p "$(dirname "$f")" && printf 'kind=%s\nreason=%s\n' "$1" "$(printf '%s' "${2:-}" | tr '\n' ' ')" > "$f"
}
idd_cloud_hold_clear() {
  [ "$(idd_cloud_hold_kind)" != security ] || [ "${1:-}" = security ] || { echo "a security hold is cleared only when the person says so (idd_cloud_hold_clear security)" >&2; return 3; }
  rm -f "$(idd_cloud_hold_file)"
}

idd_cloud_may_post() {
  idd_is_cloud_session || return 0
  local kind secret hit why sum
  idd_cloud_secret_scan "$1" >/dev/null; secret=$?
  idd_cloud_privacy_scan "$1" >/dev/null; hit=$?
  [ "$secret" -le 1 ] && [ "$hit" -le 1 ] || { echo "the privacy scan could not run"; return 1; }
  kind="$(idd_cloud_hold_kind)"
  [ "$kind" != security ] || { echo "this session has a security hold: nothing is posted until the person checked it and cleared the hold ($(idd_cloud_hold_reason))"; return 1; }
  [ "$secret" = 0 ] || { echo "the text holds a credential, which is never posted, whoever agrees"; return 1; }
  if [ "$kind" != none ]; then why="this session shows every text before it is posted ($(idd_cloud_hold_reason))"
  elif [ "$hit" = 1 ]; then why="the privacy line matched it (a local path or an email address)"
  else return 0; fi
  [ "$(idd_cloud_interaction)" = attended ] || { echo "a person has to see the text first, and nobody attends this session: $why"; return 1; }
  sum="$(idd_cloud_shown_sum /dev/null "$1")" && [ -n "$sum" ] || { echo "the digest of the text could not be computed"; return 1; }
  [ "${2:-}" != "$sum" ] || return 0
  printf '%s\n' "$sum"; return 3
}
