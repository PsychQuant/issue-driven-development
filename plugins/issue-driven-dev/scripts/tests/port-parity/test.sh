#!/usr/bin/env bash
# Test: scripts/port-parity.sh finds every kind of difference and does not pass what it did not compare (#896).
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS="$(cd "$HERE/../.." && pwd)"
. "$SCRIPTS/lib/assert-helpers.sh"

T=$(mktemp -d "${TMPDIR:-/tmp}/port-parity-test-XXXXXX") || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$T"' EXIT
umask 022

compare() { # <old> <new> [<cases>]
  OUT=$("$BASH" "$SCRIPTS/port-parity.sh" --old "$1" --new "$2" --cases "${3:-$T/cases}" 2>&1); RC=$?
}
program() { # <name> — a program from stdin; prints its command
  cat > "$T/$1.sh"
  printf 'bash %q' "$T/$1.sh"
}

mkdir -p "$T/cases/one case/files/sub" "$T/cases/two"
printf 'first\n\ntwo words' > "$T/cases/one case/args"
printf 'the input\r\nno last line feed' > "$T/cases/one case/stdin"
printf 'kept\n' > "$T/cases/one case/files/sub/a file"
ln -s 'sub/a file' "$T/cases/one case/files/link"
: > "$T/cases/two/args"

OLD=$(program old <<'EOF'
printf '[%s]' "$@"; echo; cat; pwd; ls
echo "a warning" >&2
echo changed >> made
exit 3
EOF
)
other() { # <text to replace> <its replacement> — the old program with this change; prints its command
  local text before
  text=$(cat "$T/old.sh") before="${text%%"$1"*}"
  [ "$before" != "$text" ] || echo "FATAL: nothing to replace: $1" >&2
  printf '%s%s%s\n' "$before" "$2" "${text#*"$1"}" | program new
}
cases_named() { printf '%s\n' "$OUT" | grep -E '^(one case|two): ' | tr '\n' '|'; }

echo "── what the comparison finds"
# spec-example: port-parity / what the comparison finds
named() { # <name> <kind> — this kind only, for both cases
  assert_exit "$1: exit 1" 1 "$RC"
  assert_eq "$1: both cases are named with this kind and no other" "one case: $2|two: $2|" "$(cases_named)"
  assert_grep "$1: the count" "2 cases, 2 differ" "$OUT"
}
compare "$OLD" "$(other "a warning" "a warning")"
assert_exit "the same: exit 0" 0 "$RC"
assert_eq "the same: nothing is named" "2 cases, 0 differ" "$OUT"
compare "$OLD" "$(other 'echo; cat' 'echo; echo more; cat')"; named "another line" stdout
assert_grep "another line: it is shown" "> more" "$OUT"
compare "$OLD" "$(other "a warning" "a Warning")"; named "another warning" stderr
compare "$OLD" "$(other "exit 3" "exit 4")"; named "another code" "exit code"
compare "$OLD" "$(other "exit 3" "chmod 600 made; exit 3")"; named "another mode" files
assert_grep "another mode: the file and both modes are shown" "./made: old -rw-r--r--, new -rw-------" "$OUT"
mkdir "$T/none"; compare "$OLD" "$OLD" "$T/none"
assert_exit "no case: exit 2" 2 "$RC"
assert_grep "no case: it says so" "there are no cases" "$OUT"

echo "── the files that are left"
left() { # <name> <what the new program does in place of writing `made`> <what is said>
  compare "$OLD" "$(other "echo changed >> made" "$2")"
  assert_exit "$1: exit 1" 1 "$RC"
  assert_eq "$1: only the files differ" "one case: files|two: files|" "$(cases_named)"
  assert_grep "$1: it is named" "$3" "$OUT"
}
left "other bytes" "echo Changed >> made" "./made: other bytes"
left "a file more" "echo changed >> made; : > .more" "only the new one leaves ./.more"
left "a file less" ":" "only the old one leaves ./made"
left "a folder in place of a file" "mkdir made" "./made: old -rw-r--r--, new drwxr-xr-x"
left "an empty folder more" "echo changed >> made; mkdir empty" "only the new one leaves ./empty"
left "a name with a line feed" "echo changed >> made; : > \$'x\\ny'" "only the new one leaves ./x"
compare "$OLD" "$(other "exit 3" "[ ! -L link ] || ln -sf /elsewhere link; exit 3")"
assert_eq "a link that points elsewhere: only the case with a link" "one case: files|" "$(cases_named)"

