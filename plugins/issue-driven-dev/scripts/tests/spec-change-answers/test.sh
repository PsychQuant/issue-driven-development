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
. "$PLUGIN/scripts/lib/version-under-test.sh"  # IDD_TEST_BIN: the Swift version (#744)
git_fixture_setup
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
W=$(git_fixture_mktemp) || exit 1
RUN_ROOT="$(plugin_under_test "$PLUGIN" "$W")" || exit 1
SC="$RUN_ROOT/scripts/spec-change.py"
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
if [ -n "${IDD_TEST_BIN:-}" ]; then
  echo "  - SKIP two rows load the Python program as a module; the Swift version has them in GitTests.swift"
else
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
fi

echo "spec-change-answers: which comment is the Implementation Complete (#496)"
# spec-example: spec-on-every-issue / choosing the Implementation Complete comment
ic() { # heading of a second, newer comment by the owner → the first line that `ic` prints
  jq -n --arg h "$1" '[{author_association: "OWNER", body: "## Implementation Complete\n\nthe first"}, {author_association: "OWNER", body: ($h + "\n\nthe second")}]' > "$W/c.json"
  run python3 "$SC" ic --comments "$W/c.json"; printf '%s\n' "$OUT" | tail -1
}
assert_eq "a heading that only begins like it is not chosen" "the first" "$(ic '## Implementation Completeness review')"
assert_eq "… nor with a hyphen" "the first" "$(ic '## Implementation Complete-ish')"
for h in '## Implementation Complete' '## Implementation Complete (auto-posted by spectra-archive for x)' '## Implementation Complete: round 2' '## Implementation Complete（第 2 輪）'; do
  assert_eq "'$h' is" "the second" "$(ic "$h")"
done
S7="$(sed -n '/^## 7\. /,$p' "$PLUGIN/references/spec-wrapper.md")"
FIRST="$(printf '%s\n' "$S7" | grep -F '被 verify 否決')"
assert_grep "a declaration that did not hold: the plan line comes before the propose" '**Spec plan**: change idd-<N>-<slug>' "$FIRST"
assert_grep "… and idd-all's fix round says the same" '**Spec plan**: change idd-<N>-<slug>' "$(grep -F '**修正也留下規格（#480）**' "$PLUGIN/skills/idd-all/SKILL.md")"

echo "spec-change-answers: git's colour settings (#556)"
# spec-example: spec-on-every-issue / the link check under git's colour settings
cl() { # label, file that holds the only marker, want, config pairs — with the Example "one" added in the range
  local label="$1" file="$2" want="$3" c; shift 3
  repo; spec openspec "$A1"; mkdir -p "$(dirname "$R/$file")"; echo '# spec-example: cap / one' > "$R/$file"; commit
  for c in "$@"; do git -C "$R" config "${c%%=*}" "${c#*=}"; done
  links; assert_eq "$label → $want" "$want" "$(f .status)"
}
cl "color.ui=always, a marked test" tests/t.sh ok color.ui=always
cl "color.grep=always, a marked test" tests/t.sh ok color.grep=always
cl "colour on and color.grep.match=normal, the marker only in a .md file" notes.md missing color.ui=always color.grep.match=normal
cl "… and only below the spec directory" openspec/changes/x/t.sh missing color.ui=always color.grep.match=normal
M=$(git_fixture_mktemp) || exit 1; git_fixture_init "$M" -b main; mkdir "$M/t"; echo '# spec-example: cap / one' > "$M/t/t.sh"; git -C "$M" add -A; git -C "$M" commit -qm m
repo; git -C "$R" -c protocol.file.allow=always submodule --quiet add "$M" sub >/dev/null 2>&1; spec openspec "$A1"; commit
links; if [ "$(f .status)" = ok ]; then
  git -C "$R/sub" config color.ui always; links; assert_eq "color.ui=always in the submodule that holds the test → ok" ok "$(f .status)"
else echo "  - SKIP submodules cannot be searched here ($(f .reason))"; fi

echo "spec-change-answers: spec_dir changes inside the range (#493)"
# spec-example: spec-on-every-issue / the link check when spec_dir changes in the range
repo; spec openspec "$A0"; marker '# spectra-scenario: cap / first'; commit; B=$(git -C "$R" rev-parse HEAD)
spec openspec "$A0"'\nMore.\n\n##### Example: one\n\ntext\n'; spec decoy "$A0"; echo 'spec_dir: decoy' > "$R/.spectra.yaml"; commit
links; assert_eq "the old directory still holds specs: error" "error|2" "$(f .status)|$RC"; assert_grep "… names both directories" "from openspec to decoy" "$(f .reason)"
repo; spec openspec "$A0"; commit; B=$(git -C "$R" rev-parse HEAD); mkdir -p "$R/docs"; git -C "$R" mv openspec docs/spectra; echo 'spec_dir: docs/spectra' > "$R/.spectra.yaml"; commit
links; assert_eq "the directory was moved: nothing changed" ok "$(f .status)"
repo; echo 'spec_dir: docs/spectra' > "$R/.spectra.yaml"; spec docs/spectra "$A1"; marker '# spec-example: cap / one'; commit
links; assert_eq "the first specs of a repository, with their own spec_dir" ok "$(f .status)"

