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
#                                          exit 0 when none, 1 when some or when FILE cannot be read
#   idd_cloud_commit_doubts DIR BASE TIP   print one `doubt:` line per thing in the commits BASE..TIP that a person must
#                                          see before a push (a privacy line in a message or an added line, a binary file,
#                                          a submodule, a Git LFS pointer, a path below .github/ (read NUL-separated, so a
#                                          quoted name does not slip past; a list that cannot be read is a doubt), an
#                                          author or committer whose address is not exactly this session's identity, an
#                                          address ending in @users.noreply.github.com or noreply@github.com), then one
#                                          `identity:` line per author and committer; exit 0 when there is no doubt, 1
#                                          otherwise. Every commit is read, merge commits included, not the
#                                          final difference: what one commit adds and a later one removes is pushed too
#   idd_cloud_origin_check DIR REPO        exit 0 when every fetch and push URL of origin goes to github.com, the git
#                                          proxy of the session (127.0.0.1, localhost) or a local path, and its path ends
#                                          in REPO (owner/name, `.git` and case ignored); else print the reason, exit 1.
#                                          The URLs are never printed: they can carry a credential
#   idd_cloud_outside_authors REPO N       print the logins of the issue's author and commenters whose
#                                          author_association is not OWNER, MEMBER or COLLABORATOR; exit 0 when there are
#                                          none, 1 when there are, 2 when they cannot be read (that counts as outside)
#
# No output of a scan does not mean that a text is clean: the sentence-by-sentence reading of the skill comes first.

# a home or temporary path, a token, a key, a bearer value, a URL with a password, an email address
IDD_CLOUD_PRIVACY_RE='/(Users|home)/[^/<[:space:]]|/(root|mnt|private|tmp|var/folders)/|gh[opsur]_[A-Za-z0-9]|github[_]pat_|sk-[A-Za-z0-9_-]{8}|AKIA[0-9A-Z]{8}|Bearer +[A-Za-z0-9]|PRIVATE[ ]KEY|://[^/@[:space:]]+:[^/@[:space:]]+@|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z]'

idd_cloud_privacy_scan() {
  [ -r "${1:-}" ] || { printf 'cannot read %s\n' "${1:-}"; return 1; }
  ! grep -nE "$IDD_CLOUD_PRIVACY_RE" "$1"
}

idd_cloud_commit_doubts() {
  local dir="$1" range="$2..$3" hits rc=0
  local g=(git -C "$dir" -c core.quotepath=false log --no-color --no-textconv --no-ext-diff)
  local msgs diff tmp
  tmp="$(mktemp)" || { echo "doubt: no temporary file for the list of paths"; return 1; }
  msgs="$("${g[@]}" --format=%B "$range" 2>/dev/null)" && diff="$("${g[@]}" -p -m --format= "$range" 2>/dev/null)" \
    || { rm -f "$tmp"; echo "doubt: the commits $range cannot be read"; return 1; }
  # the messages, and the lines the range adds: a removed or unchanged line is not published by this push
  hits="$({ printf '%s\n' "$msgs"; printf '%s\n' "$diff" | grep -E '^\+'; } | grep -E "$IDD_CLOUD_PRIVACY_RE")" \
    && { printf '%s\n' "$hits" | sed 's/^/doubt: privacy line: /'; rc=1; }
  hits="$(printf '%s\n' "$diff" | grep -E '^Binary files .* differ$|^\+Subproject commit |^\+version https://git-lfs\.github\.com/spec')" \
    && { printf '%s\n' "$hits" | sed 's/^/doubt: content not shown, open it in that commit: /'; rc=1; }
  # NUL-separated, so that git quotes no path (`".github/…"` would slip past a pattern); a list that cannot be read is a doubt
  hits="$("${g[@]}" -m --no-renames --name-only --format= -z "$range" 2>/dev/null > "$tmp" \
    && python3 -I -c 'import sys; names = open(sys.argv[1], "rb").read().split(b"\0")
print("\n".join(sorted({repr(n.decode("utf-8", "backslashreplace"))[1:-1] for n in names if n == b".github" or n.startswith(b".github/")})))' "$tmp" \
    || echo "(the changed paths cannot be read)")"
  [ -z "$hits" ] || { printf '%s\n' "$hits" | sed 's/^/doubt: runs in CI once pushed: /'; rc=1; }
  # someone else: an author or committer whose address is not exactly this session's git identity, an address ending in
  # @users.noreply.github.com, or noreply@github.com (an address that merely contains "noreply" is someone else)
  local self ids
  self="$(git -C "$dir" var GIT_COMMITTER_IDENT 2>/dev/null | sed -n 's/^.*<\(.*\)>.*$/\1/p')"
  ids="$("${g[@]}" --format='%an <%ae>%n%cn <%ce>' "$range" 2>/dev/null | sort -u)" \
    || { echo "doubt: the authors of $range cannot be read"; rc=1; }
  hits="$(printf '%s\n' "$ids" | awk -v self="$self" 'NF { e = $0; sub(/^.*</, "", e); sub(/>$/, "", e); l = tolower(e)
    if (!((self != "" && e == self) || l ~ /^[^@<> ]+@users\.noreply\.github\.com$/ || l == "noreply@github.com")) print }')"
  [ -z "$hits" ] || { printf '%s\n' "$hits" | sed 's/^/doubt: identity of someone else: /'; rc=1; }
  [ -z "$ids" ] || printf '%s\n' "$ids" | sed 's/^/identity: /'
  rm -f "$tmp"
  return "$rc"
}

idd_cloud_origin_check() {
  local dir="$1" repo="$2" urls
  urls="$(git -C "$dir" remote get-url --all origin 2>/dev/null && git -C "$dir" remote get-url --push --all origin 2>/dev/null)" \
    || { echo "origin has no URL here"; return 1; }
  printf '%s\n' "$urls" | python3 -I -c '
import sys, urllib.parse
repo = sys.argv[1].lower()
def check(url):
    if url.startswith("/") or url.startswith("file://"):
        host, path = "", urllib.parse.urlsplit(url).path if url.startswith("file://") else url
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
