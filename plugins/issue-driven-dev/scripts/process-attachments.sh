#!/usr/bin/env bash
# process-attachments.sh — IDD attachment download/check/verify helper
#
# Mechanical work for attachment processing:
#   - download: fetch all attachment URLs in issue body/comments to .claude/.idd/attachments/issue-NNN/
#   - check:    verify manifest covers current issue attachment list (downstream skills)
#   - verify:   confirm manifest-listed files still exist on disk (idd-close)
#
# Parsing (docx -> text, pdf -> text) is NOT this script's job — Claude uses
# MCP tools (che-word-mcp, che-pdf-mcp) or Read tool on the downloaded files.
#
# Usage:
#   process-attachments.sh download <issue-number> [--repo owner/repo]
#   process-attachments.sh check    <issue-number> [--repo owner/repo]
#   process-attachments.sh verify   <issue-number> [--repo owner/repo]
#
# Target repo without --repo (references/config-protocol.md): the first
# `github_repo` found walking up from $PWD, stopping at a repository boundary (a
# directory with `.git` and an IDD configuration file); when none names one, the
# `origin` remote of the repository (#636, #321).
#
# Env:
#   IDD_CALLER — name of calling skill (recorded in manifest fetched_by);
#                allowed values + semantics: references/idd-caller-registry.md (#161)
#
# Exit codes:
#   0 — success / no attachments / up-to-date
#   1 — manifest missing / new attachments detected / files missing on disk
#       / download incomplete (download_failed or unsafe_filename in manifest)
#   2 — usage error / cannot resolve repo / attachment-list fetch failure
#       (gh/jq — network, auth, malformed JSON; detect_urls returns 2, #186)
#       / corrupt or malformed _manifest.json (not a JSON object with a 'files'
#       array — incl. 0-byte/truncated; check/verify, #189)

set -euo pipefail

CMD="${1:-}"
NUMBER="${2:-}"
REPO=""
SCRIPT_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib"
GH_REST="$SCRIPT_LIB/gh-rest.sh"
# --cwd <path> (#325): the local clone to work in. The target repo is looked up
# from there and `.claude/.idd/attachments/` is read and written there, not in
# the directory the caller happens to be in. A skill run with `--cwd` passes its
# resolved "$CWD" here; a skill's own `git -C` / `gh -R` rule does not reach
# inside this script.
WORK_DIR=""

# Shift positional args, then parse flags
if [ $# -ge 2 ]; then shift 2; fi
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) REPO="$2"; shift 2 ;;
    --cwd)
      [ $# -ge 2 ] && [ -n "$2" ] || { echo "✗ --cwd needs a path" >&2; exit 2; }
      WORK_DIR="$2"; shift 2 ;;
    *) echo "Unknown flag: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$CMD" ] || [ -z "$NUMBER" ]; then
  cat >&2 <<EOF
Usage: $0 {download|check|verify} <issue-number> [--repo owner/repo] [--cwd path]

  download  Fetch attachments from issue body/comments to .claude/.idd/attachments/issue-N/
  check     Verify manifest covers current issue attachment list (downstream skills)
  verify    Confirm manifest-listed files still exist on disk (idd-close)
EOF
  exit 2
fi

if [ -n "$WORK_DIR" ]; then
  # Before anything is looked up or written. A path that cannot be entered is
  # "cannot tell" (exit 2), never a quiet run against the caller's directory.
  cd -- "$WORK_DIR" 2>/dev/null \
    || { echo "✗ --cwd: cannot enter '$WORK_DIR'. Nothing was read or written." >&2; exit 2; }
fi

# --- helpers ----------------------------------------------------------------

parse_md_frontmatter() {
  # Extract github_repo from YAML frontmatter (legacy .local.md format)
  python3 -I - "$1" <<'PY' 2>/dev/null || true
import sys, re
with open(sys.argv[1]) as f:
    text = f.read()
m = re.match(r'^---\n(.*?)\n---', text, re.DOTALL)
if not m:
    sys.exit(1)
for line in m.group(1).splitlines():
    if ':' in line:
        key, val = line.split(':', 1)
        if key.strip() == 'github_repo':
            print(val.strip().strip('"').strip("'"))
            sys.exit(0)
sys.exit(1)
PY
}

