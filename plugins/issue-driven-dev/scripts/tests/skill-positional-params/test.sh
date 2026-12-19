#!/usr/bin/env bash
# Test: no SKILL.md contains a `$` directly followed by a digit (#362).
#
# WHY THIS EXISTS
#
# When Claude Code loads a skill that was invoked with arguments, it replaces
# `$0`, `$1`, … in the skill's text with those arguments (`$N` is shorthand for
# `$ARGUMENTS[N]`, 0-based). That includes the bash positional parameters and
# awk fields inside the skill's code blocks. With `/idd-verify #41 --cwd … `
# plus an "UNATTENDED MODE — …" line, the model was shown
#
#   gh api "repos/$GITHUB_REPO/issues/MODE/comments"     (was issues/$1/comments)
#   UNATTENDED ~ re { f = 1; print; next }               (was $0 ~ re)
#
# The source file was right; the text the model reads was not.
#
# The skills now write `${1}` for a shell positional parameter and `$(0)` for an
# awk field. Both mean exactly the same to bash/zsh and awk, and neither has a
# digit directly after the `$`, so the loader leaves them alone. The documented
# escape (`\$1`) is NOT used on purpose: several suites cut code out of the
# SKILL.md source and run it, and in the source `"\$1"` is a literal `$1`.
#
# This suite fails on any new `$<digit>` in a SKILL.md, and proves the two
# replacement forms behave like the ones they replaced.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# `$` + digit, not preceded by a backslash, in any SKILL.md under $1.
# Prints file:line:text, repo-relative.
# A scan that could not run (no such directory, no SKILL.md, a file it cannot read) prints a line that says so:
# grep's read errors and a failed cd used to read as "no hit" (#784).
placeholders() { # skills-dir
  local out rc
  [ -d "$1" ] || { echo "the scan could not read the SKILL.md files under $1 (no such directory)"; return; }
  # cd fails with 1, the status grep gives for "no match": it ends the subshell with 3 of its own
  if out=$(cd "$1" 2>/dev/null || exit 3; grep -nE '(^|[^\\])\$[0-9]' -- */SKILL.md 2>/dev/null); then rc=0; else rc=$?; fi
  [ "$rc" -ne 3 ] || { echo "the scan could not read the SKILL.md files under $1 (cannot enter it)"; return; }
  [ "$rc" -le 1 ] || { echo "the scan could not read the SKILL.md files under $1 (exit $rc)"; return; }
  [ -z "$out" ] || printf '%s\n' "$out"
}

