#!/usr/bin/env bash
# spec-change-answers suite — inputs for which spec-change.py gave the wrong answer:
#   a directory name that is not UTF-8, and a git command that never ends (#558)
#   a comment whose heading only begins like Implementation Complete (#496)
#   git's colour settings (#556)
#   a spec_dir that changes inside the reviewed range, or is written in a form that was read as another path (#493)
#   work that starts in the root commit (#563)
#   a test marker whose Example is gone from the spec (#760)
#
# Fixture specs use the made-up capability `cap`, so the markers inside them never name a real Example.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
W=$(git_fixture_mktemp) || exit 1
SC="$PLUGIN/scripts/spec-change.py"
MARK='<!-- idd:comment type=implementation-complete -->'

repo() { # → R, a new repository with one commit; B names it
  R=$(git_fixture_mktemp) || exit 1; git_fixture_init "$R" -b main
  echo base > "$R/base.txt"; commit base; B=$(git -C "$R" rev-parse HEAD)
}
commit() { git -C "$R" add -A; git -C "$R" commit -qm "${1:-change}"; }
run() { OUT=$("$@" 2>"$W/err"); RC=$?; }
f() { printf '%s' "$OUT" | jq -r "$1" 2>/dev/null; }
links() { run python3 "$SC" links --base "$B" --cwd "$R" "$@"; }
spec() { # dir text → the spec of `cap` below <dir>/specs
  mkdir -p "$R/$1/specs/cap"; printf '## Requirements\n\n%b' "$2" > "$R/$1/specs/cap/spec.md"
}
marker() { mkdir -p "$R/tests"; printf '%b\n' "$1" > "$R/tests/t.sh"; }
A0='### Requirement: Alpha\n\nIt SHALL.\n\n#### Scenario: first\n\n- **WHEN** x\n'
A1="$A0"'\n##### Example: one\n\ntext\n'

echo "spec-change-answers: a name that is not UTF-8 (#558)"
# spec-example: spec-on-every-issue / input that ended a check without an answer
repo; printf '%s\n## Implementation Complete\n\n**Spec**: change idd-7-x\n' "$MARK" > "$W/ic.md"
BLOB=$(echo x | git -C "$R" hash-object -w --stdin)
printf '100644 %s\topenspec/changes/b\377d/x.md\n' "$BLOB" | git -C "$R" update-index --index-info
git -C "$R" commit -qm bad
run python3 "$SC" archived --file "$W/ic.md" --cwd "$R" --ref HEAD
assert_eq "archived answers error, not refuse" "error|2" "$(f .status)|$RC"
assert_grep "… with a reason of its own" "not valid UTF-8" "$(f .reason)"

echo "spec-change-answers: a git command that does not end (#558)"
mkdir -p "$W/slow"; printf '#!/bin/sh\nexec sleep 30\n' > "$W/slow/git"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/slow/git"
OUT=$(PATH="$W/slow:$PATH" python3 - "$SC" "$R" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("sc", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.GIT_TIMEOUT = 0.3
try:
    m.git(sys.argv[2], "status"); print("main: no failure")
except m.Fail as exc:
    print("main:", exc)
print("submodule:", m.submodule_git(sys.argv[2], "status").returncode)
PY
)
assert_grep "the main repository: a failure that says so" "did not end within" "$OUT"
assert_grep "a submodule: one that could not be searched" "submodule: 128" "$OUT"

print_summary "spec-change-answers"
