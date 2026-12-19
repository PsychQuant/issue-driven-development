#!/usr/bin/env bash
# spec-stage suite — the spec stage of a run goes on by itself where going on is safe, and loses nothing of a spec:
#   links        markers in Spectra's own form (#754); an exempt issue in a repository without specs (#660)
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
REF="$PLUGIN/references/spec-wrapper.md"
IMPL="$PLUGIN/skills/idd-implement/SKILL.md"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
VERIFY="$PLUGIN/skills/idd-verify/SKILL.md"
MARK='<!-- idd:comment type=implementation-complete -->'

repo() { # → R, a new repository with one commit
  R=$(git_fixture_mktemp); git_fixture_init "$R" -b main
  echo base > "$R/base.txt"; git -C "$R" add -A; git -C "$R" commit -qm base; B=$(git -C "$R" rev-parse HEAD)
}
commit() { git -C "$R" add -A; git -C "$R" commit -qm "${1:-change}"; }
run() { OUT=$("$@" 2>"$W/err"); RC=$?; }
f() { printf '%s' "$OUT" | jq -r "$1" 2>/dev/null; }
links() { run python3 "$SC" links --base "$B" --cwd "$R" "$@"; }
section() { sed -n "/^$2/,/^$3/p" "$1"; }

echo "spec-stage: links reads Spectra's own marker (#754)"
# spec-example: spec-on-every-issue / markers in Spectra's own form
lk() { # label spec-body marker-line want-status
  repo; mkdir -p "$R/openspec/specs/cap" "$R/tests"
  printf '## Requirements\n\n### Requirement: Alpha\n\nIt SHALL.\n\n%b' "$2" > "$R/openspec/specs/cap/spec.md"
  printf '%b\n' "$3" > "$R/tests/t.sh"; commit; links
  assert_eq "$1 → $4" "$4" "$(f .status)"
}
EX='#### Scenario: first\n\n- **WHEN** x\n\n##### Example: one\n\ntext\n'
SCN='#### Scenario: first\n\n- **WHEN** x\n\n#### Scenario: second\n\n- **WHEN** y\n'
lk "an Example, three parts" "$EX" '# spectra-scenario: cap / first / one' ok
lk "an Example, IDD's marker" "$EX" '# spec-example: cap / one' ok
lk "an Example, only its Scenario is marked" "$EX" '# spectra-scenario: cap / first' missing
lk "an Example, the last part is a longer title" "$EX" '# spectra-scenario: cap / first / one more' missing
lk "an Example, another capability" "$EX" '# spectra-scenario: other / first / one' missing
lk "an Example, a comment closer after the title" "$EX" '<!-- spectra-scenario: cap / first / one -->' ok
lk "no Example, one of two Scenarios is marked" "$SCN" '// spectra-scenario: cap / second' ok
lk "no Example, no marker" "$SCN" '# nothing' missing
assert_grep "… and the reason names the three ways out" "spectra-scenario" "$(f '.missing[0].why')"
lk "no Example, the marker names a longer Scenario title" "$SCN" '# spectra-scenario: cap / first thing' missing
lk "no Example and no Scenario" '' '# spectra-scenario: cap / first' missing
lk "two Examples, one marked in each form" "$EX"'\n##### Example: two\n\ntext\n' '# spec-example: cap / one\n# spectra-scenario: cap / first / two' ok

print_summary "spec-stage"
