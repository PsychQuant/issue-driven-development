#!/usr/bin/env bash
# find-idd-config.sh — the IDD configuration in effect for a directory, and the repository it targets.
#
# The one implementation of mechanisms 4 and 5 of references/config-protocol.md (#830, rules of #636). Skills and
# scripts call it; none keeps its own walk.
#
# Usage:
#   find-idd-config.sh path [--cwd DIR]
#       the JSON configuration file in effect (settings such as pr_policy, candidates, auto_tag are read from it)
#   find-idd-config.sh repo [--configured] [--source] [--cwd DIR]
#       OWNER/REPO: the first github_repo, else the `origin` remote. --configured: without the origin.
#       In a cloud session an origin at its git proxy (127.0.0.1 or localhost, .../OWNER/REPO) is a repository of
#       github.com, as for origin-repo.py (#960).
#       --source: in place of OWNER/REPO, print where it comes from: the path of the configuration file, or `origin` (#960).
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
# guess would post to the wrong repository. That is exactly: git cannot read a repository whose `.git` is there (or passes over it), or its
# remotes; a configuration file that would be in effect cannot be read, is not exactly one JSON object, or (the .md) is no UTF-8 or
# has a front matter that does not end; jq or python3 is missing or fails where it is needed. In this script a command
# that fails is never an empty answer: each call tells "there is none" from "it failed". The URL of a remote is never printed.
set -uo pipefail

SCRIPT_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib"
usage() { echo "usage: find-idd-config.sh path [--cwd DIR] | repo [--configured] [--source] [--cwd DIR]${1:+ ($1)}" >&2; exit 2; }

stop() { echo "✗ find-idd-config: $1. Nothing was decided." >&2; exit 3; }

# present FILE -> 0 when a configuration file has that name; stops when it is there and cannot be read
present() {
  local d="${1%/.claude/*}/.claude"
  for d in "$d" "$d/.idd"; do
    if [ -d "$d" ] && [ ! -x "$d" ]; then stop "$d is there and cannot be searched"; fi
  done
  [ -e "$1" ] || [ -L "$1" ] || return 1
  [ -f "$1" ] && [ -r "$1" ] || stop "$1 is there and cannot be read"
}
# field FILE KEY -> sets FIELD to the text of the key ("" when it is absent); stops when the file is no JSON object
field() {
  command -v jq >/dev/null 2>&1 || stop "jq is needed to read $1 and was not found"
  FIELD=$(jq -ers --arg k "$2" 'if length == 1 and (.[0] | type) == "object" then (.[0][$k] // "" | tostring) else error("not one object") end' "$1" 2>/dev/null) \
    || stop "$1 is not exactly one JSON object"
}
holds_one() { # dir -> 0 when a configuration file of any of the three names is there
  local n
  if [ -d "$1/.claude" ] && [ ! -x "$1/.claude" ]; then return 0; fi      # it cannot be told: whoever reads it stops
  if [ -d "$1/.claude/.idd" ] && [ ! -x "$1/.claude/.idd" ]; then return 0; fi
  for n in .idd/local.json issue-driven-dev.local.json issue-driven-dev.local.md; do
    if [ -e "$1/.claude/$n" ] || [ -L "$1/.claude/$n" ]; then return 0; fi
  done
  return 1
}

WHAT="${1:-}"; [ $# -eq 0 ] || shift
CONFIGURED=""; SOURCE=""
case "$WHAT" in path|repo) ;; *) usage ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    --cwd) [ $# -ge 2 ] && [ -n "$2" ] || usage "--cwd needs a directory"
           cd -- "$2" 2>/dev/null || usage "cannot enter $2"; shift 2 ;;
    --configured) [ "$WHAT" = repo ] || usage "--configured belongs to repo"; CONFIGURED=1; shift ;;
    --source) [ "$WHAT" = repo ] || usage "--source belongs to repo"; SOURCE=1; shift ;;
    *) usage "unknown argument" ;;
  esac
done

md_repo() { # file -> sets FIELD to the github_repo of the front matter, "" when there is no front matter or no such key
  FIELD=$(python3 -I - "$1" <<'PY'
import sys
try:
    with open(sys.argv[1], encoding="utf-8-sig") as f:
        lines = f.read().split("\n")
except (OSError, ValueError):
    sys.exit(5)
if lines[0] != "---":
    sys.exit(0)                      # no front matter: nothing is named
if "---" not in [line[:3] for line in lines[1:]]:
    sys.exit(5)                      # it begins and does not end
for line in lines[1:]:
    if line.startswith("---"):
        break
    key, colon, val = line.partition(":")
    if colon and key.strip() == "github_repo":
        print(val.strip().strip('"').strip("'"))
        break
PY
) || stop "$1 cannot be read (no python3, not UTF-8, or a front matter that does not end)"
}