# The target repository when the caller passed no --repo (#636, #321), in the
# order references/config-protocol.md gives: walk-up configuration (mechanism 4),
# then the `origin` remote (mechanism 5).
#
# Inside a git repository the walk reads that repository only: from the working
# directory (its real path, so a symbolic link does not lead the walk elsewhere)
# up to the repository's top. The first `github_repo` on the way answers. When
# none does, the repository's own `origin` answers — with one exception: when
# the repository holds no IDD configuration file at all, a configuration further
# up is used if it lies in a git repository whose `origin` names the same
# repository (a second clone or a linked worktree under `.claude/worktrees/`,
# which has no copy of the untracked configuration). A configuration of another
# repository, or of a directory that is in no repository, is never read. (A
# submodule under a superproject whose configuration says `"submodules": "off"`
# is the documented opt-out and keeps the superproject's routing: the
# github_repo of that configuration, else the superproject's own `origin`.)
# Outside any git repository the walk is the plain one, up to $HOME or /.
origin_repo() { # dir -> OWNER/REPO its origin names on the host gh asks, or nothing (the reason on stderr)
  local url
  url=$(git -C "$1" remote get-url origin 2>/dev/null) || return 1
  python3 -I - "$url" "$SCRIPT_LIB" <<'PY'
import os, sys
sys.path.insert(0, sys.argv[2])
import gh_rest
got = gh_rest.parse_repo_url(sys.argv[1])   # None: a local path, a URL with more path parts
if not got:
    sys.exit(1)
host, name, over_ssh = got
if over_ssh:
    host = gh_rest._ssh_host(host)
want = gh_rest._host(os.environ.get("GH_HOST") or "github.com")
if host.lower() != want.lower():
    # host and name only: the URL of a remote can hold a credential
    print(f"ℹ the origin remote is on {host}, not on {want} (the host gh asks): it does not name the target repo", file=sys.stderr)
    sys.exit(1)
print(name)
PY
}

real_dir() { ( cd -- "$1" 2>/dev/null && pwd -P ) || printf '%s\n' "$1"; }

config_repo() { # dir -> sets CFG_SEEN=1 when dir holds an IDD configuration file; prints its github_repo when one names it
  # Path precedence: new (.idd/local.json) > legacy json > legacy md frontmatter
  local cfg r
  for cfg in "$1/.claude/.idd/local.json" "$1/.claude/issue-driven-dev.local.json"; do
    if [ -f "$cfg" ]; then
      CFG_SEEN=1
      r=$(jq -r '.github_repo // empty' "$cfg" 2>/dev/null || true)
      if [ -n "$r" ]; then CFG_REPO="$r"; return 0; fi
    fi
  done
  if [ -f "$1/.claude/issue-driven-dev.local.md" ]; then
    CFG_SEEN=1
    r=$(parse_md_frontmatter "$1/.claude/issue-driven-dev.local.md")
    if [ -n "$r" ]; then CFG_REPO="$r"; return 0; fi
  fi
  return 1
}

submodules_off() { # dir -> 0 when a JSON configuration of dir sets submodules to off (the first file that names the key decides)
  local cfg v
  for cfg in "$1/.claude/.idd/local.json" "$1/.claude/issue-driven-dev.local.json"; do
    [ -f "$cfg" ] || continue
    v=$(jq -r '.submodules // empty' "$cfg" 2>/dev/null || true)
    [ -z "$v" ] || { [ "$v" = "off" ]; return; }
  done
  return 1
}

same_name() { [ "$(printf '%s' "$1" | tr 'A-Z' 'a-z')" = "$(printf '%s' "$2" | tr 'A-Z' 'a-z')" ]; }

resolve_repo() {
  if [ -n "$REPO" ]; then echo "$REPO"; return 0; fi
  local here home top dir r own other sup CFG_SEEN="" CFG_REPO=""
  here=$(pwd -P)
  home=$(real_dir "$HOME")
  top=$(git rev-parse --show-toplevel 2>/dev/null) && top=$(real_dir "$top") || top=""

  if [ -z "$top" ]; then
    # In no git repository: the plain walk. There is no origin to fall back on.
    dir="$here"
    while :; do
      if config_repo "$dir"; then echo "$CFG_REPO"; return 0; fi
      { [ "$dir" = "/" ] || [ "$dir" = "$home" ]; } && return 1
      dir=$(dirname "$dir")
    done
  fi

  # 1. This repository, from the working directory up to its top.
  dir="$here"
  while :; do
    if config_repo "$dir"; then echo "$CFG_REPO"; return 0; fi
    { [ "$dir" = "$top" ] || [ "$dir" = "/" ]; } && break
    dir=$(dirname "$dir")
  done

  # 2. No configuration file in this repository at all: a configuration above
  #    it counts only when it belongs to the same repository.
  if [ -z "$CFG_SEEN" ] && [ "$top" != "/" ] && [ "$top" != "$home" ]; then
    dir=$(dirname "$top")
    while :; do
      if config_repo "$dir"; then
        own=$(origin_repo "$top" 2>/dev/null) && other=$(origin_repo "$dir" 2>/dev/null) && same_name "$own" "$other" \
          && { echo "$CFG_REPO"; return 0; }
      fi
      if [ -n "$CFG_SEEN" ]; then
        # A submodule whose superproject's configuration says `"submodules": "off"` keeps the superproject's
        # routing (config-protocol, "Submodule routing"): its github_repo, else its origin, and never the
        # submodule's. The default, `auto`, is the submodule's own origin.
        sup=$(git -C "$top" rev-parse --show-superproject-working-tree 2>/dev/null || true)
        if [ -n "$sup" ] && submodules_off "$dir" \
           && [ "$(real_dir "$sup")" = "$(real_dir "$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null || echo /nonexistent)")" ]; then
          r="$CFG_REPO"; own="that configuration"
          [ -n "$r" ] || { own="the superproject's origin remote"; r=$(origin_repo "$sup") || r=""; }
          [ -n "$r" ] || { echo "ℹ this is a submodule and the superproject's configuration sets submodules to off, but neither that configuration nor the superproject's origin remote names a repository" >&2; return 1; }
          echo "ℹ this is a submodule and the superproject's configuration sets submodules to off: target repo taken from $own: $r" >&2
          echo "$r"; return 0
        fi
        break   # nothing above the nearest configuration is read
      fi
      { [ "$dir" = "/" ] || [ "$dir" = "$home" ]; } && break
      dir=$(dirname "$dir")
    done
  fi

  # 3. The origin of this repository (mechanism 5).
  r=$(origin_repo "$top") || return 1
  echo "ℹ no IDD configuration of this repository names github_repo; target repo taken from the origin remote: $r" >&2
  echo "$r"
}

