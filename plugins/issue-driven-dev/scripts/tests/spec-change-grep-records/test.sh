#!/usr/bin/env bash
# spec-change-grep-records suite (#495 item 3) — `spec-change.py links` reads
# the output of `git grep -z` as `<file>\0<line>\n` records.
#
# The output used to be cut at every newline. A file name can hold a newline,
# so a match in `a\nb.sh` was filed under `b.sh`, and the two checks on the
# path (not under the spec directory, not a `.md` file) read that wrong path:
# a marker under `openspec/` counted as a test when its file name held a
# newline, and a marker in a real test did not count when the part of its name
# after the newline started with `openspec/`.
#
# The fixtures need no submodule, so this suite runs on a git older than the
# 2.45 that the spec-change suite asks for.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
. "$HERE/../../lib/version-under-test.sh"  # IDD_TEST_BIN: the Swift version (#744)
git_fixture_setup
PY="${PYTHON:-python3}"
W=$(git_fixture_mktemp) || exit 1
RUN_ROOT="$(plugin_under_test "$(cd "$HERE/../../.." && pwd)" "$W")" || exit 1
SC="$RUN_ROOT/scripts/spec-change.py"
G() { git -C "$REPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }

REQ_TAIL='\n\n#### Scenario: s\n\n- **WHEN** a\n- **THEN** b\n'
fixture() { # name — a repository whose head adds requirement Alpha with the Example "alpha table"; sets REPO, BASE
  REPO="$W/$1"; mkdir -p "$REPO/openspec/specs/cap" || return 1
  git_fixture_init "$REPO"
  printf "## Purpose\n\nFixture.\n\n## Requirements\n\n### Requirement: Base\n\nThe system SHALL do Base.$REQ_TAIL" > "$REPO/openspec/specs/cap/spec.md"
  G add -A && G commit -q -m base || return 1
  BASE=$(G rev-parse HEAD)
  printf "\n### Requirement: Alpha\n\nThe system SHALL do Alpha.$REQ_TAIL\n##### Example: alpha table\n" >> "$REPO/openspec/specs/cap/spec.md"
}
marker_in() { # path-under-repo [prefix-bytes] — write a file that carries the marker
  mkdir -p "$(dirname "$REPO/$1")" && printf "${2:-}# spec-example: cap / alpha table\n" > "$REPO/$1"
}
status() { # prints the status `links` gives for the fixture, after committing it
  G add -A && G commit -q -m head || { printf 'setup-failed'; return; }
  "$PY" "$SC" links --cwd "$REPO" --base "$BASE" 2>/dev/null \
    | "$PY" -c 'import json,sys; print(json.loads(sys.stdin.read() or "{}").get("status", "no-output"))'
}
NL="$(printf 'a\nb')"   # a file name part with a newline in it

echo "spec-change-grep-records: the fixtures work without a newline"
fixture plain-ok && marker_in scripts/tests/x/test.sh
assert_eq "marker in a test file" ok "$(status)"
fixture plain-openspec && marker_in openspec/changes/c/tasks.txt
assert_eq "marker only under openspec/" missing "$(status)"
fixture plain-md && marker_in docs/notes.md
assert_eq "marker only in a .md file" missing "$(status)"

echo "spec-change-grep-records: a file name with a newline"
if fixture nl-probe && marker_in "scripts/tests/x/$NL.sh" && G add -A 2>/dev/null; then
  fixture nl-test && marker_in "scripts/tests/x/$NL.sh"
  assert_eq "marker in a test whose name holds a newline" ok "$(status)"
  fixture nl-openspec && marker_in "openspec/changes/c/$NL.txt"
  assert_eq "marker only under openspec/, in a file whose name holds a newline" missing "$(status)"
  fixture nl-md && marker_in "docs/$NL.md"
  assert_eq "marker only in a .md file whose name holds a newline" missing "$(status)"
  fixture nl-looks-like-openspec && marker_in "scripts/tests/$(printf 'x\nopenspec')/specs/t.sh"
  assert_eq "marker in a test whose name goes on with openspec/ after the newline" ok "$(status)"
  fixture nl-looks-like-md && marker_in "scripts/tests/$(printf 'notes.md\nt.sh')"
  assert_eq "marker in a test whose name holds .md before the newline" ok "$(status)"
else
  echo "  - SKIP this file system does not take a newline in a file name: the five rows were not run"
fi

echo "spec-change-grep-records: a binary file"
fixture bin && marker_in scripts/tests/x/blob.bin '\0\0'
assert_eq "marker only in a file git treats as binary does not count" missing "$(status)"
fixture bin-and-test && marker_in scripts/tests/x/blob.bin '\0\0' && marker_in scripts/tests/y/test.sh
assert_eq "a binary file next to a test with the marker does not hide the test" ok "$(status)"

echo "spec-change-grep-records: the reader of the records"
if [ -n "${IDD_TEST_BIN:-}" ]; then
  echo "  - SKIP this row loads the Python program as a module; the Swift version has it in MarkerSearchTests.swift"
else
REC="$("$PY" - "$SC" <<'PYEOF'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("spec_change", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
f = getattr(m, "grep_records", None)
if f is None:
    print("no grep_records"); sys.exit(0)
rows = [
    ("two records", "r:a.sh\0one\nr:b.sh\0two\n", [("r:a.sh", "one"), ("r:b.sh", "two")]),
    ("newline in a name", "r:a\nb.sh\0one\n", [("r:a\nb.sh", "one")]),
    ("NUL in a line", "r:a.sh\0x\0y\n", [("r:a.sh", "x\0y")]),
    ("no newline at the end", "r:a.sh\0one", [("r:a.sh", "one")]),
    ("empty output", "", []),
    ("an empty line", "r:a.sh\0\nr:b.sh\0two\n", [("r:a.sh", ""), ("r:b.sh", "two")]),
]
bad = [name for name, text, want in rows if list(f(text)) != want]
print("ok" if not bad else "wrong: " + ", ".join(bad))
PYEOF
)"
assert_eq "grep_records reads six shapes of output" ok "$REC"
fi

print_summary spec-change-grep-records
