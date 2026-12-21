#!/usr/bin/env bash
# test.sh — scripts/target-place.py (#363, #364, #429): what IDD may leave behind when the issue is in a
# repository other than the one of the current directory, or in one the user cannot write to.
#
#   relation  same | fork | cross-a | cross-b   the current directory against the repository of the issue
#   remember  write | skip                      may Step 0.5.F of idd-issue store the target in this directory
#   access    write | third-party               may IDD's own notes go into the issue (unreadable → third-party)
#   name      a --repo value as OWNER/REPO, or a usage error
#   record    the local record of a third-party issue, below the home folder
#
# `gh` is a stub that answers `api repos/<name>` from a file; HOME is a temporary folder, so the real
# home folder is never written.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
HELPER="$PLUGIN/scripts/target-place.py"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup
TMP="$(git_fixture_mktemp)" || exit 1

assert_file_exists "the helper is there" "$HELPER"

mkdir -p "$TMP/bin" "$TMP/api" "$TMP/home"
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
[ "${1:-}" = api ] || { echo "unexpected gh call: $*" >&2; exit 1; }
f="$STUB_API/$(printf '%s' "${2:-}" | tr '/' '_').json"
[ -f "$f" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
cat "$f"
STUB
chmod +x "$TMP/bin/gh"
export GH_LOG="$TMP/gh.log" STUB_API="$TMP/api" IDD_GH_BIN="$TMP/bin/gh"
: > "$GH_LOG"

api() { printf '%s\n' "$2" > "$TMP/api/$(printf '%s' "$1" | tr '/' '_').json"; }
api repos/mine/own     '{"full_name":"mine/own","permissions":{"admin":true,"push":true,"pull":true}}'
api repos/org/shared   '{"full_name":"org/shared","permissions":{"admin":false,"maintain":false,"push":true,"pull":true}}'
api repos/them/up      '{"full_name":"them/up","permissions":{"admin":false,"push":false,"triage":false,"pull":true}}'
api repos/them/triage  '{"full_name":"them/triage","permissions":{"push":false,"triage":true,"pull":true}}'
api repos/them/noperm  '{"full_name":"them/noperm"}'
api repos/mine/fork    '{"full_name":"mine/fork","fork":true,"parent":{"full_name":"Them/Up"},"permissions":{"push":true}}'
api repos/mine/other   '{"full_name":"mine/other","fork":false,"permissions":{"push":true}}'

run() { local d="$1"; shift; (cd "$d" && HOME="$TMP/home" python3 -I "$HELPER" "$@"); }

clone() { # dir origin-url|none
  git_fixture_init "$1"; git -C "$1" commit -q --allow-empty -m x
  [ "$2" = none ] || git -C "$1" remote add origin "$2"; }
PLAIN="$TMP/plain"; mkdir -p "$PLAIN"
clone "$TMP/c-same" "https://github.com/them/up.git"
clone "$TMP/c-ssh" "git@github.com:Them/Up"
clone "$TMP/c-fork" "https://github.com/mine/fork"
clone "$TMP/c-other" "https://github.com/mine/other"
clone "$TMP/c-noorigin" none
clone "$TMP/c-local" "$TMP/somewhere/bare.git"
clone "$TMP/c-unknown" "https://github.com/gone/away"
mkdir -p "$TMP/c-same/sub/dir"

echo "── relation ──"
# spec-example: third-party-target / the relation of the current directory to the repository of the issue
assert_eq "not in a git work tree: cross-a"              "cross-a" "$(run "$PLAIN" relation --repo them/up)"
assert_eq "origin is the repository: same"               "same"    "$(run "$TMP/c-same" relation --repo them/up)"
assert_eq "a folder below the top: same"                 "same"    "$(run "$TMP/c-same/sub/dir" relation --repo them/up)"
assert_eq "letter case and ssh spelling aside: same"     "same"    "$(run "$TMP/c-ssh" relation --repo them/up)"
assert_eq "origin is a fork of the repository: fork"     "fork"    "$(run "$TMP/c-fork" relation --repo them/up)"
assert_eq "origin is another repository: cross-b"        "cross-b" "$(run "$TMP/c-other" relation --repo them/up)"
assert_eq "no origin: cross-b"                           "cross-b" "$(run "$TMP/c-noorigin" relation --repo them/up)"
assert_eq "origin is a local path: cross-b"              "cross-b" "$(run "$TMP/c-local" relation --repo them/up)"
assert_eq "origin cannot be read on GitHub: cross-b"     "cross-b" "$(run "$TMP/c-unknown" relation --repo them/up 2> /dev/null)"
assert_eq "--cwd names the directory"                    "same"    "$(run "$PLAIN" relation --repo them/up --cwd "$TMP/c-same")"
run "$PLAIN" relation --repo 'not a repo' > "$TMP/out" 2> "$TMP/err"
assert_exit "a repository that is not OWNER/REPO: exit 2" 2 "$?"
assert_eq "and nothing on stdout" "" "$(cat "$TMP/out")"
run "$PLAIN" relation > "$TMP/out" 2> "$TMP/err"; assert_exit "no --repo: exit 2" 2 "$?"
run "$PLAIN" > "$TMP/out" 2> "$TMP/err"; assert_exit "no subcommand: exit 2" 2 "$?"

echo "── remember ──"
# spec-example: third-party-target / when the target is stored in the current directory
rem() { local d="$1" r="$2"; shift 2; run "$d" remember --repo "$r" "$@" 2> "$TMP/err"; }
assert_eq "clone of the target: write"                         "write" "$(rem "$TMP/c-same" them/up)"
assert_eq "fork of the target: write"                          "write" "$(rem "$TMP/c-fork" them/up)"
assert_eq "not a git work tree: skip"                          "skip"  "$(rem "$PLAIN" them/up)"
assert_grep "and the line says the target is not remembered"   "此次 target 不會被記住" "$(cat "$TMP/err")"
assert_eq "an unrelated repository: skip"                      "skip"  "$(rem "$TMP/c-other" them/up)"
assert_grep "with the same line"                               "此次 target 不會被記住" "$(cat "$TMP/err")"
assert_eq "third-party clone, own tracking repository: write"  "write" "$(rem "$TMP/c-same" mine/own --tracking)"
assert_eq "the tracking cell needs a git work tree: skip"      "skip"  "$(rem "$PLAIN" mine/own --tracking)"
rem "$TMP/c-same" them/up > /dev/null
assert_eq "write prints no line on stderr" "" "$(cat "$TMP/err")"

echo "── access ──"
# spec-example: third-party-target / who has write access
assert_eq "admin: write"                         "write"       "$(run "$PLAIN" access --repo mine/own)"
assert_eq "push without admin: write"            "write"       "$(run "$PLAIN" access --repo org/shared)"
assert_eq "read only: third-party"               "third-party" "$(run "$PLAIN" access --repo them/up)"
assert_eq "triage: third-party"                  "third-party" "$(run "$PLAIN" access --repo them/triage)"
assert_eq "no permissions in the answer: third-party" "third-party" "$(run "$PLAIN" access --repo them/noperm)"
assert_eq "the repository cannot be read: third-party" "third-party" "$(run "$PLAIN" access --repo gone/away 2> "$TMP/err")"
assert_grep "and stderr says it could not be read" "gone/away" "$(cat "$TMP/err")"
assert_eq "a repository URL is read"             "write"       "$(run "$PLAIN" access --repo https://github.com/mine/own)"
IDD_GH_BIN="$TMP/no-such-gh" run "$PLAIN" access --repo mine/own > "$TMP/out" 2> "$TMP/err"
assert_exit "gh cannot be started: exit 0" 0 "$?"
assert_eq "and the answer is third-party" "third-party" "$(cat "$TMP/out")"
run "$PLAIN" access --repo 'a b' > "$TMP/out" 2> "$TMP/err"; assert_exit "a bad repository: exit 2" 2 "$?"
assert_eq "and nothing on stdout" "" "$(cat "$TMP/out")"
: > "$GH_LOG"; run "$PLAIN" access --repo them/up > /dev/null
assert_eq "access reads through REST and nothing else" "api repos/them/up" "$(cat "$GH_LOG")"

echo "── name ──"
assert_eq "OWNER/REPO is printed as given" "Them/Up" "$(run "$PLAIN" name --repo Them/Up)"
assert_eq "a URL becomes HOST/OWNER/REPO" "github.com/them/up" "$(run "$PLAIN" name --repo https://github.com/them/up.git)"
assert_eq "a host is kept" "ghe.example.com/them/up" "$(run "$PLAIN" name --repo ghe.example.com/them/up)"
for bad in "them" "a/b/c/d" "--status" "o/r;x" ""; do
  run "$PLAIN" name --repo "$bad" > "$TMP/out" 2> "$TMP/err"
  assert_exit "not a repository ('$bad'): exit 2" 2 "$?"
  assert_eq "and nothing on stdout ('$bad')" "" "$(cat "$TMP/out")"
done
: > "$GH_LOG"; run "$PLAIN" name --repo them/up > /dev/null
assert_eq "name asks nothing of GitHub" "" "$(cat "$GH_LOG")"

echo "── record ──"
# spec-example: third-party-target / the local record
REC="$TMP/home/.claude/.idd/them/up/4199"
OUT=$(printf '## Current Status\n\n**Phase**: diagnosed\n' | run "$PLAIN" record --repo Them/Up --number 4199 --name current-status.md)
assert_exit "record: exit 0" 0 "$?"
assert_eq "it prints the file it wrote" "$REC/current-status.md" "$OUT"
assert_eq "the file holds what was given" "## Current Status

**Phase**: diagnosed" "$(cat "$REC/current-status.md" 2> /dev/null)"
printf 'second\n' | run "$TMP/c-other" record --repo them/up --number 4199 --name current-status.md > /dev/null
assert_eq "a second record replaces the first" "second" "$(cat "$REC/current-status.md" 2> /dev/null)"
printf 'audit\n' | run "$PLAIN" record --repo them/up --number 4199 --name linked-context-siblings.md > /dev/null
assert_eq "the other record of the same issue is next to it" "audit" "$(cat "$REC/linked-context-siblings.md" 2> /dev/null)"
assert_true "nothing is written in the current directory" '[ -z "$(ls -A "$PLAIN")" ]'
assert_true "nor in the unrelated clone" '[ ! -e "$TMP/c-other/.claude" ]'
for bad in "../x.md" "notes.md" "current-status.md/.." ""; do
  printf 'x\n' | run "$PLAIN" record --repo them/up --number 4199 --name "$bad" > "$TMP/out" 2> "$TMP/err"
  assert_exit "a name outside the closed list ('$bad'): exit 2" 2 "$?"
done
for bad in 0 042 4a "" -1; do
  printf 'x\n' | run "$PLAIN" record --repo them/up --number "$bad" --name current-status.md > "$TMP/out" 2> "$TMP/err"
  assert_exit "a number that is not an issue number ('$bad'): exit 2" 2 "$?"
done
printf '' | run "$PLAIN" record --repo them/up --number 7 --name current-status.md > "$TMP/out" 2> "$TMP/err"
assert_exit "an empty record is refused: exit 1" 1 "$?"
assert_true "and no file is made for it" '[ ! -e "$TMP/home/.claude/.idd/them/up/7/current-status.md" ]'
mkdir -p "$TMP/home2/.claude/.idd/them" "$TMP/elsewhere"; ln -s "$TMP/elsewhere" "$TMP/home2/.claude/.idd/them/up"
(cd "$PLAIN" && printf 'x\n' | HOME="$TMP/home2" python3 -I "$HELPER" record --repo them/up --number 5 --name current-status.md > "$TMP/out" 2> "$TMP/err")
assert_exit "a symbolic link on the way out of the record folder: exit 1" 1 "$?"
assert_true "and nothing is written through it" '[ -z "$(ls -A "$TMP/elsewhere")" ]'
# the record folder itself as a link (to a git work tree, say): refused before anything is made below it
mkdir -p "$TMP/home3/.claude" "$TMP/elsewhere3"; ln -s "$TMP/elsewhere3" "$TMP/home3/.claude/.idd"
(cd "$PLAIN" && printf 'x\n' | HOME="$TMP/home3" python3 -I "$HELPER" record --repo them/up --number 5 --name current-status.md > "$TMP/out" 2> "$TMP/err")
assert_exit "~/.claude/.idd itself is a symbolic link: exit 1" 1 "$?"
assert_true "and nothing is written through it" '[ -z "$(ls -A "$TMP/elsewhere3")" ]'
assert_true "the real home folder was not used" '[ "$(cd "$TMP/home" && pwd -P)" != "$(cd ~ && pwd -P)" ]'

print_summary "target-place"