# The host the issue is on (#831): HOST of `--repo HOST/OWNER/REPO`, else GH_HOST, else github.com — the one gh asks.
issue_host() {
  python3 -I - "$REPO" "$SCRIPT_LIB" <<'PY'
import os, sys
sys.path.insert(0, sys.argv[2])
import gh_rest
spec = sys.argv[1]
host = gh_rest._host(spec.split("/")[0] if spec.count("/") == 2 else os.environ.get("GH_HOST") or "github.com")
if not gh_rest._HOST.fullmatch(host):
    sys.exit("✗ GH_HOST (or the host of --repo) is not a host name. Nothing was read.")
print(host)
PY
}

# token_of HOST -> the token gh holds for that host and for no other; nothing when it holds none. A request
# to one host never carries the token of another.
token_of() { gh auth token --hostname "$1" 2>/dev/null || true; }

# fetch TARGET URL TOKEN [curl arguments...]
fetch() {
  local target="$1" url="$2" token="$3"; shift 3
  if [ -n "$token" ]; then set -- -H "Authorization: token $token" ${@+"$@"}; fi
  curl -sLf ${@+"$@"} -o "$target" "$url"
}

# say_unread LINES: links that look like attachments and are not fetched here. Never reported as "no attachments".
say_unread() {
  [ -n "$1" ] || return 0
  echo "⚠ Issue #$NUMBER links files that this script does not fetch. Open them by hand:" >&2
  printf '%s\n' "$1" | sed 's/^/   /' >&2
  echo "   It reads github.com and the host of the issue ($ISSUE_HOST: --repo HOST/OWNER/REPO, else GH_HOST)." >&2
}

# no_attachments TEXT: the line for "none", or what is true when there are links that were not read.
no_attachments() {
  if [ -n "$UNREAD" ]; then echo "ℹ Issue #$NUMBER: no attachment that can be fetched here; the links that were not read are listed on stderr."
  else echo "ℹ Issue #$NUMBER has no attachments$1"; fi
}

# read_urls: sets URLS (to fetch) and UNREAD (links that look like attachments and cannot be fetched here).
read_urls() {
  local all; all=$(detect_urls) || return 2
  URLS=$(printf '%s\n' "$all" | sed -n 's/^get //p')
  UNREAD=$(printf '%s\n' "$all" | sed -n 's/^unread //p')
  say_unread "$UNREAD"
}