origin_repo() { # dir [quiet] -> sets ORIGIN to the OWNER/REPO its origin names on the host gh asks; 1 when it names none
  local url names rc
  ORIGIN=""
  names=$(git -C "$1" remote 2>/dev/null) || stop "git cannot list the remotes of $1"
  case $'\n'"$names"$'\n' in *$'\n'origin$'\n'*) ;; *) return 1 ;; esac
  url=$(git -C "$1" remote get-url origin 2>/dev/null) || stop "git cannot read the origin remote of $1"
  ORIGIN=$(python3 -I - "$url" "$SCRIPT_LIB" "${2:-}" <<'PY'
import os, sys
sys.path.insert(0, sys.argv[2])
try:
    import gh_rest
    got = gh_rest.parse_origin_url(sys.argv[1])   # None: a local path, a URL with more path parts
    if not got:
        sys.exit(4)
    host, name, over_ssh = got
    if over_ssh:
        host = gh_rest._ssh_host(host)
    want = gh_rest._host(os.environ.get("GH_HOST") or "github.com")
except Exception as exc:
    print(type(exc).__name__, file=sys.stderr)   # not its text: it can hold the URL
    sys.exit(5)
if host.lower() != want.lower():
    # host and name only: the URL of a remote can hold a credential
    if not sys.argv[3]:
        print(f"ℹ the origin remote is on {host}, not on {want} (the host gh asks): it does not name the target repo", file=sys.stderr)
    sys.exit(4)
print(name)
PY
); rc=$?
  case "$rc" in 0) return 0 ;; 4) return 1 ;; *) stop "the origin remote of $1 could not be parsed (python3 is missing or failed)" ;; esac
}

real_dir() { # dir -> sets REAL to its real path
  REAL=$(cd -- "$1" 2>/dev/null && pwd -P) || stop "$1 cannot be entered"
}

