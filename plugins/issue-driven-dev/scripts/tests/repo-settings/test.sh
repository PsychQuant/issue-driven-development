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

git -C "$WORK/w" rm -q --cached "$F"; rm "$WORK/w/$F"; ln -s no-such-file "$WORK/w/$F"
git -C "$WORK/w" add "$F"; git -C "$WORK/w" commit -q -m link; git -C "$WORK/w" push -q origin trunk
show; assert_exit "a symbolic link: not readable" 1 "$RC"; assert_output_grep "a symbolic link: said" "not a regular file" "$WORK/out"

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
python3 "$RS" set auto_merge maybe --cwd "$C" > /dev/null 2>&1; assert_exit "set: another value is a wrong call" 64 "$?"

print_summary "repo-settings"
