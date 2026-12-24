#!/usr/bin/env bash
# process-attachments.sh — IDD attachment download/check/verify helper
#
# Mechanical work for attachment processing:
#   - download: fetch all attachment URLs in issue body/comments to .claude/.idd/attachments/issue-NNN/
#   - check:    verify manifest covers current issue attachment list (downstream skills)
#   - verify:   confirm manifest-listed files still exist on disk, with the content the manifest records (idd-close)
#   - register-local: keep a file on this machine instead of uploading it (#420): copy it to the folder of the issue,
#               make sure git ignores the copy, and add it to the manifest as a local entry
#
# Parsing (docx -> text, pdf -> text) is NOT this script's job — Claude uses
# MCP tools (che-word-mcp, che-pdf-mcp) or Read tool on the downloaded files.
#
# Usage:
#   process-attachments.sh download <issue-number> [--repo owner/repo]
#   process-attachments.sh check    <issue-number> [--repo owner/repo]
#   process-attachments.sh verify   <issue-number> [--repo owner/repo]
#   process-attachments.sh register-local <issue-number> --file <path> --name <stored name> --source <text>
#
# register-local prints `local<TAB>NAME<TAB>PATH<TAB>BYTES<TAB>SHA-256`. It reads nothing from GitHub. NAME differs from
# --name when another file has that name. --source says where the file came from; the manifest is committed, so it holds
# nothing private. scripts/attach-upload.py is the caller: it decides, picks the name and writes the table on the issue.
# A file that is not in this working tree: `check`, `download` and `verify` say so, and it blocks nothing.
#
# download writes over a file on disk only when that file is what the manifest records for the same URL (its SHA-256):
# anything else that is there can be the only copy of a file that was kept here. A manifest and its folder have
# one writer at a time (lock_folder); a run that waited too long for the other one writes nothing and exits 1.
#
# Target repo without --repo (references/config-protocol.md): the answer
# of scripts/find-idd-config.sh: the github_repo of this repository's IDD
# configuration, else its `origin` remote (#636, #321, #830).
#
# Env:
#   IDD_CALLER — name of calling skill (recorded in manifest fetched_by);
#                allowed values + semantics: references/idd-caller-registry.md (#161)
#   IDD_ATTACHMENTS_LOCK_WAIT — seconds to wait for another run that writes the same manifest (default 60)
#
# Exit codes:
#   0 — success / no attachments / up-to-date
#   1 — manifest missing / new attachments detected / files missing on disk or changed since the manifest was written
#       / download incomplete (download_failed or unsafe_filename in manifest)
#       / register-local: git does not ignore the copy, or it could not be written (then the manifest is as it was)
#       / register-local, download: another run held the folder for the whole wait (nothing is written)
#   2 — usage error / cannot resolve repo / attachment-list fetch failure
#       (gh/jq — network, auth, malformed JSON; detect_urls returns 2, #186)
#       / corrupt or malformed _manifest.json (not a JSON object with a 'files'
#       array — incl. 0-byte/truncated; check/verify, #189; download, when it names local entries, #420)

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
LOCAL_FILE=""; LOCAL_NAME=""; LOCAL_SOURCE=""   # register-local

# Shift positional args, then parse flags
if [ $# -ge 2 ]; then shift 2; fi
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) REPO="$2"; shift 2 ;;
    --cwd)
      [ $# -ge 2 ] && [ -n "$2" ] || { echo "✗ --cwd needs a path" >&2; exit 2; }
      WORK_DIR="$2"; shift 2 ;;
    --file|--name|--source)
      [ "$CMD" = register-local ] && [ $# -ge 2 ] && [ -n "$2" ] || { echo "✗ $1 needs a value and belongs to register-local" >&2; exit 2; }
      case "$1" in --file) LOCAL_FILE="$2" ;; --name) LOCAL_NAME="$2" ;; *) LOCAL_SOURCE="$2" ;; esac
      shift 2 ;;
    *) echo "Unknown flag: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$CMD" ] || [ -z "$NUMBER" ]; then
  cat >&2 <<EOF
Usage: $0 {download|check|verify} <issue-number> [--repo owner/repo] [--cwd path]
       $0 register-local <issue-number> --file path --name name --source text [--cwd path]

  download  Fetch attachments from issue body/comments to .claude/.idd/attachments/issue-N/
  check     Verify manifest covers current issue attachment list (downstream skills)
  verify    Confirm manifest-listed files still exist on disk and are unchanged (idd-close)
  register-local  Keep a file in .claude/.idd/attachments/issue-N/ on this machine, ignored by git, and list it in the manifest
EOF
  exit 2
fi

