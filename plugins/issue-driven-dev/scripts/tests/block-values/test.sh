#!/usr/bin/env bash
# Test: scripts/block-values.py — the shape check a self-contained bash block runs on its own values (#414).
#
# A block that carries its values as single-quoted literals (`NUMBER='<N>'`) is run in a new shell.
# When the placeholder was not filled in, or a value was dropped, the block has to stop there:
# an empty issue number once made a gate read an empty body and pass. This helper is that stop.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"
BV="$PLUGIN/scripts/block-values.py"

TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT
run() { OUT=$(python3 -I "$BV" "$@" 2>"$TMP/err"); RC=$?; ERR=$(cat "$TMP/err"); }
silent() { assert_eq "$1, nothing on stdout" "$2|" "$RC|$OUT"; }   # <what> <exit code>: only a list is printed

assert_file_exists "the helper exists" "$BV"

# spectra-scenario: skill-block-values / A placeholder that was not filled in / what the helper answers
echo "A. values that are filled in"
run issue=42 repo=octo-org/some.repo_1 dir="$TMP"
assert_exit "A1 an issue number, a repo and a directory → 0" 0 "$RC"
assert_eq "A2 … and nothing on stdout" "" "$OUT"
run repo=ada_octo/hello
assert_exit "A2a an owner with _ (GitHub Enterprise Managed Users: name_shortcode) → 0" 0 "$RC"
run issues='7 12  7 3'
assert_exit "A3 a list of issue numbers → 0" 0 "$RC"
assert_eq "A4 … printed one per line, in the order given, a repeat once" "7 12 3" "$(printf '%s\n' "$OUT" | tr '\n' ' ' | sed 's/ $//')"
run issues=5 repo=o/r
assert_eq "A5 a list of one" "5" "$OUT"

echo "B. a placeholder that was not filled in, and an empty value"
run issue='<N>' repo=o/r
silent "B1 issue still the placeholder → 1" 1
assert_grep "B2 … the message names the value and says it was not filled in" "issue" "$ERR"
assert_grep "B3 … " "not filled in" "$ERR"
run issue=42 repo='<OWNER/REPO>'
assert_exit "B4 repo still the placeholder → 1" 1 "$RC"
run issue= repo=o/r
silent "B5 an empty issue number → 1" 1
assert_grep "B6 … the message says it is empty" "empty" "$ERR"
run issue=42 repo=
assert_exit "B7 an empty repo → 1" 1 "$RC"
run issues=
assert_exit "B8 an empty list → 1 (a loop over it would run zero times)" 1 "$RC"
assert_eq "B9 … and prints no number" "" "$OUT"
run issues='   '
assert_exit "B10 a list of blanks → 1" 1 "$RC"
run issues='<N …>'
assert_exit "B11 a list still the placeholder → 1" 1 "$RC"
run dir=
assert_exit "B12 an empty directory → 1" 1 "$RC"
run issue=42 repo='<OWNER/REPO>' dir=
assert_eq "B13 every bad value gets its own line" "2" "$(printf '%s\n' "$ERR" | grep -cE 'block-values: (repo|dir) ')"

echo "C. values of the wrong shape"
for v in abc 4x '#42' -3 0 042 '4 2' '42;id' '$(id)'; do
  run issue="$v"; silent "C1 issue=$v → 1" 1
done
for v in norepo a/b/c /r o/ 'o/r x' 'o/..' 'o/.' '-o/r' '_o/r' 'o.o/r' 'o/r;id'; do
  run repo="$v"; silent "C2 repo=$v → 1" 1
done
run issues='7 x 9'
assert_exit "C3 one bad number in a list → 1" 1 "$RC"
assert_eq "C4 … and no number is printed (the loop must not run on part of the list)" "" "$OUT"
run dir=relative/path
silent "C5 a relative directory → 1" 1
run dir="$TMP/no-such-dir"
assert_exit "C6 a directory that is not there → 1" 1 "$RC"
printf 'x\n' > "$TMP/file"
run dir="$TMP/file"
assert_exit "C7 a file is not a directory → 1" 1 "$RC"
run issue="$(printf 'bad\033[31m%0300d' 0)"
refute_grep "C8 a control character of the value does not reach the terminal" "$(printf '\033')" "$ERR"
MAXLEN=$(awk '{ if (length($0) > m) m = length($0) } END { print m + 0 }' "$TMP/err")
assert_true "C9 a long value is cut in the message (longest line: $MAXLEN)" "[ $MAXLEN -gt 0 ] && [ $MAXLEN -lt 200 ]"

echo "C′. file"
printf 'a comment\n' > "$TMP/body.md"; : > "$TMP/empty.md"
run file="$TMP/body.md"; assert_exit "C10 a file with content → 0" 0 "$RC"
run file="$TMP/empty.md"; silent "C11 an empty file → 1 (a body that was never written)" 1
run file="$TMP/no-such-file"; assert_exit "C12 a file that is not there → 1" 1 "$RC"
run file="$TMP"; assert_exit "C13 a directory is not a file → 1" 1 "$RC"
run file=body.md; assert_exit "C14 a relative path → 1" 1 "$RC"
run file='<FILE>'; assert_exit "C15 file still the placeholder → 1" 1 "$RC"
# a block prints the paths it was given: one with a line break in it adds a line that the block did not write
NL="$TMP/$(printf 'a\nb')"; mkdir "$NL"; printf x > "$NL.md"
run dir="$NL"; silent "C15a a directory with a line break in its name → 1" 1; assert_grep "C15a … and says why" "control character" "$ERR"
run file="$NL.md"; silent "C15a a file with one → 1" 1