echo "A. the skills"
COUNT=$(ls "$PLUGIN"/skills/*/SKILL.md 2>/dev/null | wc -l | tr -d ' ')
assert_true "there are SKILL.md files to scan ($COUNT)" test "$COUNT" -ge 10
HITS=$(placeholders "$PLUGIN/skills")
if [ -n "$HITS" ]; then
  echo "  a \$<digit> in a SKILL.md is replaced with the skill's arguments at load time." >&2
  echo "  write \${1} for a shell positional parameter and \$(0) for an awk field:" >&2
  printf '%s\n' "$HITS" | cut -c1-160 | sed 's/^/    /' >&2
fi
assert_eq "no SKILL.md has a \$ directly followed by a digit" "" "$HITS"

echo "B. the scan sees what it exists to stop"
mkdir -p "$TMP/skills/a" "$TMP/skills/b" "$TMP/skills/c"
printf '%s\n' 'f() { local raw="$1"; }' > "$TMP/skills/a/SKILL.md"
printf '%s\n' "awk '\$0 ~ re { print \$2 }'" > "$TMP/skills/b/SKILL.md"
printf '%s\n' 'f() { local raw="${1}"; }' "awk '\$(0) ~ re { print \$(2) }'" 'costs \$1.00 in prose' 'kill -s TERM $$' '"${10:-}" "$#" "$@" "$?"' > "$TMP/skills/c/SKILL.md"
CTRL=$(placeholders "$TMP/skills")
assert_grep "a bare shell positional parameter is reported" 'a/SKILL.md:1:' "$CTRL"
assert_grep "a bare awk field is reported" 'b/SKILL.md:1:' "$CTRL"
refute_grep "the braced / parenthesised / escaped forms and \$\$ \$# \$@ \$? are not" 'c/SKILL.md' "$CTRL"
# #784: a scan that cannot read is reported, never an empty answer
assert_grep "a directory with no SKILL.md cannot be scanned and says so" "could not read" "$(placeholders "$TMP")"
assert_grep "a directory that is not there cannot be scanned and says so" "could not read" "$(placeholders "$TMP/no-such-dir")"
mkdir -p "$TMP/unreadable/d"; printf 'x\n' > "$TMP/unreadable/d/SKILL.md"; chmod 000 "$TMP/unreadable/d/SKILL.md"
if [ -r "$TMP/unreadable/d/SKILL.md" ]; then
  echo "SKIP the unreadable-file check: this user can read a file with mode 000"
else
  assert_grep "a SKILL.md the scan cannot read is reported" "could not read" "$(placeholders "$TMP/unreadable")"
fi
chmod 600 "$TMP/unreadable/d/SKILL.md"
mkdir -p "$TMP/closed/d"; printf 'f() { x="$1"; }\n' > "$TMP/closed/d/SKILL.md"; chmod 000 "$TMP/closed"
if ( cd "$TMP/closed" ) 2>/dev/null; then
  echo "SKIP the unenterable-directory check: this user can enter a directory with mode 000"
else
  assert_grep "a directory that exists but cannot be entered is reported, not read as no hit" "cannot enter" "$(placeholders "$TMP/closed")"
fi
chmod 700 "$TMP/closed"

echo "C. the replacement forms mean the same"
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || { echo "SKIP: $sh is not installed" >&2; continue; }
  OUT=$("$sh" -c 'f() { local a="${1}"; printf "%s|%s" "$a" "${2}"; }; f "one two" three')
  assert_eq "$sh: \${1} and \${2} are the positional parameters" "one two|three" "$OUT"
  OUT=$("$sh" -c 'set -- x; arg=${1}; shift; printf "%s/%s" "$arg" "$#"')
  assert_eq "$sh: arg=\${1}; shift" "x/0" "$OUT"
done
OUT=$(printf '%s\n' '--- #12 ---' 'body line' | awk '/^--- #[0-9]+ ---$/ { iss = $(2); sub(/^#/, "", iss); next } { print iss ":" $(0) }')
assert_eq "awk: \$(2) and \$(0) are the fields" "12:body line" "$OUT"
OUT=$(printf '%s\n' '| t | s | q | open |' | awk -F'|' '{print $(5)}')
assert_eq "awk -F'|': \$(5) is the fifth field" " open " "$OUT"
OUT=$(printf '%s\n' '===abc123===' | awk '{ print substr($(0), 4, length($(0))-6) }')
assert_eq "awk: substr(\$(0), …) and length(\$(0))" "abc123" "$OUT"

# `${X:+--flag "$X"}` is ONE word in zsh, "--flag value": zsh does not split an expansion, and the Bash tool runs the
# user's shell (#503). The skills write `${X:+--flag} ${X:+"$X"}`, which both shells read as two words or none.
F_ROOT="$(cd "$HERE/../../.." && pwd)"
if GLUED=$(grep -rnE '\$\{[A-Za-z_]+:?\+-{1,2}[A-Za-z-]+ [^}]*\}' "$F_ROOT/skills" "$F_ROOT/references" "$F_ROOT/rules" --include='*.md'); then GRC=0; else GRC=$?; fi
assert_eq "the scan for a flag glued to its value ran (grep exit 1: none found)" 1 "$GRC"
assert_eq "no skill, reference or rule glues an optional flag to its value" "" "$GLUED"
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || continue
  assert_eq "$sh: the form the skills use gives two words, and none when the variable is empty" "<--f><a b><end>" \
    "$("$sh" -c 'X="a b"; Y=""; printf "<%s>" ${X:+--f} ${X:+"$X"} ${Y:+--g} ${Y:+"$Y"} end')"
done
# `for x in $LIST` is one round in zsh, whatever LIST holds: zsh does not split a plain variable into words, and the
# Bash tool runs the user's shell (#489). A command substitution is split by both.
P_ROOT="$(cd "$HERE/../../.." && pwd)"
if LOOPS=$(grep -rnE 'for [A-Za-z_]+ in \$[A-Za-z_]+[[:space:]]*(;|$)' "$P_ROOT/skills" "$P_ROOT/references" "$P_ROOT/rules" --include='*.md'); then LRC=0; else LRC=$?; fi
assert_eq "the scan for unsplit loops ran (grep exit 1: none found)" 1 "$LRC"
assert_eq "no skill, reference or rule loops over a plain \$variable" "" "$LOOPS"
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || continue
  assert_eq "$sh: the form the skills use goes round once for each word" "<31><47>" \
    "$("$sh" -c 'L="31 47"; for i in $(printf "%s" "$L"); do printf "<%s>" "$i"; done')"
done
print_summary
