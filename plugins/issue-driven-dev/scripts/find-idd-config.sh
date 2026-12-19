#!/usr/bin/env bash
# find-idd-config.sh — the IDD configuration in effect for a directory, and the repository it targets.
#
# The one implementation of mechanisms 4 and 5 of references/config-protocol.md (#830, rules of #636). Skills and
# scripts call it; none keeps its own walk.
#
# Usage:
#   find-idd-config.sh path [--cwd DIR]
#       the JSON configuration file in effect (settings such as pr_policy, candidates, auto_tag are read from it)
#   find-idd-config.sh repo [--configured] [--cwd DIR]
#       OWNER/REPO: the first github_repo, else the `origin` remote. --configured: without the origin.
#
# Where it looks. DIR defaults to the working directory; its real path counts (a symbolic link does not lead the walk
# elsewhere). In one directory: .claude/.idd/local.json, .claude/issue-driven-dev.local.json, then the front matter of
# .claude/issue-driven-dev.local.md (only `repo` reads that one).
#   - Inside a git repository: from DIR up to the top of that repository, and no further.
#   - Only when that repository holds no IDD configuration file at all, the nearest configuration above it is used in
#     exactly these two cases, and no third is inferred: it lies in a git repository whose `origin` names the same
#     repository (a second clone or a linked worktree under .claude/worktrees/); or this is a submodule, it lies in
#     the superproject, and it sets `"submodules": "off"` — then `repo` falls back to the superproject's origin, never
#     to the submodule's. A configuration of another repository, or of a plain directory above, is not used; `path`
#     says so on stderr.
#   - Outside any git repository: up to $HOME or /, whichever comes first.
#
# Exit 0: the answer is on stdout. 1: there is none. 2: a wrong call. 3: it cannot be told, and the caller stops: a
# guess would post to the wrong repository. That is exactly: there is a `.git` above DIR and git cannot read the
# repository; a configuration file that would be in effect cannot be read or is no JSON object; jq is missing. The URL of a remote is never printed.
set -uo pipefail

SCRIPT_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib"
usage() { echo "usage: find-idd-config.sh path [--cwd DIR] | repo [--configured] [--cwd DIR]${1:+ ($1)}" >&2; exit 2; }

stop() { echo "✗ find-idd-config: $1. Nothing was decided." >&2; exit 3; }

# present FILE -> 0 when a configuration file has that name; stops when it is there and cannot be read
present() {
  [ -e "$1" ] || [ -L "$1" ] || return 1
  [ -f "$1" ] && [ -r "$1" ] || stop "$1 is there and cannot be read"
}
# field FILE KEY -> sets FIELD to the text of the key ("" when it is absent); stops when the file is no JSON object
field() {
  command -v jq >/dev/null 2>&1 || stop "jq is needed to read $1 and was not found"
  FIELD=$(jq -er --arg k "$2" 'if type == "object" then (.[$k] // "" | tostring) else error("not an object") end' "$1" 2>/dev/null) \
    || stop "$1 is not a JSON object"
}
holds_one() { # dir -> 0 when a configuration file of any of the three names is there
  local n
  for n in .idd/local.json issue-driven-dev.local.json issue-driven-dev.local.md; do
    if [ -e "$1/.claude/$n" ] || [ -L "$1/.claude/$n" ]; then return 0; fi
  done
  return 1
}

WHAT="${1:-}"; [ $# -eq 0 ] || shift
CONFIGURED=""
case "$WHAT" in path|repo) ;; *) usage ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    --cwd) [ $# -ge 2 ] && [ -n "$2" ] || usage "--cwd needs a directory"
           cd -- "$2" 2>/dev/null || usage "cannot enter $2"; shift 2 ;;
    --configured) [ "$WHAT" = repo ] || usage "--configured belongs to repo"; CONFIGURED=1; shift ;;
    *) usage "unknown argument" ;;
  esac
done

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

config_repo() { # dir -> sets CFG_SEEN=1 when dir holds an IDD configuration file; sets CFG_REPO when one names it
  # Path precedence: new (.idd/local.json) > legacy json > legacy md frontmatter
  local cfg
  for cfg in "$1/.claude/.idd/local.json" "$1/.claude/issue-driven-dev.local.json"; do
    if present "$cfg"; then
      CFG_SEEN=1
      field "$cfg" github_repo
      if [ -n "$FIELD" ]; then CFG_REPO="$FIELD"; return 0; fi
    fi
  done
  cfg="$1/.claude/issue-driven-dev.local.md"
  if present "$cfg"; then
    CFG_SEEN=1
    CFG_REPO=$(parse_md_frontmatter "$cfg")
    [ -z "$CFG_REPO" ] || return 0
  fi
  return 1
}

submodules_off() { # dir -> 0 when a JSON configuration of dir sets submodules to off (the first file that names the key decides)
  local cfg
  for cfg in "$1/.claude/.idd/local.json" "$1/.claude/issue-driven-dev.local.json"; do
    present "$cfg" || continue
    field "$cfg" submodules
    [ -z "$FIELD" ] || { [ "$FIELD" = "off" ]; return; }
  done
  return 1
}

