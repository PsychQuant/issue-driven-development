#!/usr/bin/env bash
# repo-settings suite (#460): what scripts/repo-settings.py reads from origin's default branch, and what it writes.
# What the close stage and a rest run do with the answer is in the close-stage and rest-queue suites.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
RS="$HERE/../../repo-settings.py"; F=.claude/.idd/repo.json
git_fixture_init "$WORK/o.git" -b trunk --bare
git_fixture_init "$WORK/c" -b trunk; C="$WORK/c"
git -C "$C" remote add origin "$WORK/o.git"
git -C "$C" commit -q --allow-empty -m base; git -C "$C" push -q origin trunk
show() { python3 "$RS" show --cwd "$C" "$@" > "$WORK/out" 2>&1; RC=$?; }
put() { # text → the file on origin's default branch, with nothing of it in the clone
  rm -rf "$WORK/w"; git clone -q "$WORK/o.git" "$WORK/w"; mkdir -p "$WORK/w/.claude/.idd"
  rm -f "$WORK/w/$F"   # it may be a link there: never write through it
  printf '%s' "$1" > "$WORK/w/$F"; git -C "$WORK/w" add "$F"; git -C "$WORK/w" commit -q -m s; git -C "$WORK/w" push -q origin trunk
}

# spec-example: idd-pr-hitl-modes / what the file on the default branch means for a merge
show; assert_exit "no file: a run may merge" 0 "$RC"
assert_output_grep "no file: the line says so, with the branch origin names" "there is no $F on origin/trunk" "$WORK/out"
assert_eq "one line is printed" "1" "$(grep -c . "$WORK/out")"
row() { # text exit what-the-line-says
  put "$1"; show; assert_exit "$1: exit" "$2" "$RC"; assert_output_grep "$1: the line" "$3" "$WORK/out"
}
row '{"auto_merge": false}' 3 "auto_merge is false"
row '{"auto_merge": true}' 0 "auto_merge is true"
row '{}' 0 "does not set auto_merge"
row '{"auto_merge": "false"}' 1 "is not true or false"
row '{"auto_merge": 0}' 1 "is not true or false"
row '{"auto_merge": null}' 1 "is not true or false"
row '{"auto-merge": false}' 1 "is not a field this version of IDD knows"
row '{"auto_merge": false, "auto_merge": true}' 1 "is given twice"
row '[false]' 1 "not a JSON object"
row '{"auto_merge": false' 1 "not valid JSON"
row '' 1 "not valid JSON"

# spec-example: local-ci-gate / what the field platforms may hold (#919)
row '{"platforms": ["linux", "macos"]}' 0 "→ Platforms: a run merges a commit only after it passed on linux and macos"
row '{"platforms": ["linux", {"name": "macos", "check": "swift-macos"}]}' 0 "passed on linux and macos"
row '{"auto_merge": false, "platforms": ["windows"]}' 3 "auto_merge is false"
row '{"platforms": []}' 1 "platforms is not a list with at least one platform"
row '{"platforms": "macos"}' 1 "platforms is not a list"
row '{"platforms": ["mac"]}' 1 "none of linux, macos, windows"
row '{"platforms": [["macos"]]}' 1 "none of linux, macos, windows"
row '{"platforms": ["macos", {"name": "macos", "check": "x"}]}' 1 "names a platform twice"
row '{"platforms": [{"name": "macos"}]}' 1 "has an entry that is not"
row '{"platforms": [{"name": "macos", "check": "a`b"}]}' 1 "has an entry that is not"
assert_eq "the name of this platform" "linux macos windows windows freebsd14" "$(python3 -B -c '
import sys; sys.path.insert(0, sys.argv[1]); from platformname import here
print(*map(here, ("linux", "darwin", "win32", "cygwin", "freebsd14")))' "$HERE/../../lib")"

git -C "$WORK/w" rm -q --cached "$F"; rm "$WORK/w/$F"; ln -s no-such-file "$WORK/w/$F"
git -C "$WORK/w" add "$F"; git -C "$WORK/w" commit -q -m link; git -C "$WORK/w" push -q origin trunk
show; assert_exit "a symbolic link: not readable" 1 "$RC"; assert_output_grep "a symbolic link: said" "not a regular file" "$WORK/out"

# a parent that is no folder in the commit: the file cannot be there as the repository meant it, so nobody can tell
parent() { # path kind → that parent on origin as a symbolic link or a submodule
  rm -rf "$WORK/w"; git clone -q "$WORK/o.git" "$WORK/w"; git -C "$WORK/w" rm -rq --ignore-unmatch .claude; rm -rf "$WORK/w/.claude"
  mkdir -p "$(dirname "$WORK/w/$1")"
  case "$2" in
    link) mkdir -p "$WORK/w/other/.idd"; printf '{"auto_merge": false}' > "$WORK/w/other/repo.json"; ln -s "$([ "$1" = .claude ] && echo other || echo ../other)" "$WORK/w/$1"; git -C "$WORK/w" add . ;;
    submodule) git -C "$WORK/w" update-index --add --cacheinfo "160000,$(git -C "$WORK/w" rev-parse HEAD),$1" ;;
  esac
  git -C "$WORK/w" commit -q -m "$2"; git -C "$WORK/w" push -q origin trunk; show
}
for at in .claude .claude/.idd; do for kind in link submodule; do
  parent "$at" "$kind"; assert_exit "$at is a $kind: not readable" 1 "$RC"; assert_output_grep "$at is a $kind: said" "$at is not a folder there" "$WORK/out"