echo "spec-change-answers: spec_dir in quotes (#493)"
# spec-example: spec-on-every-issue / spec_dir values in quotes that are not read
sd() { # value want — archived on a repository whose .spectra.yaml holds it
  repo; printf 'spec_dir: %s\n' "$1" > "$R/.spectra.yaml"; mkdir -p "$R/docs/specs/changes/archive/2026-01-02-idd-7-x"; echo x > "$R/docs/specs/changes/archive/2026-01-02-idd-7-x/p.md"; commit
  run python3 "$SC" archived --file "$W/ic.md" --cwd "$R" --ref HEAD; assert_eq "$1 → $2" "$2" "$(f .status)"
}
sd '"docs/specs"' pass; sd "'docs/specs'" pass; sd '"docs/specs"   # a comment' pass; sd '"docs/specs" ' pass
sd '" docs/specs "' error; sd '"docs/sp\"ecs"' error; sd "'docs/sp''ecs'" error; sd '"docs/specs" junk' error; sd '"docs/specs"#x' error

echo "spec-change-answers: work that starts in the root commit (#563)"
# spec-example: spec-on-every-issue / a base that covers the whole history
for fmt in sha1 sha256; do
  R=$(git_fixture_mktemp) || exit 1
  git_fixture_init "$R" -b main --object-format=$fmt 2>/dev/null || { echo "  - SKIP git makes no $fmt repository here"; continue; }
  mkdir -p "$R/.claude/.idd"; echo '{"spec_archive": {".": {"ref": "local", "branch": "main"}}}' > "$R/.claude/.idd/local.json"
  spec openspec "$A1"; commit "start (o/issues#7, #7)"
  run python3 "$SC" link-base --cwd "$R" --issue 7; assert_eq "$fmt: link-base gives a base" "ok|first-commit|0" "$(f .status)|$(f .from)|$RC"
  B="$(f .base)"; assert_eq "$fmt: … the empty tree" "tree|0" "$(git -C "$R" cat-file -t "$B")|$(git -C "$R" ls-tree "$B" | wc -l | tr -d ' ')"
  links; assert_eq "$fmt: the specs of the root commit are checked" "missing|one" "$(f .status)|$(f '.missing[0].example')"
  marker '# spec-example: cap / one'; commit "test (#7)"; links; assert_eq "$fmt: … and pass with a marked test" ok "$(f .status)"
done
repo; spec openspec "$A1"; commit; run python3 "$SC" links --cwd "$R" --base "$(git -C "$R" rev-parse 'HEAD^{tree}')"
assert_eq "any other tree is no base" "error|2" "$(f .status)|$RC"

echo "spec-change-answers: a marker whose Example is gone (#760)"
# spec-example: spec-on-every-issue / markers whose Example the range removed
gone() { # label, spec at the base, marker line, spec at the head, want
  repo; spec openspec "$2"; marker "$3"; commit; B=$(git -C "$R" rev-parse HEAD)
  spec openspec "$4"; commit; links; assert_eq "$1 → $5" "$5" "$(f .status)"
}
A2="$A1"'\n##### Example: two\n\ntext\n'
gone "an Example was lost, its test is still there" "$A2" '# spec-example: cap / one\n# spec-example: cap / two' "$A1" missing
assert_eq "… names the Example and the requirement it stood under" "two|Alpha|1" "$(f '.missing[0].example')|$(f '.missing[0].requirement')|$RC"
assert_grep "… and the file" "tests/t.sh" "$(f '.missing[0].why')"
gone "the same, marked in Spectra's form" "$A2" '# spec-example: cap / one\n# spectra-scenario: cap / first / two' "$A1" missing
gone "the test went with the Example" "$A2" '# spec-example: cap / one' "$A1" ok
gone "a longer title is another Example" "$A2" '# spec-example: cap / one\n# spec-example: cap / two more' "$A1" ok
gone "the Example moved to another requirement" "$A2" '# spec-example: cap / one\n# spec-example: cap / two' "$A1"'\n### Requirement: Beta\n\nIt SHALL.\n\n##### Example: two\n\ntext\n' ok
gone "the whole requirement was removed, its test not" "$A1"'\n### Requirement: Beta\n\nIt SHALL.\n\n##### Example: two\n\ntext\n' '# spec-example: cap / one\n# spec-example: cap / two' "$A1" missing
repo; spec openspec "$A2"; marker '# spec-example: cap / one'; mkdir -p "$R/openspec/changes/x"; echo 'spec-example: cap / two' > "$R/openspec/changes/x/tasks.txt"; commit; B=$(git -C "$R" rev-parse HEAD); spec openspec "$A1"; commit
links; assert_eq "the marker is only quoted below the spec directory → ok" ok "$(f .status)"

print_summary "spec-change-answers"