same_name() { [ "$(printf '%s' "$1" | tr 'A-Z' 'a-z')" = "$(printf '%s' "$2" | tr 'A-Z' 'a-z')" ]; }

try() { # dir -> 0 when this directory answers the question (CFG_REPO, or CFG_PATH)
  if [ "$WHAT" = repo ]; then config_repo "$1"; return; fi
  local cfg
  for cfg in "$1/.claude/.idd/local.json" "$1/.claude/issue-driven-dev.local.json"; do
    if present "$cfg"; then field "$cfg" github_repo; CFG_SEEN=1; CFG_PATH="$cfg"; return 0; fi
  done
  if present "$1/.claude/issue-driven-dev.local.md"; then
    CFG_SEEN=1
    echo "ℹ $1/.claude/issue-driven-dev.local.md is the legacy form: only its github_repo is read (find-idd-config.sh repo)" >&2
  fi
  return 1
}
answer() { if [ "$WHAT" = repo ]; then printf '%s\n' "$CFG_REPO"; else printf '%s\n' "$CFG_PATH"; fi; exit 0; }
same_repository() { # dir dir: both origins name one repository
  local a b
  a=$(origin_repo "$1" 2>/dev/null) && b=$(origin_repo "$2" 2>/dev/null) && same_name "$a" "$b"
}

CFG_SEEN=""; CFG_REPO=""; CFG_PATH=""; FIELD=""
here=$(pwd -P)
home=$(real_dir "$HOME")
if top=$(git rev-parse --show-toplevel 2>/dev/null); then
  top=$(real_dir "$top")
else
  # git says no. That is "in no repository" only when there is no .git above; otherwise the boundary is unknown.
  top=""; dir="$here"
  while :; do
    if [ -e "$dir/.git" ] || [ -L "$dir/.git" ]; then
      stop "$dir holds a .git and git cannot read the repository: $(git rev-parse --show-toplevel 2>&1 | head -1)"
    fi
    [ "$dir" != "/" ] || break
    dir=$(dirname "$dir")
  done
fi

if [ -z "$top" ]; then
  # In no git repository: the plain walk. There is no origin to fall back on.
  dir="$here"
  while :; do
    if try "$dir"; then answer; fi
    { [ "$dir" = "/" ] || [ "$dir" = "$home" ]; } && exit 1
    dir=$(dirname "$dir")
  done
fi

# 1. This repository, from the directory up to its top.
dir="$here"
while :; do
  if try "$dir"; then answer; fi
  { [ "$dir" = "$top" ] || [ "$dir" = "/" ]; } && break
  dir=$(dirname "$dir")
done

# 2. No configuration file in this repository at all: the nearest one above it, in the two cases of the header.
if [ -z "$CFG_SEEN" ] && [ "$top" != "/" ] && [ "$top" != "$home" ]; then
  dir=$(dirname "$top")
  while :; do
    if holds_one "$dir"; then   # the nearest one: read only when it concerns this repository, and nothing above it
      if same_repository "$top" "$dir"; then
        if try "$dir"; then answer; fi
      fi
      sup=$(git -C "$top" rev-parse --show-superproject-working-tree 2>/dev/null || true)
      if [ -n "$sup" ] && [ "$(real_dir "$sup")" = "$(real_dir "$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null || echo /nonexistent)")" ] \
         && submodules_off "$dir"; then
        try "$dir" || true
        if [ "$WHAT" = path ]; then
          echo "ℹ this is a submodule and the superproject's configuration sets submodules to off: $CFG_PATH is used" >&2
          answer
        fi
        own="that configuration"
        if [ -z "$CFG_REPO" ] && [ -z "$CONFIGURED" ]; then own="the superproject's origin remote"; CFG_REPO=$(origin_repo "$sup") || CFG_REPO=""; fi
        [ -n "$CFG_REPO" ] || { echo "ℹ this is a submodule and the superproject's configuration sets submodules to off, but neither that configuration nor the superproject's origin remote names a repository" >&2; exit 1; }
        echo "ℹ this is a submodule and the superproject's configuration sets submodules to off: target repo taken from $own: $CFG_REPO" >&2
        answer
      fi
      [ "$WHAT" != path ] || echo "ℹ the IDD configuration in $dir is not this repository's and is not used" >&2
      break
    fi
    { [ "$dir" = "/" ] || [ "$dir" = "$home" ]; } && break
    dir=$(dirname "$dir")
  done
fi
[ "$WHAT" = repo ] && [ -z "$CONFIGURED" ] || exit 1

# 3. The origin of this repository (mechanism 5).
CFG_REPO=$(origin_repo "$top") || exit 1
echo "ℹ no IDD configuration of this repository names github_repo; target repo taken from the origin remote: $CFG_REPO" >&2
answer
