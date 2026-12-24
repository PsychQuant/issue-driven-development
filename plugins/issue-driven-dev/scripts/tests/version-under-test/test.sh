#!/usr/bin/env bash
# Test: lib/version-under-test.sh — which version of a program that moved to Swift a suite runs (#744). A stand-in
# executable says how it was called, so the suite needs no Swift.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
T="$(mktemp -d)" || exit 1; trap 'rm -rf "$T"' EXIT
unset IDD_TEST_BIN
. "$PLUGIN/scripts/lib/version-under-test.sh"

# spec-example: port-parity / the version a suite runs
echo "── without IDD_TEST_BIN"
mkdir "$T/python"
assert_eq "it is the plugin itself" "0 $PLUGIN" "$(root=$(plugin_under_test "$PLUGIN" "$T/python"); echo "$? $root")"
assert_eq "nothing is written" "" "$(ls -A "$T/python")"

echo "── with it"
mkdir "$T/swift dir" "$T/bin dir"
cat > "$T/bin dir/idd" <<'BIN'
#!/bin/sh
if [ "$1" = version ]; then echo 9.9.9; exit 0; fi
printf '[%s]' "$@"; cat; echo to stderr >&2; exit 7
BIN
python3 -c 'import os, sys; os.chmod(sys.argv[1], 0o755)' "$T/bin dir/idd"
ROOT=$(IDD_TEST_BIN="$T/bin dir/idd" plugin_under_test "$PLUGIN" "$T/swift dir" 2>"$T/said"); RC=$?
assert_exit "there is a stand-in for the plugin" 0 "$RC"
assert_eq "its version is said on stderr, for the log" 9.9.9 "$(cat "$T/said")"
OUT=$(printf 'the stdin' | python3 "$ROOT/scripts/spec-change.py" declared --file 'a b' '' 2>"$T/err"); RC=$?
assert_eq "the program is the subcommand of the executable" "7 [spec-change][declared][--file][a b][]the stdin" "$RC $OUT"
assert_eq "its stderr is that of the executable" "to stderr" "$(cat "$T/err")"
assert_true "a skill is that of the plugin" '[ "$ROOT/skills/idd-implement/SKILL.md" -ef "$PLUGIN/skills/idd-implement/SKILL.md" ]'
assert_true "another script is that of the plugin" '[ "$ROOT/scripts/close-stage.py" -ef "$PLUGIN/scripts/close-stage.py" ]'
assert_true "the program of the plugin is unchanged" 'grep -q "def cmd_declared" "$PLUGIN/scripts/spec-change.py"'

echo "── a value that is no executable stops the suite"
for bad in idd "$T/none" "$T/err"; do
  mkdir -p "$T/bad"
  OUT=$(IDD_TEST_BIN="$bad" plugin_under_test "$PLUGIN" "$T/bad" 2>/dev/null); RC=$?
  assert_eq "[${bad##*/}]" "1 []" "$RC [$OUT]"
done

print_summary version-under-test