detect_urls() { # one line a link: `get URL`, or `unread URL` (#831)
  # Patterns: github.com/user-attachments/{files,assets}/, github.com/{owner}/{repo}/files/N/,
  # (private-)user-images.githubusercontent.com/, and RELEASE ASSETS (#284):
  # github.com/{owner}/{repo}/releases/download/{tag}/{file}
  #
  # The release-asset form is not an exotic case — it is what THIS PLUGIN itself
  # produces. `idd-issue` Step 4 uploads attachments to an `attachments` release
  # and writes the release-download URL into the issue body; `idd-diagnose`
  # Step 1.5 then called this function, matched nothing, and reported
  # "Issue #N has no attachments (empty manifest written)". The write side and
  # the read side of the same plugin disagreed about the URL shape, and the
  # disagreement was silent: an empty manifest is indistinguishable from an issue
  # that genuinely has no attachments, so a diagnosis proceeded without the
  # evidence it was supposed to read.
  #
  # Fetch and filter are deliberately SPLIT (#186): a zero-attachment issue makes
  # grep exit 1, and under `set -euo pipefail` a single fetch|filter pipeline dies
  # at the caller's `URLS=$(detect_urls)` assignment — silently, before the
  # empty-manifest branch (all three call sites: download + both check paths).
  # The asymmetry is the contract: a FETCH failure (gh/jq — network, auth, bad
  # JSON) must stay LOUD (return non-zero -> the caller's assignment fails ->
  # top-level set -e aborts, no manifest written; never swallowed into a fake
  # "no attachments"), while a FILTER zero-match is a legitimate empty result.
  #
  # Failure propagation is EXPLICIT (`|| return 2`), not errexit-reliant: this
  # function runs inside `$(...)` whose subshell does NOT inherit errexit by
  # default (bash `inherit_errexit` is opt-in since 4.4) — relying on set -e
  # here silently downgrades a gh outage into "no attachments".
  local raw content
  # Read through lib/gh-rest.sh (REST, porcelain field names): the porcelain issue read is
  # GraphQL, which Claude Code cloud sessions block (#416).
  raw=$(bash "$GH_REST" issue-view "$NUMBER" --repo "$REPO" --json body,comments) || return 2
  content=$(printf '%s\n' "$raw" | jq -r '.body, .comments[].body') || return 2
  # The character class excluded `)` and whitespace only, which covers a
  # markdown link and nothing else. Real issue bodies wrap URLs three more ways,
  # and each one used to come back with the wrapper glued on:
  #
  #   <https://…/a.pdf>          autolink        -> trailing `>`
  #   <img src="https://…/b.png"> HTML attribute -> trailing `">`
  #   see https://…/c.pdf.       end of sentence -> trailing `.`
  #
  # All three download as 404, and an attachment that cannot be downloaded is a
  # source that gets ignored — which this plugin treats as a rule violation, not
  # a nuisance. `<`, `>`, `"` and `'` can never appear unencoded in a URL, so
  # excluding them is free.
  local u='[^)<>"'"'"'[:space:]]'
  # Trailing sentence punctuation is stripped afterwards rather than excluded,
  # because `.` is legal mid-URL and every one of these ends in a file
  # extension. Exactly one character, so `…/c.pdf..` would still keep a dot —
  # accepted: the wrong direction here is a loud 404, not a silent wrong file.
  # The host of the issue counts like github.com (#831). It comes from --repo or GH_HOST, never from the issue text.
  local h='github\.com'
  [ "$ISSUE_HOST" = github.com ] || h="(github\\.com|$(printf '%s' "$ISSUE_HOST" | sed 's/[.]/\\./g'))"
  { printf '%s\n' "$content" \
    | grep -oE "https://($h/(user-attachments/(files|assets)/$u+|[^/]+/[^/]+/files/[0-9]+/$u+|[^/]+/[^/]+/releases/download/[^/)<>\"'[:space:]]+/$u+)|(private-)?user-images\.githubusercontent\.com/$u+)" \
    | sed 's/[.,;:!?]$//' \
    | sed 's/^/get /' | sort -u; } || true
  # What looks like an attachment and is not fetched, a closed list: a release asset on another host, and, on an
  # issue host that is not github.com, the two older forms of an uploaded file, which need a browser session.
  { printf '%s\n' "$content" \
    | grep -oE "https://[A-Za-z0-9.:-]+/([^/)<>\"'[:space:]]+/[^/)<>\"'[:space:]]+/(releases/download/[^/)<>\"'[:space:]]+|assets/[0-9]+)|storage/user/[0-9]+/files)/$u+" \
    | sed 's/[.,;:!?]$//' | sort -u \
    | awk -F/ -v host="$ISSUE_HOST" '{
        on = tolower($3); read_here = (on == host || on == "github.com")
        if (index($0, "/releases/download/")) { if (!read_here) print "unread " $0 }
        else if (on == host && host != "github.com") print "unread " $0 }'; } || true
}