echo "C″. scrub"
for v in enforce warn light; do run scrub="$v"; silent "C16 scrub=$v → 0" 0; done
for v in '<SCRUB>' '' strict Warn 'warn light'; do run scrub="$v"; silent "C17 scrub=$v → 1" 1; done

echo "C‴. pr, sha, branch, axis, mode, yesno"
SHA=0123456789abcdef0123456789abcdef01234567
while read -r want arg; do
  run "$arg"; silent "C18 $arg → $want" "$want"
done <<ROWS
0 pr=7
1 pr=#7
1 pr=07
1 pr=
1 pr=<PR>
0 sha=$SHA
1 sha=${SHA%?}
1 sha=${SHA}0
1 sha=${SHA%?}g
1 sha=
1 sha=HEAD
0 axis=PR
0 axis=direct-commit
1 axis=pr
1 axis=
0 mode=attended
0 mode=unattended
1 mode=Attended
1 mode=
0 yesno=yes
0 yesno=no
1 yesno=y
1 yesno=
1 yesno=<yes_or_no>
0 branch=none
1 branch=
1 branch=<BRANCH>
ROWS
assert_eq "C19 a refused pull request is called one" "block-values: pr is not a pull request number (digits only, no #): #7" "$(python3 -I "$BV" pr='#7' 2>&1 | head -1)"
# the rules are those of git: every name is given to both
while IFS= read -r name; do
  git check-ref-format --branch "$name" >/dev/null 2>&1 && want=0 || want=1
  run branch="$name"; silent "C20 branch '$name': as git answers ($want)" "$want"
done <<'ROWS'
main
idd/414-silent-gates
feature/中文
a.b
v1.0
@a
a'b
a$b
HEAD
-x
.x
a/.x
a/
/a
a//b
a..b
a.
a.lock
a.lock/b
a b
a~1
a^
a:b
a?
a*
a[b
a\b
a@{b
ROWS
run branch=@; silent "C21 @ is how git writes HEAD, not a branch → 1" 1
run branch="$(printf 'a\tb')"; silent "C21 a control character in a branch name → 1" 1
run branch="$(printf 'a\177b')"; silent "C21 … DEL too" 1

echo "C⁗. one kind, more than one value"
run dir="$TMP" dir=/ file="$TMP/body.md" file="$TMP/file"; silent "C22 two directories and two files → 0" 0
run dir="$TMP" dir=; silent "C23 the second one empty → 1" 1
assert_eq "C24 … and the message says which" "block-values: dir (2nd) is empty" "$(printf '%s\n' "$ERR" | head -1)"
run dir='<CWD>' issue= dir="$TMP" dir=x
assert_eq "C25 each refused one by its place among its kind; a kind given once has none" "dir (1st)|issue is|dir (3rd)" \
  "$(printf '%s\n' "$ERR" | sed -n 's/^block-values: \(dir ([^)]*)\|issue is\).*/\1/p' | tr '\n' '|' | sed 's/|$//')"

echo "D. usage"
run; assert_exit "D1 no argument → 2" 2 "$RC"
run number=42; silent "D2 a kind that is not in the list → 2" 2
run 42; assert_exit "D3 an argument without = → 2" 2 "$RC"
run issues=1 issues=2; silent "D4 issues twice → 2 (the numbers of two lists could not be told apart)" 2
run issue=1 issues=2; assert_exit "D4a issue and issues are two kinds → 0" 0 "$RC"
run issues=1 issue=x; assert_eq "D5 a list is not printed when another value is bad" "" "$OUT"

echo "E. in a block, as the skills write it"
cat > "$TMP/block.sh" <<'BLOCK'
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'
python3 -I "$BV" issue="$NUMBER" repo="$GITHUB_REPO" || exit 1
echo "gate evaluated for #$NUMBER"
BLOCK
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || { echo "SKIP: $sh is not installed" >&2; continue; }
  OUT=$(BV="$BV" "$sh" "$TMP/block.sh" 2>&1); RC=$?
  assert_exit "E1 $sh: the block as written, nothing filled in → stops" 1 "$RC"
  refute_grep "E2 $sh: … before the gate line" "gate evaluated" "$OUT"
  sed -e "s|'<N>'|'42'|" -e "s|'<OWNER/REPO>'|'o/r'|" "$TMP/block.sh" > "$TMP/filled.sh"
  OUT=$(BV="$BV" "$sh" "$TMP/filled.sh" 2>&1); RC=$?
  assert_exit "E3 $sh: filled in → goes on" 0 "$RC"
  assert_grep "E4 $sh: … to the gate line" "gate evaluated for #42" "$OUT"
done

# PR #854 review: a value with a single quote in it ends the quotes early unless it is written as '\'' there
REF="$PLUGIN/references/self-contained-blocks.md"
assert_output_grep "F1 the reference says how a single quote in a value is written" "寫成 \`'\\''\`" "$REF"
mkdir -p "$TMP/it's"
printf '%s\n' "D='$TMP/it'\\''s'" 'python3 -I "$1" dir="$D" && printf "%s" "$D"' > "$TMP/q.sh"
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || continue
  OUT=$("$sh" "$TMP/q.sh" "$BV" 2>&1); RC=$?
  assert_exit "F2 $sh: a directory with a quote, written as the reference says → accepted" 0 "$RC"
  assert_eq "F3 $sh: … and the value is that directory" "$TMP/it's" "$OUT"
done

print_summary "block-values"
