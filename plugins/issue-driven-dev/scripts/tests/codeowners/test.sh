#!/usr/bin/env bash
# codeowners suite (#982) — scripts/lib/codeowners.py, asked through `close-stage.py pr-check`: does the CODEOWNERS file of
# the default branch name somebody else for a path that the run changed? gh is close-stage/fake-gh.py; git is real.

set -u
unset CLAUDE_CODE_REMOTE   # what a run on a person's own machine does
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1
mkdir -p "$WORK/tmp"; export TMPDIR="$WORK/tmp"; cd "$WORK" || exit 1
CS="$HERE/../../close-stage.py"
export IDD_CLOSE_STAGE_TEST=1 IDD_GH="$HERE/../close-stage/fake-gh.py"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
COUNT=0

repo() { # path content → C: a clone on idd/7-x whose origin has `content` at `path` on main (no file when path is -)
  COUNT=$((COUNT + 1)); S="$WORK/$COUNT"; C="$S/clone"; mkdir -p "$S/gh" "$S/o"; export FAKE_GH_DIR="$S/gh"; echo me > "$S/gh/login"
  git_fixture_init "$S/o/r.git" -b main --bare; git_fixture_init "$C" -b main
  git -C "$C" remote add origin "$S/o/r.git"; echo base > "$C/f.txt"; mkdir -p "$C/old"; seq 1 30 > "$C/old/name.txt"
  [ "$1" = - ] || put "$1" "$2"
  git -C "$C" add -A; git -C "$C" commit -q -m base; git -C "$C" push -q origin main; git -C "$C" checkout -q -b idd/7-x
}
put() { mkdir -p "$(dirname "$C/$1")"; printf "$2" > "$C/$1"; }
change() { # path… → one commit that changes them
  local p; for p in "$@"; do put "$p" "$COUNT\n"; done; git -C "$C" add -A; git -C "$C" commit -q -m "work (#7)"
}
check() { # [folder below the clone] → STATUS, REASON
  printf 'work (#7)' > "$S/title"; printf 'Refs #7' > "$S/body"
  python3 "$CS" pr-check --cwd "$C${1:+/$1}" --default main --title-file "$S/title" --body-file "$S/body" > "$S/out" 2> "$S/err"
  STATUS=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["status"])' "$S/out")
  REASON=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("reason", ""))' "$S/out")
}

echo "codeowners: which change asks"
# spec-example: idd-pr-hitl-modes / which changed path asks for the sake of CODEOWNERS
# what | the file (printf) | the changed path | the answer
while IFS='|' read -r what file path want; do
  repo .github/CODEOWNERS "$file"; change "$path"; check
  assert_eq "$what" "$want" "$STATUS"
done <<'ROWS'
a path no rule names|/docs/ @alice\n|src/a.py|open
a path below an owned folder|/docs/ @alice\n|docs/deep/a.md|ask
everything has an owner|* @alice\n|f.txt|ask
an owner who is a team|*.py @org/core\n|src/a.py|ask
an owner who is an e-mail address|*.py a@example.test\n|src/a.py|ask
only the account of the run|*.py @me\n|src/a.py|open
only the account of the run, in other letter case|*.py @ME\n|src/a.py|open
the account of the run and another|*.py @me @alice\n|src/a.py|ask
a rule without an owner|*.py\n|src/a.py|open
an owner only in a remark|*.py # was @alice\n|src/a.py|open
a later rule without an owner takes it back (it still asks)|*.py @alice\n/src/\n|src/a.py|ask
a later rule gives it to the account of the run (it still asks)|* @alice\n/src/ @me\n|src/a.py|ask
letter case counts|/Docs/ @alice\n|docs/a.md|open
** in the middle|/a/**/z.txt @alice\n|a/b/c/z.txt|ask
a path that begins like git's own marks|* @alice\n|:(top)x|ask
lines that end in CR LF|/docs/ @alice\r\n|docs/a.md|ask
a byte order mark|\357\273\277/docs/ @alice\n|docs/a.md|ask
! in a rule with an owner|!/docs/ @alice\n|src/a.py|ask
[ ] in a rule with an owner|/[ab]/ @alice\n|src/a.py|ask
a backslash in a rule with an owner|/my\\ docs/ @alice\n|src/a.py|ask
/ alone with an owner|/ @alice\n|src/a.py|ask
a backslash before a blank and a hash, in a rule with an owner|/docs/C\\ #/ @alice\n|src/a.py|ask
a line that ends in CR alone, behind a remark|# a\r/docs/ @alice\n|docs/a.md|ask
a line separator in a remark|# a\342\200\250/docs/ @alice\n|docs/a.md|ask
a wide blank in a remark|# a\343\200\200b\n/docs/ @alice\n|src/a.py|open
? and a changed path with a letter outside ASCII|/docs/?.md @alice\n|docs/é.md|ask
? and a changed path in ASCII|/docs/?.md @alice\n|docs/ab.md|open
a byte that is no UTF-8|/d\377/ @alice\n|src/a.py|ask
ROWS