assert_manifest_valid() {
  # $1 = manifest path. Loud-fail (exit 2) on a corrupt OR malformed manifest. A
  # manifest that can't be read must NEVER be treated as "0 files / all present"
  # (silent PASS, #189): `check` swallowed the jq error (2>/dev/null + || true) and
  # `verify` read it through a process-substitution whose exit never propagated, so
  # both reported a false success — and `verify` is idd-close's Step 1.4 gate.
  #
  # The shape check is `type=="object" and (.files|type)=="array"`, NOT bare
  # `jq empty` (#189 verify): `jq empty` only checks PARSEABILITY, so a 0-byte file
  # (truncated/interrupted write), whitespace, `null`, `[1,2,3]`, or `{"foo":1}`
  # all slip past it and then re-trigger the very swallowers above on `.files[]` —
  # the same false-PASS class, one rung down. This guard fires on anything that
  # isn't a JSON object carrying a `files` array (exactly what `download`'s `jq -n`
  # always builds, even for zero attachments → no regression). It deliberately does
  # NOT validate per-file fields (that deeper schema check is the deferred residue).
  # Same exit-2 = data-layer-failure semantics as the fetch-failure guard (#186).
  if ! jq -e 'type=="object" and (.files|type)=="array"' "$1" >/dev/null 2>&1; then
    echo "✗ Manifest is corrupt or malformed (not a JSON object with a 'files' array): $1" >&2
    echo "   Re-fetch to rebuild it: bash \$CLAUDE_PLUGIN_ROOT/scripts/process-attachments.sh download $NUMBER" >&2
    exit 2
  fi
}