echo "── files that cannot be read as they are left"
same() { # <name> — and nothing of this test's stays in the folder for temporary files
  assert_exit "$1: exit 0" 0 "$RC"
  assert_eq "$1: nothing is named" "2 cases, 0 differ" "$OUT"
}
export TMPDIR="$T/tmp"; mkdir "$TMPDIR"
closed="mkdir -p d/e; echo changed > d/e/f; chmod 000 d/e/f d/e d; : > made"
compare "$(other "echo changed >> made" "$closed")" "$(other "echo changed >> made" "$closed")"; same "the same in closed folders"
one=$(printf '%s\n' "$closed; exit 3" | program closed)
two=$(printf '%s\n' "${closed/echo changed/echo Changed}; exit 3" | program closed-other)
compare "$one" "$two"
assert_exit "other bytes in a closed folder: exit 1" 1 "$RC"
assert_grep "other bytes in a closed folder: the file is named" "./d/e/f: other bytes" "$OUT"
two=$(printf '%s\n' "${closed/chmod/: > d/e/more; chmod}; exit 3" | program closed-more)
compare "$one" "$two"
assert_exit "a file more in a closed folder: exit 1" 1 "$RC"
assert_grep "a file more in a closed folder: it is named" "only the new one leaves ./d/e/more" "$OUT"
two=$(printf '%s\n' "$closed; chmod 100 d; exit 3" | program closed-mode)
compare "$one" "$two"
assert_exit "another mode of a closed folder: exit 1" 1 "$RC"
assert_grep "another mode of a closed folder: both modes are shown" "./d: old d---------, new d--x------" "$OUT"
one=$(printf 'echo x > f; chmod 000 f\n' | program archive)
compare "$one" "$one"; same "the same file of mode 0000"
two=$(printf 'echo x > f; chmod 000 .\n' | program root)
compare "$two" "$two"; same "a closed working folder"
# A `chmod` that fails stands for a file of another user.
mkdir "$T/no-chmod"; printf '#!/bin/sh\nexit 1\n' > "$T/no-chmod/chmod"; chmod 755 "$T/no-chmod/chmod"
one=$(printf 'echo x > f; /bin/chmod 000 f\n' | program archive-2)
OUT=$(PATH="$T/no-chmod:$PATH" "$BASH" "$SCRIPTS/port-parity.sh" --old "$one" --new "$one" --cases "$T/cases" 2>&1); RC=$?
assert_exit "a file that stays unreadable: exit 2" 2 "$RC"
assert_grep "a file that stays unreadable: it is named" "cannot be made readable: ./f" "$OUT"
# The same for a `find` that could not read everything, and a `cmp` that could not read a file that was left.
mkdir "$T/bad-find" "$T/bad-cmp"
printf '#!/bin/sh\n"%s" "$@"\nexit 1\n' "$(type -P find)" > "$T/bad-find/find"
printf '#!/bin/sh\ncase "$*" in */files/*) exit 2 ;; esac\nexec "%s" "$@"\n' "$(type -P cmp)" > "$T/bad-cmp/cmp"
chmod 755 "$T/bad-find/find" "$T/bad-cmp/cmp"
one=$(printf 'echo x > f\n' | program plain)
for tool in find cmp; do
  OUT=$(PATH="$T/bad-$tool:$PATH" "$BASH" "$SCRIPTS/port-parity.sh" --old "$one" --new "$one" --cases "$T/cases" 2>&1); RC=$?
  assert_exit "$tool cannot read what was left: exit 2" 2 "$RC"
  assert_grep "$tool cannot read what was left: the message says so" "cannot be read" "$OUT"
done
assert_eq "no temporary folder stays" "" "$(ls -A "$TMPDIR")"

echo "── each run starts anew"
compare "$OLD" "$OLD"
assert_exit "the second command does not see what the first one left" 0 "$RC"
assert_eq "the files of the case are unchanged" "kept" "$(cat "$T/cases/one case/files/sub/a file")"
refute "nothing was made in the case" test -e "$T/cases/one case/files/made"
(cd "$T/cases" && "$BASH" "$SCRIPTS/port-parity.sh" --old "$OLD" --new "$OLD" --cases .) > "$T/out" 2>&1
assert_exit "a relative folder of cases" 0 $?
mkdir -p "$T/elsewhere/cases/two"
(cd "$T" && CDPATH="$T/elsewhere" "$BASH" "$SCRIPTS/port-parity.sh" --old "$OLD" --new "$OLD" --cases cases) > "$T/out" 2>&1
assert_eq "a CDPATH does not lead to other cases" "2 cases, 0 differ" "$(cat "$T/out")"

echo "── what reaches the program"
SEEN=$(program seen <<'EOF'
{ printf '%s|' "$#" "$@"; cat; } > "$SEEN_FILE.$#"
EOF
)
SEEN_FILE="$T/seen"; export SEEN_FILE
compare "$SEEN" "$SEEN"
printf '3|first||two words|the input\r\nno last line feed' > "$T/want"
assert_true "arguments and stdin, byte for byte" 'cmp -s "$T/want" "$T/seen.3"'
assert_eq "no arguments and no stdin" "0|" "$(cat "$T/seen.0")"

echo "── it could not compare"
refused() { # <name> <text of the message>
  assert_exit "$1: exit 2" 2 "$RC"
  assert_grep "$1: it says why" "$2" "$OUT"
}
compare "$OLD" "$T/no-such-program"; refused "a command that is not there" "cannot be started (exit 127)"
: > "$T/plain"; compare "$T/plain" "$OLD"; refused "a command that is not executable" "cannot be started (exit 126)"
compare "$OLD" "$OLD" "$T/nowhere"; refused "no folder" "there is no folder"
mkdir -p "$T/c1/x"; compare "$OLD" "$OLD" "$T/c1"; refused "a case without args" "has no file args"
mkdir -p "$T/c2/x"; : > "$T/c2/x/args"; : > "$T/c2/x/input"
compare "$OLD" "$OLD" "$T/c2"; refused "a name nobody reads" "unknown name: input"
mkdir -p "$T/c3"; : > "$T/c3/args"; compare "$OLD" "$OLD" "$T/c3"; refused "a file where a case belongs" "is not a folder"
for options in "" "--old true --new true" "--old true --new true --cases" "--old true --new true --cases $T/cases --more 1"; do
  # shellcheck disable=SC2086
  OUT=$("$BASH" "$SCRIPTS/port-parity.sh" $options 2>&1); RC=$?
  assert_exit "options [${options/"$T"/}]: exit 2" 2 "$RC"
done

print_summary "port-parity"