repo docs/CODEOWNERS '/src/ @alice\n'; put CODEOWNERS '/docs/ @alice\n'; git -C "$C" add -A; git -C "$C" commit -q -m o; git -C "$C" push -q origin HEAD:main
change src/a.py; check
assert_eq "two files: the one at the top counts, not the one in docs/" open "$STATUS"
repo .github/CODEOWNERS '/docs/ @alice\n'; change .github/CODEOWNERS; put docs/a.md x; git -C "$C" add -A; git -C "$C" commit -q -m "more (#7)"; check
assert_eq "the branch rewrites the file: the one of the default branch counts" ask "$STATUS"
repo .github/CODEOWNERS '/old/ @alice\n'; mkdir "$C/new"; git -C "$C" mv old/name.txt new/name.txt; git -C "$C" commit -q -m "move (#7)"; check
assert_eq "a file moved out of an owned folder counts under its old name" ask "$STATUS"
repo .github/CODEOWNERS '* @alice\n'; git -C "$C" commit -q --allow-empty -m "nothing (#7)"; check
assert_eq "no path is changed: nobody is asked" open "$STATUS"
repo .github/CODEOWNERS '/docs/ @alice\n'; git -C "$C" checkout -q main; change docs/a.md; git -C "$C" push -q origin main; git -C "$C" checkout -q idd/7-x; change src/a.py; check
assert_eq "what the default branch changed meanwhile is not the run's" open "$STATUS"

repo .github/CODEOWNERS '/docs/ @alice\n'; change docs/a.md src/a.py; check src
assert_eq "--cwd below the top: the file and the paths are those of the whole repository" ask "$STATUS"
for rule in /vendor/lib/ /vendor/lib '/vendor/**'; do
  repo .github/CODEOWNERS "$rule @alice\n"; git -C "$C" update-index --add --cacheinfo "160000,$(git -C "$C" rev-parse HEAD),vendor/lib"; git -C "$C" commit -q -m "bump (#7)"; check
  assert_eq "a submodule is changed, and $rule has an owner" ask "$STATUS"
  assert_grep "… and the reason names it as it is in the repository" "owner for vendor/lib: " "$REASON"
done

echo "codeowners: the reason"
repo .github/CODEOWNERS '* @alice\n'; change 'p/0@alice/1' p/2 p/3 p/4; check
assert_grep "the reason names the file" "the default branch has .github/CODEOWNERS" "$REASON"
assert_grep "the reason names three paths and counts the rest" "/1, p/2, p/3 and 1 more" "$REASON"
refute_grep "the reason holds no @ (it can be posted on GitHub)" "@" "$REASON"