decode_filename() {
  # ORDER, and why each step is where it is. The input is a URL, not a filename.
  #
  #   1. strip trailing markdown punctuation
  #   2. take the last path segment of the URL — split on REAL `/`, while a
  #      percent-encoded one is still just three characters
  #   3. decode
  #   4. REFUSE anything that is not a plain filename
  #
  # The original ran basename(2) and decoded (3) in the other order, so
  # `basename` could not see a separator that was still percent-encoded:
  # `…/%2e%2e%2f%2e%2e%2fpwned.txt` survived intact and only became
  # `../../pwned.txt` afterwards, joined onto the attachments directory and
  # resolving two levels up. The URL comes from an issue body, so it is
  # attacker-supplied wherever outside reports are accepted.
  #
  # The first fix decoded first and then FLATTENED with basename. That closed
  # the traversal but opened a collision: `%2e%2e%2ftrusted.pdf` and
  # `trusted.pdf` produced the SAME name, so a traversal-shaped URL on the same
  # issue could overwrite a real attachment — and the tests asserted the
  # flattened output, pinning "accept and flatten" while the comment beside them
  # said "refuse". Refusing is what was claimed, and it is what is safe: the
  # caller records a manifest error, which this plugin requires to be loud.
  # WHERE the validation runs matters as much as what it checks. The control
  # character test used to live in the shell, AFTER `dec=$(... python3 ...)` —
  # and command substitution strips NUL bytes and trailing newlines before the
  # value is assigned. So `*[[:cntrl:]]*` was written for precisely the two
  # inputs it could never see: `trusted.pdf%00` and `trusted.pdf%0A` both
  # arrived as `trusted.pdf`, colliding with a legitimate attachment of that
  # name — the collision the refuse-don`t-flatten change exists to prevent,
  # walking in through the guard meant to stop it. A guard placed downstream of
  # a lossy boundary is not a guard.
  #
  # It is now decided in python, on BYTES, before anything crosses that
  # boundary: `errors="strict"` so invalid UTF-8 is refused instead of being
  # folded to U+FFFD (which mapped `%FF.txt` and `%FE.txt` onto one name), and
  # an explicit reject list for NUL and every other control character. The shell
  # sees only an accepted name or a non-zero status.
  #
  # RESERVED NAMES (#449). Three names are refused even though they are plain
  # filenames, because of what they mean INSIDE `issue-N/`:
  #
  #   .gitignore / .gitattributes   git reads them from that directory — the
  #       documented ignore example (`attachments/*/*` + `!…/_manifest.json`)
  #       makes git enter `issue-N/` to re-include the manifest, so a downloaded
  #       `.gitignore` holding `!*` un-ignores whatever else sits there, and
  #       `git add -- …/issue-N` stages it.
  #   _manifest.json                the script's own output path. A finished run
  #       overwrites the attachment with the manifest; an interrupted one leaves
  #       attacker-chosen bytes at the one path the example keeps tracked.
  #
  # Compared case-insensitively: on a case-insensitive filesystem `.GitIgnore`
  # IS `.gitignore`, and with core.ignorecase `_MANIFEST.json` is re-included
  # too. Status 3 (not 1) so the caller can record WHY in the manifest.
  local seg dec rc
  seg=$(printf '%s' "$1" | sed 's/[)>"].*$//')
  seg=${seg##*/}
  dec=$(printf '%s' "$seg" | python3 -I -c '
import sys, urllib.parse
raw = sys.stdin.buffer.read().strip()
try:
    name = urllib.parse.unquote_to_bytes(raw).decode("utf-8", errors="strict")
except UnicodeDecodeError:
    sys.exit(1)                      # invalid UTF-8 — two of these fold to one name
if any(ord(c) < 32 or ord(c) == 127 for c in name):
    sys.exit(1)                      # NUL, LF, TAB, DEL — none survive the shell intact
if name.casefold() in (".gitignore", ".gitattributes", "_manifest.json"):
    sys.exit(3)                      # reserved inside issue-N/ (#449)
sys.stdout.write(name)
') || { rc=$?; [ "$rc" -eq 3 ] && return 3; return 1; }
  case "$dec" in
    ''|.|..)  return 1 ;;
    */*)      return 1 ;;   # a separator that was hiding inside an escape
    -*)       return 1 ;;   # a name that could be read as an option
  esac
  printf '%s\n' "$dec"
}

# release_asset_api_url URL NAME → the REST address of the release asset that a
# `github.com/{owner}/{repo}/releases/download/{tag}/{file}` URL names, or that
# of the issue's host (#831).
# Prints nothing and returns 1 when URL is not that shape or the asset cannot be
# found; the caller then fetches URL itself, as before.
#
# Why (#382): the browser download URL does not accept a token. On a private
# repo it answers 404 whether or not `Authorization` is sent, so every
# attachment `idd-issue` uploaded to the repo's `attachments` release failed to
# download there. The asset endpoint, asked for `application/octet-stream`,
# serves the same bytes to an authenticated request on private and public repos.
#
# The asset is matched on its `browser_download_url` first — that is the string
# in the issue body, and it sidesteps GitHub renaming an uploaded file — and on
# its name only when no URL matches. More than one match is treated as none.
release_asset_api_url() {
  local url="$1" name="${2:-}" host base path owner repo s3 s4 tag file extra json id
  host=${url#https://}; host=${host%%/*}
  case "$host" in
    github.com)     base="https://api.github.com" ;;
    "$ISSUE_HOST")  case "$host" in *.ghe.com) base="https://api.$host" ;; *) base="https://$host/api/v3" ;; esac ;;
    *) return 1 ;;
  esac
  path=${url#https://"$host"/}
  path=${path%%[?#]*}
  IFS=/ read -r owner repo s3 s4 tag file extra <<< "$path"
  [ "$s3" = releases ] && [ "$s4" = download ] || return 1
  [ -n "$tag" ] && [ -n "$file" ] && [ -z "$extra" ] || return 1
  case "$owner$repo" in *[!A-Za-z0-9._-]*) return 1 ;; esac
  case "$owner" in .|..|'') return 1 ;; esac
  case "$repo"  in .|..|'') return 1 ;; esac
  case "$tag"   in .|..|*[[:space:]]*) return 1 ;; esac
  json=$(gh api "repos/$owner/$repo/releases/tags/$tag" --hostname "$host" 2>/dev/null) || return 1
  id=$(printf '%s' "$json" | jq -r --arg u "$url" --arg n "$name" '
        (.assets // []) as $a
        | [ $a[] | select(.browser_download_url == $u) ] as $byurl
        | (if ($byurl | length) > 0 then $byurl
           elif $n != "" then [ $a[] | select(.name == $n) ]
           else [] end)
        | if length == 1 then .[0].id else empty end' 2>/dev/null) || return 1
  case "$id" in ''|*[!0-9]*) return 1 ;; esac
  printf '%s/repos/%s/%s/releases/assets/%s\n' "$base" "$owner" "$repo" "$id"
}

file_size() {
  # Cross-platform stat
  if stat -f%z "$1" >/dev/null 2>&1; then stat -f%z "$1"; else stat -c%s "$1"; fi
}

# --- resolve repo -----------------------------------------------------------

if ! REPO=$(resolve_repo); then
  echo "✗ Cannot resolve target repo. Pass --repo owner/repo, or run from inside an idd-config'd repo or a clone whose origin remote names owner/repo." >&2
  exit 2
fi

ISSUE_HOST=$(issue_host) || exit 2
UNREAD=""

ATTACH_DIR=".claude/.idd/attachments/issue-${NUMBER}"
MANIFEST="$ATTACH_DIR/_manifest.json"

# --- commands ---------------------------------------------------------------

case "$CMD" in

  download)
    mkdir -p "$ATTACH_DIR"
    read_urls

    TS=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    BY="${IDD_CALLER:-idd-skill}"

    if [ -z "$URLS" ]; then
      jq -n --argjson n "$NUMBER" --arg ts "$TS" --arg by "$BY" \
        '{issue: $n, fetched_at: $ts, fetched_by: $by, files: []}' > "$MANIFEST"
      no_attachments ". (empty manifest written)"
      exit 0
    fi

    GH_COM_TOKEN=$(token_of github.com)
    ISSUE_TOKEN=$GH_COM_TOKEN
    [ "$ISSUE_HOST" = github.com ] || ISSUE_TOKEN=$(token_of "$ISSUE_HOST")
    FILES_JSON="[]"

    while IFS= read -r url; do
      [ -z "$url" ] && continue
      # An explicit refusal must be recorded and skipped, not left to errexit.
      # `filename=$(decode_filename ...)` propagates the non-zero status, and
      # under `set -e` that aborted the WHOLE download — every attachment after
      # the refused one lost, with a partial manifest. Refusing one unsafe name
      # is not a reason to stop collecting the rest.
      #
      # A reserved name (#449 — status 3) is the same refusal with its reason
      # recorded: `error` stays "unsafe_filename", which is what `check` and
      # `verify` select on, and `reason` says which rule refused it.
      df_rc=0
      filename=$(decode_filename "$url") || df_rc=$?
      if [ "$df_rc" -eq 3 ]; then
        echo "⚠ refusing a reserved attachment filename (.gitignore / .gitattributes / _manifest.json) derived from: $url" >&2
        FILES_JSON=$(printf '%s' "$FILES_JSON" | jq \
          --arg url "$url" '. += [{filename: null, url: $url, error: "unsafe_filename", reason: "reserved_name"}]')
        continue
      elif [ "$df_rc" -ne 0 ]; then
        echo "⚠ refusing an unsafe attachment filename derived from: $url" >&2
        FILES_JSON=$(printf '%s' "$FILES_JSON" | jq \
          --arg url "$url" '. += [{filename: null, url: $url, error: "unsafe_filename"}]')
        continue
      fi
      # The name comes from the URL's LAST SEGMENT, which is not unique: two
      # perfectly legitimate attachments on one issue can both be `report.pdf`
      # from different repos. `curl -o` then wrote the second over the first,
      # the manifest kept BOTH rows (same filename, different url, different
      # sha256), and `verify` — which only checks that the path exists — passed
      # over an attachment that was irrecoverably gone.
      #
      # Disambiguated deterministically rather than refused: both files are
      # legitimate and the caller asked for both. The suffix is derived from the
      # URL, so re-running produces the same name, and it is inserted before the
      # extension so the file still opens with the right application.
      asset_name="$filename"   # before any de-collision suffix: the name the release knows it by
      if [ -e "$ATTACH_DIR/$filename" ] \
         && [ "$(printf '%s' "$FILES_JSON" | jq -r --arg f "$filename" --arg u "$url" \
                  '[.[] | select(.filename == $f and .url != $u)] | length')" != "0" ]; then
        sfx=$(printf '%s' "$url" | shasum -a 256 | cut -c1-8)
        case "$filename" in
          *.*) filename="${filename%.*}-${sfx}.${filename##*.}" ;;
          *)   filename="${filename}-${sfx}" ;;
        esac
        echo "ℹ two attachments share the basename — the second is stored as $filename" >&2
      fi
      target="$ATTACH_DIR/$filename"

      # A release asset goes through the API asset endpoint first (#382): the
      # browser URL 404s on a private repo even with a token. If the asset
      # cannot be looked up or that fetch fails, the URL itself is tried, so a
      # public repo this token cannot query through the API still downloads.
      fetched=0
      case "$url" in https://"$ISSUE_HOST"/*) TOKEN=$ISSUE_TOKEN ;; *) TOKEN=$GH_COM_TOKEN ;; esac
      if api_url=$(release_asset_api_url "$url" "$asset_name"); then
        if fetch "$target" "$api_url" "$TOKEN" -H "Accept: application/octet-stream"; then
          fetched=1
        fi
      fi
      if [ "$fetched" = 0 ] && fetch "$target" "$url" "$TOKEN"; then
        fetched=1
      fi

      if [ "$fetched" = 1 ]; then
        sha=$(shasum -a 256 "$target" | cut -d' ' -f1)
        size=$(file_size "$target")
        FILES_JSON=$(echo "$FILES_JSON" | jq \
          --arg fn "$filename" --arg url "$url" --arg sha "$sha" --argjson size "$size" \
          '. += [{filename: $fn, url: $url, sha256: $sha, size_bytes: $size}]')
        echo "✓ $filename ($size bytes)"
      else
        echo "⚠ Failed to download $url" >&2
        FILES_JSON=$(echo "$FILES_JSON" | jq \
          --arg fn "$filename" --arg url "$url" \
          '. += [{filename: $fn, url: $url, error: "download_failed"}]')
      fi
    done <<< "$URLS"

    jq -n \
      --argjson n "$NUMBER" \
      --arg ts "$TS" \
      --arg by "$BY" \
      --argjson files "$FILES_JSON" \
      '{issue: $n, fetched_at: $ts, fetched_by: $by, files: $files}' \
      > "$MANIFEST"

    echo "✓ Manifest: $MANIFEST"
    FAILED_COUNT=$(jq '[.files[] | select(.error != null)] | length' "$MANIFEST")
    if [ "$FAILED_COUNT" -gt 0 ]; then
      echo "⚠ $FAILED_COUNT attachment(s) failed or refused; see $MANIFEST" >&2
      exit 1
    fi
    ;;

  check)
    if [ ! -f "$MANIFEST" ]; then
      read_urls
      if [ -n "$URLS" ]; then
        echo "⚠ Issue #$NUMBER has attachments but manifest missing: $MANIFEST" >&2
        echo "   Run: bash \$CLAUDE_PLUGIN_ROOT/scripts/process-attachments.sh download $NUMBER" >&2
        exit 1
      fi
      no_attachments " (no manifest needed)."
      exit 0
    fi

    assert_manifest_valid "$MANIFEST"   # #189 — corrupt manifest must loud-fail, not false "up-to-date"
    read_urls; CURRENT=$URLS
    KNOWN=$(jq -r '.files[].url' "$MANIFEST" 2>/dev/null | sort -u || true)
    NEW=$(comm -23 <(echo "$CURRENT") <(echo "$KNOWN") | grep -v '^$' || true)

    if [ -n "$NEW" ]; then
      echo "⚠ Issue #$NUMBER has new attachments since manifest:" >&2
      echo "$NEW" | sed 's/^/   /' >&2
      echo "   Run: bash \$CLAUDE_PLUGIN_ROOT/scripts/process-attachments.sh download $NUMBER" >&2
      exit 1
    fi

    # A refused entry keeps its URL, so it counts as KNOWN and `check` used to
    # print a bare "up-to-date" over an attachment that is not on disk and never
    # will be. It IS known — re-running download reproduces the same refusal —
    # so it must not be reported as drift; but it must not be silent either.
    REFUSED=$(jq '[.files[] | select(.error == "unsafe_filename")] | length' "$MANIFEST" 2>/dev/null || echo 0)
    echo "✓ Manifest up-to-date for #$NUMBER ($(jq '.files | length' "$MANIFEST") files)"
    if [ "${REFUSED:-0}" -gt 0 ]; then
      echo "⚠ $REFUSED attachment(s) refused for an unsafe filename — permanently unavailable, not re-fetchable." >&2
      jq -r '.files[] | select(.error == "unsafe_filename") | "   refused: \(.url)"' "$MANIFEST" >&2
    fi
    ;;

  verify)
    if [ ! -f "$MANIFEST" ]; then
      echo "ℹ No manifest for #$NUMBER (skipping verify)."
      exit 0
    fi

    assert_manifest_valid "$MANIFEST"   # #189 — corrupt manifest must loud-fail, not false "all present"
    # `select(.filename != null)`, and the reason is the difference between the
    # two ways an entry can lack a file on disk:
    #
    #   download_failed   keeps a real filename, and is TRANSIENT. Re-fetching
    #                     clears it, which is exactly what this gate should
    #                     force. Still blocks.
    #   unsafe_filename   has filename == null, and is DETERMINISTIC. Re-fetching
    #                     reproduces the same refusal.
    #
    # Without the select, `jq -r` printed the literal string `null`, `[ -z ]` was
    # false, and the loop tested `-f "$ATTACH_DIR/null"` — so one attacker-shaped
    # (or merely dash-leading) attachment URL made this exit 1 forever, and this
    # is idd-close Step 1.4. A gate with no remediation path does not gate, it
    # bricks. So a refusal is reported and does not block; only drift blocks.
    MISSING=0
    while IFS= read -r filename; do
      [ -z "$filename" ] && continue
      if [ ! -f "$ATTACH_DIR/$filename" ]; then
        echo "⚠ Manifest references $filename but file missing on disk." >&2
        MISSING=$((MISSING + 1))
      fi
    done < <(jq -r '.files[] | select(.filename != null) | .filename' "$MANIFEST" 2>/dev/null)

    REFUSED=$(jq '[.files[] | select(.error == "unsafe_filename")] | length' "$MANIFEST" 2>/dev/null || echo 0)
    if [ "${REFUSED:-0}" -gt 0 ]; then
      echo "⚠ $REFUSED attachment(s) were refused at download time for an unsafe filename." >&2
      jq -r '.files[] | select(.error == "unsafe_filename") | "   refused: \(.url)"' "$MANIFEST" >&2
      echo "   They are permanently unavailable — do NOT reference them in the closing comment." >&2
    fi

    if [ "$MISSING" -gt 0 ]; then
      echo "⚠ $MISSING attachment(s) missing — closing comment may have broken references." >&2
      exit 1
    fi

    echo "✓ All attachments present for #$NUMBER"
    ;;

  *)
    echo "Unknown command: $CMD" >&2
    echo "Usage: $0 {download|check|verify} <issue-number> [--repo owner/repo]" >&2
    exit 2
    ;;
esac