ceiling() { # dir -> 0 when GIT_CEILING_DIRECTORIES names it: git looks neither in it nor above it
  local c rest="${GIT_CEILING_DIRECTORIES:-}:"
  while [ -n "$rest" ]; do
    c="${rest%%:*}"; rest="${rest#*:}"
    case "$c" in /*) ;; *) continue ;; esac
    if [ "${c%/}" = "${1%/}" ]; then return 0; fi
    if [ -d "$c" ]; then real_dir "$c"; if [ "$REAL" = "$1" ]; then return 0; fi; fi
  done
  return 1
}

repo_top() { # dir -> sets TOP to the top of the git repository dir is in, "" when it is in none
  local d
  if TOP=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null); then
    real_dir "$TOP"; TOP="$REAL"
    # git passes over a .git that is no repository (an interrupted clone) and names the repository around it.
    d="$1"
    while [ "$d" != "$TOP" ] && [ "$d" != "/" ]; do
      if [ -e "$d/.git" ] || [ -L "$d/.git" ]; then stop "$d holds a .git that git does not read; it names $TOP, the repository around it"; fi
      up "$d"; d="$UP"
    done
    return 0
  fi
  # git says no. That is "in no repository" only when there is no .git above; otherwise the boundary is unknown.
  TOP=""; d="$1"
  while :; do
    if [ -e "$d/.git" ] || [ -L "$d/.git" ]; then
      stop "$d holds a .git and git cannot read the repository: $(git -C "$1" rev-parse --show-toplevel 2>&1 | head -1)"
    fi
    [ "$d" != "/" ] || return 0
    up "$d"; d="$UP"
    if ceiling "$d"; then return 0; fi      # git was told not to look there: that is no failure
  done
}

config_repo() { # dir -> sets CFG_SEEN=1 when dir holds an IDD configuration file; sets CFG_REPO and CFG_FROM (the file) when one names it
  # Path precedence: new (.idd/local.json) > legacy json > legacy md frontmatter
  local cfg
  for cfg in "$1/.claude/.idd/local.json" "$1/.claude/issue-driven-dev.local.json"; do
    if present "$cfg"; then
      CFG_SEEN=1
      field "$cfg" github_repo
      if [ -n "$FIELD" ]; then CFG_REPO="$FIELD"; CFG_FROM="$cfg"; return 0; fi
    fi
  done
  cfg="$1/.claude/issue-driven-dev.local.md"
  if present "$cfg"; then
    CFG_SEEN=1
    md_repo "$cfg"
    if [ -n "$FIELD" ]; then CFG_REPO="$FIELD"; CFG_FROM="$cfg"; return 0; fi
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

same_name() { # letter case aside; no command that could fail and leave two empty strings
  local rc
  shopt -s nocasematch; [[ "$1" == "$2" ]]; rc=$?; shopt -u nocasematch
  return "$rc"
}
up() { UP="${1%/*}"; [ -n "$UP" ] || UP=/; }   # the directory above an absolute path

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
answer() { if [ -n "$SOURCE" ]; then printf '%s\n' "$CFG_FROM"; elif [ "$WHAT" = repo ]; then printf '%s\n' "$CFG_REPO"; else printf '%s\n' "$CFG_PATH"; fi; exit 0; }
same_repository() { # dir dir: both lie in a git repository and both origins name one repository
  local a
  repo_top "$2"; [ -n "$TOP" ] || return 1
  origin_repo "$1" quiet || return 1
  a="$ORIGIN"
  origin_repo "$2" quiet && same_name "$a" "$ORIGIN"
}
in_superproject() { # top dir: top is a submodule and dir lies in its superproject (SUP)
  SUP=$(git -C "$1" rev-parse --show-superproject-working-tree 2>/dev/null) || stop "git cannot tell whether $1 is a submodule"
  [ -n "$SUP" ] || return 1
  repo_top "$2"; real_dir "$SUP"
  [ "$REAL" = "$TOP" ]
}

CFG_SEEN=""; CFG_REPO=""; CFG_FROM=origin; CFG_PATH=""; FIELD=""
REAL=""; TOP=""; ORIGIN=""; SUP=""
real_dir .; here="$REAL"
home="${HOME:-/}"; [ ! -d "$home" ] || { real_dir "$home"; home="$REAL"; }
repo_top "$here"; top="$TOP"

if [ -z "$top" ]; then
  # In no git repository: the plain walk. There is no origin to fall back on.
  dir="$here"
  while :; do
    if try "$dir"; then answer; fi
    { [ "$dir" = "/" ] || [ "$dir" = "$home" ]; } && exit 1
    up "$dir"; dir="$UP"
  done
fi

# 1. This repository, from the directory up to its top.
dir="$here"
while :; do
  if try "$dir"; then answer; fi
  { [ "$dir" = "$top" ] || [ "$dir" = "/" ]; } && break
  up "$dir"; dir="$UP"
done

# 2. No configuration file in this repository at all: the nearest one above it, in the two cases of the header.
if [ -z "$CFG_SEEN" ] && [ "$top" != "/" ] && [ "$top" != "$home" ]; then
  up "$top"; dir="$UP"
  while :; do
    if holds_one "$dir"; then   # the nearest one: read only when it concerns this repository, and nothing above it
      if same_repository "$top" "$dir"; then
        if try "$dir"; then answer; fi
      fi
      if in_superproject "$top" "$dir" \
         && submodules_off "$dir"; then
        try "$dir" || true
        if [ "$WHAT" = path ]; then
          echo "ℹ this is a submodule and the superproject's configuration sets submodules to off: $CFG_PATH is used" >&2
          answer
        fi
        own="that configuration"
        if [ -z "$CFG_REPO" ] && [ -z "$CONFIGURED" ]; then own="the superproject's origin remote"; if origin_repo "$SUP"; then CFG_REPO="$ORIGIN"; fi; fi
        [ -n "$CFG_REPO" ] || { echo "ℹ this is a submodule and the superproject's configuration sets submodules to off, but neither that configuration nor the superproject's origin remote names a repository" >&2; exit 1; }
        echo "ℹ this is a submodule and the superproject's configuration sets submodules to off: target repo taken from $own: $CFG_REPO" >&2
        answer
      fi
      [ "$WHAT" != path ] || echo "ℹ the IDD configuration in $dir is not this repository's and is not used" >&2
      break
    fi
    { [ "$dir" = "/" ] || [ "$dir" = "$home" ]; } && break
    up "$dir"; dir="$UP"
  done
fi
[ "$WHAT" = repo ] && [ -z "$CONFIGURED" ] || exit 1

# 3. The origin of this repository (mechanism 5).
origin_repo "$top" || exit 1
CFG_REPO="$ORIGIN"
echo "ℹ no IDD configuration of this repository names github_repo; target repo taken from the origin remote: $CFG_REPO" >&2
answer