done; done
git -C "$WORK/w" rm -rq --cached .claude; git -C "$WORK/w" commit -q -m none; git -C "$WORK/w" push -q origin trunk
show; assert_exit "no .claude there: a run may merge" 0 "$RC"

put '{"auto_merge": false}'
mkdir -p "$C/.claude/.idd" "$C/sub"; printf '{"auto_merge": true}' > "$C/$F"; git -C "$C" checkout -q -b idd/1-x; git -C "$C" add "$F"; git -C "$C" commit -q -m own
show; assert_exit "the file of the branch and of the working tree does not count" 3 "$RC"
python3 "$RS" show --cwd "$C/sub" > "$WORK/out" 2>&1; assert_exit "asked from a folder below the top: the same file" 3 "$?"
git -C "$C" remote set-url origin "https://user:secret@127.0.0.1:1/o/r.git"
show --default trunk; assert_exit "origin cannot be fetched: what an earlier fetch brought is not used" 1 "$RC"
assert_output_grep "origin cannot be fetched: said" "cannot be read" "$WORK/out"
refute_output_grep "origin cannot be fetched: the line has no credentials" "secret" "$WORK/out"
show; assert_exit "the default branch cannot be read" 1 "$RC"

# ── set ──
git_fixture_init "$WORK/n.git" -b main --bare
git_fixture_init "$WORK/n" -b main; C="$WORK/n"; git -C "$C" remote add origin "$WORK/n.git"
printf '.claude/\n' > "$C/.gitignore"; git -C "$C" add .gitignore; git -C "$C" commit -q -m base; git -C "$C" push -q origin main
python3 "$RS" set auto_merge false --cwd "$C" > "$WORK/out" 2>&1; assert_exit "set: written" 0 "$?"
assert_output_grep "set: says that git ignores the path, and what to do" "git add -f $F" "$WORK/out"
show; assert_exit "set: the file counts only on origin" 0 "$RC"
assert_output_grep "set: and the line of a run says so" "the one in this working tree does not count" "$WORK/out"
git -C "$C" add -f "$F"; git -C "$C" commit -q -m setting; git -C "$C" push -q origin main
show; assert_exit "a path that is ignored and tracked: read" 3 "$RC"
python3 "$RS" set auto_merge true --cwd "$C" > "$WORK/out" 2>&1
refute_output_grep "set: a tracked file needs no -f" "add -f" "$WORK/out"
printf '{"auto_merge": tru' > "$C/$F"; python3 "$RS" set auto_merge false --cwd "$C" > "$WORK/out" 2>&1
assert_exit "set: a file that cannot be used is not replaced" 1 "$?"
assert_eq "set: and it is as it was" '{"auto_merge": tru' "$(cat "$C/$F")"
rm -rf "$C/.claude"; mkdir "$WORK/else"; ln -s "$WORK/else" "$C/.claude"
python3 "$RS" set auto_merge false --cwd "$C" > "$WORK/out" 2>&1; assert_exit "set: a symbolic link on the way is refused" 1 "$?"
assert_eq "set: nothing was written behind it" "" "$(ls -A "$WORK/else")"
# set where git add could not take the file: a submodule on the way, or a repository of its own there
rm "$C/.claude"; git_fixture_init "$C/.claude" -b main
python3 "$RS" set auto_merge false --cwd "$C" > "$WORK/out" 2>&1; assert_exit "set: a repository of its own on the way is refused" 1 "$?"
assert_output_grep "set: a repository of its own on the way: said" ".claude is a repository of its own" "$WORK/out"
assert_eq "set: and nothing was written into it" ".git" "$(ls -A "$C/.claude")"
rm -rf "$C/.claude"; git -C "$C" rm -rq --cached .claude; git -C "$C" update-index --add --cacheinfo "160000,$(git -C "$C" rev-parse HEAD),.claude"
mkdir "$C/.claude"; python3 "$RS" set auto_merge false --cwd "$C" > "$WORK/out" 2>&1; assert_exit "set: a submodule that is not checked out is refused" 1 "$?"
assert_output_grep "set: a submodule that is not checked out: said" ".claude is a submodule" "$WORK/out"
python3 "$RS" set auto_merge maybe --cwd "$C" > /dev/null 2>&1; assert_exit "set: another value is a wrong call" 64 "$?"

print_summary "repo-settings"
