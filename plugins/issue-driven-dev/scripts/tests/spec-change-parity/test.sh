#!/usr/bin/env bash
# Test: the two versions of spec-change answer the same (#744) — scripts/port-parity.sh over the cases of make-cases.py,
# which run every subcommand: stdout, stderr, the exit code and the files that are left.
#
# Without IDD_TEST_BIN there is no Swift version to compare. The Python version is then compared with itself, which
# shows that the cases can be compared at all: none depends on the time or on the folder it runs in.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
. "$PLUGIN/scripts/lib/version-under-test.sh"
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1
RUN_ROOT="$(plugin_under_test "$PLUGIN" "$WORK")" || exit 1

echo "spec-change-parity: the cases"
git_fixture_init "$WORK/empty" -b main
require "the cases can be made" python3 "$HERE/make-cases.py" "$WORK/cases" "$WORK/empty"
COMMANDS=$(grep -o '"[a-z-]*": cmd_' "$PLUGIN/scripts/spec-change.py" | cut -d'"' -f2)
assert_eq "the subcommands were found" 14 "$(printf '%s\n' "$COMMANDS" | grep -c .)"
FIRST=$(for args in "$WORK"/cases/*/args; do head -n 1 "$args"; done)
for command in $COMMANDS; do
  require "a case runs $command" grep -qx "$command" <<< "$FIRST"
done

echo "spec-change-parity: both versions"
# The programs on PATH are those of the case, then the few that every machine has. .git/index holds times, so what is
# staged is written out in its place.
cat > "$WORK/run" <<'RUN'
#!/usr/bin/env bash
export PATH="$PWD/bin:$TOOLS" GIT_AUTHOR_DATE=2026-01-02T00:00:00Z GIT_COMMITTER_DATE=2026-01-02T00:00:00Z
"$PYTHON" "$@"
code=$?
if [ -e .git ]; then git ls-files --stage > staged && rm .git/index; fi
exit "$code"
RUN
chmod +x "$WORK/run"
mkdir "$WORK/tools"
for tool in git sh cat mkdir rm; do ln -s "$(type -P "$tool")" "$WORK/tools/$tool"; done
PYTHON="$(python3 -c 'import sys; print(sys.executable)')"
export TOOLS="$WORK/tools" PYTHON
# spec-example: port-parity / spec-change in both versions
OUT=$("$BASH" "$PLUGIN/scripts/port-parity.sh" --cases "$WORK/cases" \
  --old "'$WORK/run' '$PLUGIN/scripts/spec-change.py'" --new "'$WORK/run' '$RUN_ROOT/scripts/spec-change.py'" 2>&1)
assert_exit "every case is the same" 0 $?
printf '%s\n' "$OUT" | tail -n 40

# Where the Python version ends with a traceback, the Swift version says its last line; so the cases above have none.
# spec-example: swift-executable / an error that no part of the program expects
echo "spec-change-parity: an error nobody catches"
mkdir "$WORK/gh"
printf '#!/bin/sh\nprintf "\\377"\n' > "$WORK/gh/gh"; chmod +x "$WORK/gh/gh"
printf '[{"author_association": "NONE", "user": {"login": "x"}, "body": "## Implementation Complete"}]' > "$WORK/c.json"
OUT=$(PATH="$WORK/gh:$PATH" python3 "$RUN_ROOT/scripts/spec-change.py" ic --comments "$WORK/c.json" \
  --authors writers-or-operator 2>"$WORK/err"); RC=$?
assert_eq "exit code 1 and an empty stdout" "1 []" "$RC [$OUT]"
WANT="UnicodeDecodeError: 'utf-8' codec can't decode byte 0xff in position 0: invalid start byte"
if [ -z "${IDD_TEST_BIN:-}" ]; then assert_eq "the last line names it" "$WANT" "$(tail -n 1 "$WORK/err")"
else assert_eq "one line names it" "spec-change ic: $WANT" "$(cat "$WORK/err")"; fi

print_summary spec-change-parity