echo "codeowners: before a push (a run that names its issue)"
# spec-example: idd-pr-hitl-modes / a push to an open pull request
before() { python3 "$CS" pr-check --cwd "$C" --repo o/r --before-push idd/7-x "$@" > "$S/out" 2> "$S/err"; RC=$?; REASON=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("reason", ""))' "$S/out"); }
OPEN='[{"url":"https://github.com/o/r/pull/12","isCrossRepository":false,"baseRefName":"main","author":{"login":"me"}}]'
repo .github/CODEOWNERS '/src/ @alice\n'; change src/a.py; before; assert_exit "a path with an owner, no pull request open: pushed" 0 "$RC"
printf '%s' "$OPEN" > "$S/gh/prs.json"; before; assert_exit "a path with an owner, the pull request open: not pushed" 3 "$RC"
assert_grep "… and the reason names it" "PR #12 is open, and a push to it may ask an owner for a review" "$REASON"
repo .github/CODEOWNERS '/docs/ @alice\n'; change src/a.py; printf '%s' "$OPEN" > "$S/gh/prs.json"; before; assert_exit "no path with an owner, the pull request open: pushed" 0 "$RC"
printf '%s' "$OPEN" > "$S/gh/prs.json"; git -C "$C" remote set-url origin "$S/gone.git"; before; assert_exit "the file cannot be read, the pull request open: not pushed" 3 "$RC"
before --person-agreed yes; assert_exit "… and a person agreed: a read that failed still holds it back" 3 "$RC"
repo .github/CODEOWNERS '/src/ @alice\n'; change src/a.py; printf '%s' "$OPEN" > "$S/gh/prs.json"; before --person-agreed yes; assert_exit "a path with an owner, the pull request open, a person agreed: pushed" 0 "$RC"
before --person-agreed no; assert_exit "--person-agreed takes yes alone" 64 "$RC"
repo - ''; change src/a.py; printf '%s' "$OPEN" | sed 's/"main"/"release"/' > "$S/gh/prs.json"; before; assert_exit "the pull request goes into another branch: not pushed" 3 "$RC"
assert_grep "… and the reason says so" "PR #12 is open and does not go into the default branch" "$REASON"
before --person-agreed yes; assert_exit "… and a person agreed: pushed" 0 "$RC"
# the text of the open pull request is refreshed after that push: the same word answers the owners there, and nothing else
repo .github/CODEOWNERS '/src/ @alice\n'; change src/a.py; printf 'work (#7)' > "$S/title"; printf 'Refs #7' > "$S/body"
prc() { python3 "$CS" pr-check --cwd "$C" --default main --title-file "$S/title" --body-file "$S/body" --person-agreed yes > /dev/null 2>&1; }
prc; assert_exit "pr-check, a person agreed, a path with an owner: open" 0 "$?"
repo .github/CODEOWNERS '!x @alice\n'; change src/a.py; printf 'work (#7)' > "$S/title"; printf 'Refs #7' > "$S/body"; prc; assert_exit "pr-check, a person agreed, a file that cannot be judged: open" 0 "$?"
printf 'Refs #7, thanks @bob' > "$S/body"; prc; assert_exit "pr-check, a person agreed, the text mentions an account: ask" 3 "$?"
python3 "$CS" pr-check --cwd "$C" --repo o/r > /dev/null 2>&1; assert_exit "--repo without --before-push: a usage error" 64 "$?"
SKILL="$HERE/../../../skills/idd-all/SKILL.md"
assert_true "idd-all asks before its own push, and stops when told to" '[ "$(grep -n -- "--before-push" "$SKILL" | head -1 | cut -d: -f1)" -lt "$(grep -n "git -C \"\$CWD\" push --no-follow-tags" "$SKILL" | head -1 | cut -d: -f1)" ]'

assert_eq "… and both checks of that step take the person's word" 2 "$(grep -c -- '+--person-agreed} ${PRC_' "$SKILL")"

echo "codeowners: which reason a person's agreement answers"
owner_reason() { python3 -I -c 'import sys; sys.dont_write_bytecode = True; sys.path.insert(0, sys.argv[1]); import codeowners; print(codeowners.for_an_owner(sys.argv[2]))' "$HERE/../../lib" "$1"; }
assert_eq "an owner of a changed path" True "$(owner_reason "the default branch has .github/CODEOWNERS with an owner for a.py: opening the pull request would request a review from a person")"
assert_eq "the reason a run of 7.2.0 stored" True "$(owner_reason "the default branch has .github/CODEOWNERS: opening the pull request would request a review from a person")"
assert_eq "a file that cannot be judged" False "$(owner_reason "the default branch has CODEOWNERS, and it is not UTF-8: whether opening the pull request would request a review from a person is not known")"

echo "codeowners: what cannot be read asks, and says which step"
unread() { assert_eq "$1: ask" ask "$STATUS"; assert_grep "$1: the reason says so" "$2" "$REASON"; }
fake_git() { # the git command that fails
  printf '#!/bin/sh\nfor a in "$@"; do [ "$a" != %s ] || { echo "fake: refused" >&2; exit 128; }; done\nexec git "$@"\n' "$1" > "$S/git"; chmod +x "$S/git"
  IDD_GIT="$S/git" check
}
ready() { repo .github/CODEOWNERS '/docs/ @alice\n'; change src/a.py; }
ready; fake_git fetch; unread "the fetch fails" "could not fetch"
ready; fake_git ls-tree; unread "the default branch cannot be listed" "could not list"
ready; fake_git merge-base; unread "no common commit" "where the branch left"
ready; fake_git diff-tree; unread "the changed paths cannot be read" "could not read the changed paths"
ready; fake_git cat-file; unread "the file cannot be read" "could not read .github/CODEOWNERS"
ready; fake_git check-ignore; unread "the rules cannot be compared" "could not compare"
ready; : > "$S/gh/login"; check; unread "the account of the run is not known" "the account running this session"
repo .github/CODEOWNERS '/docs/ @alice\n'; python3 -c 'open(__import__("sys").argv[1], "w").write("# x\n" * 800000)' "$C/.github/CODEOWNERS"
git -C "$C" commit -q -am big; git -C "$C" push -q origin HEAD:main; change src/a.py; check; unread "a file over 3 MB" "larger than 3 MB"
repo - ''; mkdir "$C/.github"; ln -s ../f.txt "$C/.github/CODEOWNERS"; git -C "$C" add -A; git -C "$C" commit -q -m l; git -C "$C" push -q origin HEAD:main; change src/a.py; check
unread "a symbolic link in its place" "is not a file"

print_summary "codeowners"
exit $?