# From the caller's directory, before --cwd moves away from it
case "$LOCAL_FILE" in ''|/*) ;; *) LOCAL_FILE="$PWD/$LOCAL_FILE" ;; esac

if [ -n "$WORK_DIR" ]; then
  # Before anything is looked up or written. A path that cannot be entered is
  # "cannot tell" (exit 2), never a quiet run against the caller's directory.
  cd -- "$WORK_DIR" 2>/dev/null \
    || { echo "✗ --cwd: cannot enter '$WORK_DIR'. Nothing was read or written." >&2; exit 2; }
fi

# --- helpers ----------------------------------------------------------------

# The target repository when the caller passed no --repo (#636, #321, #830): scripts/find-idd-config.sh, the one
# implementation of the configuration lookup. Its reasons go to stderr.
resolve_repo() {
  if [ -n "$REPO" ]; then echo "$REPO"; return 0; fi
  bash "$SCRIPT_LIB/../find-idd-config.sh" repo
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
# --path-as-is: curl would otherwise remove `.` and `..` and ask for another path than the one that was checked.
# --globoff: `[` and `{` in a URL are characters, not a list of requests. On a redirect to another host curl drops
# the Authorization header (since 7.58; fixture 35 checks the curl that runs).
fetch() {
  local target="$1" url="$2" token="$3"; shift 3
  if [ -n "$token" ]; then set -- -H "Authorization: token $token" ${@+"$@"}; fi
  curl -sLf --path-as-is --globoff ${@+"$@"} -o "$target" "$url"
}

# say_unread LINES: links that look like attachments and are not fetched here. Never reported as "no attachments".
say_unread() {
  [ -n "$1" ] || return 0
  echo "⚠ Issue #$NUMBER links files that this script does not fetch. Open them by hand:" >&2
  printf '%s\n' "$1" | sed 's/^/   /' >&2
  echo "   It reads the attachment URLs of github.com and the host of the issue ($ISSUE_HOST: --repo HOST/OWNER/REPO, else GH_HOST)." >&2
}

# no_attachments TEXT: the line for "none", or what is true when there are links that were not read.
no_attachments() {
  if [ -n "$LOCAL_ROWS" ]; then echo "ℹ Issue #$NUMBER: no attachment to fetch; the files it lists are kept on one machine only."
  elif [ -n "$UNREAD" ]; then echo "ℹ Issue #$NUMBER: no attachment that can be fetched here; the links that were not read are listed on stderr."
  else echo "ℹ Issue #$NUMBER has no attachments$1"; fi
}

# read_urls: sets LINKS (one line each, `get URL` or `unsafe URL`: the verdict stays on the line of its URL), URLS (the
# URLs of LINKS), UNREAD (look like attachments, not fetched here) and LOCAL_ROWS (`NAME<TAB>SHA-256`: the files the
# issue lists as kept on one machine, #420).
read_urls() {
  local all rows refused
  # Read through lib/gh-rest.sh (REST, porcelain field names): the porcelain issue read is
  # GraphQL, which Claude Code cloud sessions block (#416).
  ISSUE_JSON=$(bash "$GH_REST" issue-view "$NUMBER" --repo "$REPO" --json body,comments) || return 2
  rows=$(printf '%s\n' "$ISSUE_JSON" | python3 -I "$SCRIPT_LIB/local_attachments.py" rows "$NUMBER") || return 2
  LOCAL_ROWS=$(printf '%s\n' "$rows" | sed -n "s/^row$TAB//p")
  refused=$(printf '%s\n' "$rows" | sed -n "s/^refused$TAB//p")
  [ -z "$refused" ] || echo "⚠ Issue #$NUMBER: $refused row(s) under 'Local attachments' do not have the fixed form and were not read." >&2
  all=$(detect_urls) || return 2
  UNREAD=$(printf '%s\n' "$all" | sed -n 's/^unread //p')
  LINKS=$(printf '%s\n' "$all" | sed '/^unread /d')
  URLS=$(printf '%s\n' "$LINKS" | sed 's/^[a-z]* //')
  say_unread "$UNREAD"
}

detect_urls() { # one line a link: `get URL`, `unsafe URL` or `unread URL` (lib/attachment_links.py)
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
  # The fetch is in read_urls, its only caller, for the table of local files as well (#420).
  local content
  content=$(printf '%s\n' "$ISSUE_JSON" | jq -r '.body, .comments[].body') || return 2
  # Which links count, and which are never requested: scripts/lib/attachment_links.py. The text is written by anyone.
  printf '%s\n' "$content" | python3 -I "$SCRIPT_LIB/attachment_links.py" "$ISSUE_HOST" || return 2
}

# local_entries -> the local entries of the manifest as a JSON array, [] without a manifest (#420). They have no URL:
# a download cannot bring them back, so it must not write a manifest without them. A manifest that cannot be read and
# names local entries is not overwritten; any other broken one is rebuilt, as before.
local_entries() {
  [ -s "$MANIFEST" ] || { echo '[]'; return 0; }
  jq -ce 'if type=="object" and (.files|type)=="array" then [.files[] | select(type=="object" and .storage == "local")]
          else error("no manifest") end' "$MANIFEST" 2>/dev/null && return 0
  grep -q '"storage"' "$MANIFEST" || { echo '[]'; return 0; }
  echo "✗ Manifest is corrupt and names files that are kept only here: $MANIFEST" >&2
  echo "   Nothing was fetched or written. Repair it by hand: these entries cannot be fetched again." >&2
  return 2
}

# write_manifest TEXT: in one step, so that a run that ends in the middle leaves the old one
write_manifest() {
  printf '%s\n' "$1" > "$MANIFEST.tmp.$$" && mv -f "$MANIFEST.tmp.$$" "$MANIFEST"
}

# lock_folder DIR: from here to the end of this (sub)shell no other run of this script holds DIR, which has to be there.
# The lock is on the open folder (file descriptor 9): it leaves no file behind, and it goes with the process, however that
# ends, so no lock is ever stale. 1, with a message, when another run held it for the whole wait.
lock_folder() {
  local rc=0
  exec 9< "$1" || return 1
  python3 -I -c '
import errno, fcntl, sys, time
end = time.monotonic() + (float(sys.argv[1]) if sys.argv[1].isdigit() else 60)
while True:
    try:
        fcntl.flock(9, fcntl.LOCK_EX | fcntl.LOCK_NB)
        sys.exit(0)
    except OSError as exc:
        if exc.errno not in (errno.EWOULDBLOCK, errno.EAGAIN, errno.EACCES, errno.EINTR):
            sys.exit(4)
    if time.monotonic() >= end:
        sys.exit(5)
    time.sleep(0.05)' "${IDD_ATTACHMENTS_LOCK_WAIT:-60}" || rc=$?
  case "$rc" in
    0) return 0 ;;
    4) echo "⚠ this file system has no locks: do not let two sessions write the attachments of #$NUMBER at the same time." >&2; return 0 ;;
    5) echo "✗ another session goes on writing in $1. Nothing was written; run the same call again." >&2; return 1 ;;
    *) echo "✗ $1 could not be locked. Nothing was written." >&2; return 1 ;;
  esac
}

# put_file FROM SHA-256 TARGET: in one step, and only the bytes that were looked at
put_file() {
  local part="$ATTACH_DIR/.idd-part.$$"
  if cp "$1" "$part" && [ "$(shasum -a 256 < "$part" | cut -d' ' -f1)" = "$2" ] && mv -f "$part" "$3"; then return 0; fi
  rm -f "$part"; return 1
}

# name_taken NAME URL SHA-256 -> 0 when a download of URL must not be stored as NAME, in any letter case (#420):
#   - a local entry, a row of the issue's table, or another URL of this run has it; or
#   - a file with that name is there, and it is neither what was fetched (SHA-256; empty: nothing was) nor what the
#     manifest records for this URL. It can be the only copy of a file that was kept here on another branch, where the
#     manifest of that branch is not in the working tree; and anyone can post a URL that ends in its name.
# What cannot be told counts as taken. Reads $FILES_JSON (the entries of this run so far), $OLD (the URL entries there were).
name_taken() {
  local rc=0 is
  printf '%s' "$FILES_JSON" | jq -e --arg f "$1" --arg u "$2" --arg rows "$LOCAL_ROWS" '($f | ascii_downcase) as $n
    | any(.[]; (.filename // "" | ascii_downcase) == $n and (.storage == "local" or .url != $u))
      or any($rows | split("\n")[] | select(. != "") | split("\t")[0]; ascii_downcase == $n)' >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || return 0
  [ -e "$ATTACH_DIR/$1" ] || [ -L "$ATTACH_DIR/$1" ] || return 1
  [ -f "$ATTACH_DIR/$1" ] && is=$(shasum -a 256 < "$ATTACH_DIR/$1" 2>/dev/null | cut -d' ' -f1) && [ "${#is}" -eq 64 ] || return 0
  [ "$is" != "$3" ] || return 1
  printf '%s' "$OLD" | jq -e --arg f "$1" --arg u "$2" --arg s "$is" \
    'any(.[]; (.filename // "" | ascii_downcase) == ($f | ascii_downcase) and .url == $u and .sha256 == $s)' >/dev/null 2>&1 && return 1
  return 0
}

# unregistered -> the rows of the issue's table (`NAME<TAB>SHA-256`) that have no local entry in the manifest
unregistered() {
  local name sha
  while IFS="$TAB" read -r name sha; do
    [ -n "$name" ] || continue
    if [ -f "$MANIFEST" ] && jq -e --arg f "$name" --arg s "$sha" \
         'any(.files[]; .storage == "local" and .filename == $f and .sha256 == $s)' "$MANIFEST" >/dev/null 2>&1; then continue; fi
    printf '%s\t%s\n' "$name" "$sha"
  done <<< "$LOCAL_ROWS"
}
say_unregistered() { # rows
  echo "⚠ Issue #$NUMBER lists files that are kept on one machine only, and the manifest here does not have them:" >&2
  printf '%s\n' "$1" | sed "s|^|   $ATTACH_DIR/|; s|$TAB|  SHA-256 |" >&2
  echo "   They were never uploaded, so no download brings them. Commit $MANIFEST on the machine that has them." >&2
}

# in_main_tree NAME SHA-256 -> the path of that file in the main working tree, when it is there with these bytes
in_main_tree() {
  local top prefix path
  top=$(python3 -I "$SCRIPT_LIB/mainworktree.py" . 2>/dev/null) || return 1
  prefix=$(env -u GIT_DIR -u GIT_WORK_TREE git rev-parse --show-prefix 2>/dev/null) || return 1
  path="$top/$prefix$ATTACH_DIR/$1"
  [ -f "$path" ] && [ "$(shasum -a 256 < "$path" | cut -d' ' -f1)" = "$2" ] && printf '%s\n' "$path"
}

# say_absent: local entries whose file is not in this working tree. Not a failure: they were never meant to be
# everywhere. Whether another clone on this machine has one cannot be told; the main working tree is looked at.
say_absent() {
  local name sha there
  while IFS="$TAB" read -r sha name; do
    [ -n "$name" ] && [ ! -f "$ATTACH_DIR/$name" ] || continue
    if there=$(in_main_tree "$name" "$sha"); then
      echo "⚠ $name was never uploaded, and is not in this working tree (僅存本機、這個工作目錄沒有). The main working tree has it: $there" >&2
    else
      echo "⚠ $name was never uploaded, and is not in this working tree (僅存本機、這個工作目錄沒有): do not count on reading it here." >&2
    fi
  done < <(jq -r '.files[] | select(.storage == "local" and .filename != null) | "\(.sha256 // "-")\t\(.filename)"' "$MANIFEST" 2>/dev/null)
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

TAB=$(printf '\t')
NL=$'\n'

# --- register-local (#420) --------------------------------------------------
# Before anything asks GitHub: this command needs no repository, no host and no token.

# tree_of DIR -> the top of the git working tree DIR is in, `none` when it is in none; 1 when that cannot be told
tree_of() {
  local said
  if said=$(LC_ALL=C git -C "$1" rev-parse --show-toplevel 2>&1); then printf '%s\n' "$said"; return 0; fi
  case "$said" in *"not a git repository (or any"*) echo none ;; *) return 1 ;; esac
}

# git_ignores PATH -> 0 git ignores it, or there is no git repository here · 1 it does not · 2 it cannot be told
# Asked for the deepest folder of PATH that is there: when that is in a repository of its own (a .claude that is one),
# the rules written here do not reach the file, and that repository would commit it (#420).
git_ignores() {
  local rc=0 top there dir
  dir=$(dirname -- "$1")
  while [ ! -d "$dir" ]; do [ ! -L "$dir" ] || return 2; dir=$(dirname -- "$dir"); done
  top=$(tree_of .) && there=$(tree_of "$dir") || return 2
  if [ "$top" != "$there" ]; then echo "✗ $dir is in a git repository of its own, not in the one of this folder." >&2; return 2; fi
  [ "$top" != none ] || return 0
  git check-ignore -q -- "$1" 2>/dev/null || rc=$?
  [ "$rc" -le 1 ] || rc=2
  return "$rc"
}

# keep_out_of_git PATH: git ignores PATH afterwards, on this branch and on every other one. 1 when that is not so.
# .gitignore is what a repository carries along, for other clones. It is a tracked file: on a branch without that
# commit, or after `git stash`, it is not there, and `git add -A` would take the file. So the rule goes to info/exclude
# of the git directory as well, which every branch and every linked worktree of this clone uses.
IGNORE_MARK="idd: attachments kept on this machine only (#420)"
# One run at a time, in a subshell: git-ignore-block.sh does not write in one step.
keep_out_of_git() (
  rc=0
  if [ "$(tree_of .)" != none ]; then lock_folder "$(git rev-parse --git-common-dir)" || return 1; fi
  git_ignores "$1" || rc=$?
  [ "$rc" -ne 2 ] || return 1
  if [ "$rc" -eq 1 ]; then
    bash "$SCRIPT_LIB/../git-ignore-block.sh" --target ./.gitignore --marker "$IGNORE_MARK" \
      --direction exclude -- '.claude/.idd/attachments/*/*' '!.claude/.idd/attachments/*/_manifest.json' || return 1
  fi
  if [ "$(tree_of .)" != none ]; then
    ( . "$SCRIPT_LIB/runtime-ignore.sh" && idd_exclude_lines . "$IGNORE_MARK" \
        '**/.claude/.idd/attachments/*/*' '!**/.claude/.idd/attachments/*/_manifest.json' ) || return 1
  fi
  git_ignores "$1" || return 1
  [ "$rc" -eq 0 ] || echo "ℹ added to .gitignore: the attachments of issues, all but _manifest.json. Commit .gitignore with the manifest." >&2
)

say_not_ignored() { # path
  echo "✗ git does not ignore $1, or it could not be told (a later rule of .gitignore, a tracked file, a link, a repository inside this one, a git directory that cannot be written). The file was not copied: it would go out with a commit." >&2
}

register_local() {
  local dir manifest name base ext n sha size entry seen target files
  [ -n "$LOCAL_FILE" ] && [ -n "$LOCAL_NAME" ] && [ -n "$LOCAL_SOURCE" ] \
    || { echo "✗ register-local needs --file, --name and --source. Nothing was written." >&2; return 2; }
  [[ "$NUMBER" =~ ^[1-9][0-9]*$ ]] || { echo "✗ '$NUMBER' is not an issue number. Nothing was written." >&2; return 2; }
  [ -f "$LOCAL_FILE" ] && [ -r "$LOCAL_FILE" ] || { echo "✗ not a file that can be read: $LOCAL_FILE. Nothing was written." >&2; return 2; }
  python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import local_attachments as l; sys.exit(not l.valid_name(sys.argv[2]))' \
    "$SCRIPT_LIB" "$LOCAL_NAME" || { echo "✗ --name holds ASCII letters, digits, '.', '_' and '-' only, and is not a reserved name. Nothing was written." >&2; return 2; }
  dir=".claude/.idd/attachments/issue-$NUMBER"; manifest="$dir/_manifest.json"
  ATTACH_DIR="$dir"; MANIFEST="$manifest"
  [ ! -e "$manifest" ] || assert_manifest_valid "$manifest"   # before anything is written; again below, under the lock
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR   # a git hook hands these down; the directory decides

  sha=$(shasum -a 256 < "$LOCAL_FILE" | cut -d' ' -f1); size=$(file_size "$LOCAL_FILE")
  [ "${#sha}" -eq 64 ] || { echo "✗ the SHA-256 of the file could not be read. Nothing was written." >&2; return 1; }

  # Before the copy: a file that git does not ignore goes out with the next commit of the folder, which is an upload.
  if ! keep_out_of_git "$dir/$LOCAL_NAME"; then say_not_ignored "$dir/$LOCAL_NAME"; return 1; fi
  mkdir -p "$dir" && lock_folder "$dir" || return 1
  [ ! -e "$manifest" ] || assert_manifest_valid "$manifest"

  # A name that another file has is changed, never overwritten. The same file under the same name is the same entry, so
  # a call that is made again, after it was interrupted for one, adds nothing.
  name="$LOCAL_NAME"; n=0
  case "$name" in ?*.*) base="${name%.*}"; ext=".${name##*.}" ;; *) base="$name"; ext="" ;; esac
  while :; do
    entry=none
    [ ! -f "$manifest" ] || entry=$(jq -r --arg f "$name" --arg s "$sha" '
      [.files[] | select((.filename // "" | ascii_downcase) == ($f | ascii_downcase))]
      | if length == 0 then "none" elif all(.[]; .storage == "local" and .filename == $f and .sha256 == $s) then "same" else "other" end' "$manifest" 2>/dev/null) \
      || { echo "✗ the entries of $manifest could not be read. Nothing was written." >&2; return 1; }
    seen=""
    if [ -e "$dir/$name" ] || [ -L "$dir/$name" ]; then seen=$(shasum -a 256 "$dir/$name" 2>/dev/null | cut -d' ' -f1) || seen=unread; [ -n "$seen" ] || seen=unread; fi
    if [ "$entry" != other ] && { [ -z "$seen" ] || [ "$seen" = "$sha" ]; }; then break; fi
    n=$((n + 1)); [ "$n" -le 999 ] || { echo "✗ no free name for $LOCAL_NAME in $dir. Nothing was written." >&2; return 1; }
    name="${base}_$(printf '%03d' "$n")$ext"
  done
  target="$dir/$name"

  if ! git_ignores "$target"; then say_not_ignored "$target"; return 1; fi   # the name that was taken, not the one asked for
  if [ -z "$seen" ] && ! put_file "$LOCAL_FILE" "$sha" "$target"; then
    echo "✗ the file could not be copied to $target. The manifest was not changed." >&2; return 1
  fi
  if [ "$entry" = none ]; then
    if [ -f "$manifest" ]; then files=$(cat "$manifest")
    else files=$(jq -n --argjson n "$NUMBER" --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg by "${IDD_CALLER:-idd-skill}" \
                   '{issue: $n, fetched_at: $ts, fetched_by: $by, files: []}'); fi
    files=$([ -n "$files" ] && printf '%s' "$files" | jq --arg f "$name" --arg s "$sha" --argjson b "$size" --arg src "$LOCAL_SOURCE" \
      '.files += [{storage: "local", filename: $f, sha256: $s, size_bytes: $b, source: $src}]') && write_manifest "$files" \
      || { echo "✗ $target is there, and $manifest could not be written. Run the same call again." >&2; return 1; }
  fi
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1 && git check-ignore -q -- "$manifest" 2>/dev/null; then
    echo "ℹ git ignores $manifest too: on another machine nothing says that this file exists, but the issue." >&2
  fi
  if [ "${CLAUDE_CODE_REMOTE:-}" = true ]; then
    echo "⚠ This is a cloud session: its working tree is gone when the session ends, and git ignores the file. Save $target elsewhere before that." >&2
  fi
  printf 'local\t%s\t%s\t%s\t%s\n' "$name" "$target" "$size" "$sha"
}

if [ "$CMD" = register-local ]; then
  rc=0; register_local || rc=$?
  exit "$rc"
fi

# --- resolve repo -----------------------------------------------------------

if ! REPO=$(resolve_repo); then
  echo "✗ Cannot resolve target repo. Pass --repo owner/repo, or run from inside an idd-config'd repo or a clone whose origin remote names owner/repo." >&2
  exit 2
fi

ISSUE_HOST=$(issue_host) || exit 2
UNREAD=""; LINKS=""; ISSUE_JSON=""; LOCAL_ROWS=""

ATTACH_DIR=".claude/.idd/attachments/issue-${NUMBER}"
MANIFEST="$ATTACH_DIR/_manifest.json"

# --- commands ---------------------------------------------------------------

case "$CMD" in

  download)
    read_urls

    TS=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    BY="${IDD_CALLER:-idd-skill}"
    KEPT=$(local_entries) || exit 2   # read again below, under the lock: a register-local can come in between
    MISSED=$(unregistered)
    [ -z "$MISSED" ] || say_unregistered "$MISSED"

    if [ -z "$URLS" ]; then
      # #404: no manifest for an issue without attachments. `check` and `verify` need none then, and an empty one
      # ended up in the pull request of every repository. One that is there is brought up to date.
      if [ ! -e "$MANIFEST" ]; then
        no_attachments ". (no manifest needed)"
        exit 0
      fi
      lock_folder "$ATTACH_DIR" || exit 1
      KEPT=$(local_entries) || exit 2
      NEW_MANIFEST=$(jq -n --argjson n "$NUMBER" --arg ts "$TS" --arg by "$BY" --argjson files "$KEPT" \
        '{issue: $n, fetched_at: $ts, fetched_by: $by, files: $files}')
      write_manifest "$NEW_MANIFEST"
      say_absent
      if [ "$KEPT" = '[]' ]; then no_attachments ". (empty manifest written)"
      else echo "ℹ Issue #$NUMBER: no attachment to fetch; its files that are kept on one machine stay in $MANIFEST."; fi
      exit 0
    fi

    GH_COM_TOKEN=$(token_of github.com)
    ISSUE_TOKEN=$GH_COM_TOKEN
    [ "$ISSUE_HOST" = github.com ] || ISSUE_TOKEN=$(token_of "$ISSUE_HOST")
    # Everything is fetched into a folder of this run first, without the lock (a fetch can take minutes). Where a file
    # goes is decided afterwards, when what is there and what the manifest says do not change any more (#420).
    STAGE=$(mktemp -d "${TMPDIR:-/tmp}/idd-attachments.XXXXXX") || exit 1
    trap 'rm -rf "$STAGE"' EXIT
    FETCHED=""; COUNT=0   # one line a link: verdict, URL, number of the file in $STAGE, name (last: it can hold spaces)

    while IFS=' ' read -r verdict url; do
      [ -n "$verdict$url" ] || continue
      COUNT=$((COUNT + 1))
      # Only the word `get` leads to a request. Any other word, and a line without one, is refused and recorded.
      if [ "$verdict" != get ] || [ -z "$url" ]; then
        echo "⚠ refusing an unsafe attachment URL (its path holds '.', '..' or an encoded separator), not requested: $url" >&2
        FETCHED="${FETCHED}unsafe$TAB${url:--}$TAB$COUNT$TAB-$NL"
        continue
      fi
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
        FETCHED="${FETCHED}reserved$TAB$url$TAB$COUNT$TAB-$NL"
        continue
      elif [ "$df_rc" -ne 0 ]; then
        echo "⚠ refusing an unsafe attachment filename derived from: $url" >&2
        FETCHED="${FETCHED}unsafe$TAB$url$TAB$COUNT$TAB-$NL"
        continue
      fi
      part="$STAGE/$COUNT"

      # A release asset goes through the API asset endpoint first (#382): the
      # browser URL 404s on a private repo even with a token. If the asset
      # cannot be looked up or that fetch fails, the URL itself is tried, so a
      # public repo this token cannot query through the API still downloads.
      fetched=0
      case "$url" in https://"$ISSUE_HOST"/*) TOKEN=$ISSUE_TOKEN ;; *) TOKEN=$GH_COM_TOKEN ;; esac
      if api_url=$(release_asset_api_url "$url" "$filename"); then
        if fetch "$part" "$api_url" "$TOKEN" -H "Accept: application/octet-stream"; then
          fetched=1
        fi
      fi
      if [ "$fetched" = 0 ] && fetch "$part" "$url" "$TOKEN"; then
        fetched=1
      fi
      if [ "$fetched" = 1 ] && [ -f "$part" ]; then FETCHED="${FETCHED}ok$TAB$url$TAB$COUNT$TAB$filename$NL"
      else
        echo "⚠ Failed to download $url" >&2
        FETCHED="${FETCHED}failed$TAB$url$TAB$COUNT$TAB$filename$NL"
      fi
    done <<< "$LINKS"

    mkdir -p "$ATTACH_DIR" && lock_folder "$ATTACH_DIR" || exit 1
    KEPT=$(local_entries) || exit 2
    OLD=$(jq -c '[.files[] | select(type == "object" and .storage != "local" and .url != null)]' "$MANIFEST" 2>/dev/null) || OLD='[]'
    [ -n "$OLD" ] || OLD='[]'
    FILES_JSON="$KEPT"

    while IFS="$TAB" read -r verdict url count wanted; do
      case "$verdict" in
        '') continue ;;
        unsafe)
          [ "$url" != - ] || url=""
          FILES_JSON=$(printf '%s' "$FILES_JSON" | jq --arg url "$url" '. += [{filename: null, url: $url, error: "unsafe_filename"}]')
          continue ;;
        reserved)
          FILES_JSON=$(printf '%s' "$FILES_JSON" | jq --arg url "$url" '. += [{filename: null, url: $url, error: "unsafe_filename", reason: "reserved_name"}]')
          continue ;;
      esac
      part="$STAGE/$count"; sha=""
      if [ "$verdict" = ok ]; then sha=$(shasum -a 256 < "$part" | cut -d' ' -f1); fi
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
      # The name of a file that is kept here is taken as well (name_taken, #420).
      filename="$wanted"; try=0
      while name_taken "$filename" "$url" "$sha"; do
        try=$((try + 1))
        [ "$try" -le 9 ] || { echo "✗ no free name for $wanted in $ATTACH_DIR. The manifest was not changed." >&2; exit 1; }
        sfx=$(printf '%s' "$url" | shasum -a 256 | cut -c1-8); [ "$try" -eq 1 ] || sfx="$sfx-$try"
        case "$wanted" in
          *.*) filename="${wanted%.*}-${sfx}.${wanted##*.}" ;;
          *)   filename="${wanted}-${sfx}" ;;
        esac
      done
      [ "$filename" = "$wanted" ] || echo "ℹ $wanted is the name of another attachment or of a file that was here — this one is stored as $filename" >&2
      target="$ATTACH_DIR/$filename"

      if [ "$verdict" = ok ]; then
        if [ -L "$target" ] || [ ! -f "$target" ] || [ "$(shasum -a 256 < "$target" | cut -d' ' -f1)" != "$sha" ]; then
          put_file "$part" "$sha" "$target" || { echo "✗ $filename could not be written to $ATTACH_DIR. The manifest was not changed." >&2; exit 1; }
        fi
        size=$(file_size "$target")
        FILES_JSON=$(echo "$FILES_JSON" | jq \
          --arg fn "$filename" --arg url "$url" --arg sha "$sha" --argjson size "$size" \
          '. += [{filename: $fn, url: $url, sha256: $sha, size_bytes: $size}]')
        echo "✓ $filename ($size bytes)"
      else
        FILES_JSON=$(echo "$FILES_JSON" | jq \
          --arg fn "$filename" --arg url "$url" \
          '. += [{filename: $fn, url: $url, error: "download_failed"}]')
      fi
    done <<< "$FETCHED"

    NEW_MANIFEST=$(jq -n \
      --argjson n "$NUMBER" \
      --arg ts "$TS" \
      --arg by "$BY" \
      --argjson files "$FILES_JSON" \
      '{issue: $n, fetched_at: $ts, fetched_by: $by, files: $files}')
    write_manifest "$NEW_MANIFEST"

    echo "✓ Manifest: $MANIFEST"
    say_absent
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
      MISSED=$(unregistered)
      if [ -n "$MISSED" ]; then say_unregistered "$MISSED"; exit 1; fi
      no_attachments " (no manifest needed)."
      exit 0
    fi

    assert_manifest_valid "$MANIFEST"   # #189 — corrupt manifest must loud-fail, not false "up-to-date"
    read_urls; CURRENT=$URLS
    KNOWN=$(jq -r '.files[].url // empty' "$MANIFEST" 2>/dev/null | LC_ALL=C sort -u || true)
    # comm needs one order on both sides, whatever the locale (attachment_links.py sorts by code point)
    NEW=$(LC_ALL=C comm -23 <(printf '%s\n' "$CURRENT" | LC_ALL=C sort -u) <(echo "$KNOWN") | grep -v '^$' || true)

    if [ -n "$NEW" ]; then
      echo "⚠ Issue #$NUMBER has new attachments since manifest:" >&2
      echo "$NEW" | sed 's/^/   /' >&2
      echo "   Run: bash \$CLAUDE_PLUGIN_ROOT/scripts/process-attachments.sh download $NUMBER" >&2
      exit 1
    fi

    MISSED=$(unregistered)
    if [ -n "$MISSED" ]; then say_unregistered "$MISSED"; exit 1; fi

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
    say_absent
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
    #
    # A local entry (#420) was never uploaded, and only the working tree it was made in has the file. Elsewhere it is reported
    # and does not block: nothing there can bring it back.
    # A file that is there is compared with the SHA-256 the manifest has for it, whatever kind of entry it is (#420).
    MISSING=0; CHANGED=0; ABSENT=0
    while IFS="$TAB" read -r storage sha filename; do
      [ -z "$filename" ] && continue
      if [ -f "$ATTACH_DIR/$filename" ]; then
        [ "$sha" != - ] || continue
        if [ "$(shasum -a 256 "$ATTACH_DIR/$filename" 2>/dev/null | cut -d' ' -f1)" != "$sha" ]; then
          echo "⚠ $filename is not the file the manifest records: its SHA-256 differs." >&2
          CHANGED=$((CHANGED + 1))
        fi
      elif [ "$storage" = local ]; then
        ABSENT=$((ABSENT + 1))
      else
        echo "⚠ Manifest references $filename but file missing on disk." >&2
        MISSING=$((MISSING + 1))
      fi
    done < <(jq -r '.files[] | select(.filename != null) | 
      def word: if type == "string" and . != "" then . else "-" end; "\(.storage | word)\t\(.sha256 | word)\t\(.filename)"' "$MANIFEST" 2>/dev/null)
    say_absent

    REFUSED=$(jq '[.files[] | select(.error == "unsafe_filename")] | length' "$MANIFEST" 2>/dev/null || echo 0)
    if [ "${REFUSED:-0}" -gt 0 ]; then
      echo "⚠ $REFUSED attachment(s) were refused at download time for an unsafe filename." >&2
      jq -r '.files[] | select(.error == "unsafe_filename") | "   refused: \(.url)"' "$MANIFEST" >&2
      echo "   They are permanently unavailable — do NOT reference them in the closing comment." >&2
    fi

    if [ "$MISSING" -gt 0 ]; then
      echo "⚠ $MISSING attachment(s) missing — closing comment may have broken references." >&2
    fi
    if [ "$CHANGED" -gt 0 ]; then
      echo "⚠ $CHANGED attachment(s) changed since the manifest was written — a reference to them no longer shows what was read." >&2
    fi
    [ $((MISSING + CHANGED)) -eq 0 ] || exit 1

    if [ "$ABSENT" -gt 0 ]; then echo "✓ Attachments of #$NUMBER verified; $ABSENT that were never uploaded are not in this working tree and were not checked"
    else echo "✓ All attachments present for #$NUMBER"; fi
    ;;

  *)
    echo "Unknown command: $CMD" >&2
    echo "Usage: $0 {download|check|verify|register-local} <issue-number> [--repo owner/repo]" >&2
    exit 2
    ;;
esac
