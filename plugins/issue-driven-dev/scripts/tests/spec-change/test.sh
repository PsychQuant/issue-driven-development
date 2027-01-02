#!/usr/bin/env bash
# spec-change suite (#480) — scripts/spec-change.py, the four mechanical checks
# behind "every issue leaves a spec change or a declared exemption":
#   declared   read the **Spec**: line of an Implementation Complete comment
#   archived   are the declared changes archived at a revision
#   links      does every added or changed requirement carry an executable check
#   preflight  may the wrapper start writing a spec change here
#   ic         which comment is the issue's Implementation Complete
#
# Each block below maps one `##### Example:` table of the capability
# spec-on-every-issue, one check per row, with the table's values. The markers
# name the Examples this file checks (they are read by `spec-change.py links`):
#
# spec-example: spec-on-every-issue / reading the Spec line
# spec-example: spec-on-every-issue / whether the declared changes are archived at a commit
# spec-example: spec-on-every-issue / what the link check reports
# spec-example: spec-on-every-issue / markers in submodules
# spec-example: spec-on-every-issue / a top level whose name ends in whitespace
# spec-example: spec-on-every-issue / preflight by write access and Spectra state
# spec-example: spec-on-every-issue / spec directory by .spectra.yaml
# spec-example: spec-on-every-issue / choosing the Implementation Complete comment
# spec-example: spec-on-every-issue / reading the Spec plan line
# spec-example: spec-on-every-issue / lines of change metadata before and after
# spec-example: spec-on-every-issue / which files scrub-authors reads
# spec-example: spec-on-every-issue / the wrapper's calls to scrub-authors
# spec-example: spec-on-every-issue / the close-out order restated by idd-implement and idd-all
# spectra-scenario: spec-on-every-issue / A top level whose name is not valid UTF-8 / a top level whose name is not valid UTF-8
#
# Fixture specs below use the made-up capability `cap`, so the markers inside
# them never name a real Example.

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
. "$HERE/../../lib/version-under-test.sh"  # IDD_TEST_BIN: the Swift version (#744)
git_fixture_setup
# Every fixture lives under $WORK and the suite removes paths below it: without it the suite must not start.
WORK=$(git_fixture_mktemp) || exit 1
RUN_ROOT="$(plugin_under_test "$(cd "$HERE/../../.." && pwd)" "$WORK")" || exit 1
SC="$RUN_ROOT/scripts/spec-change.py"
PY=$(command -v python3)
GIT=$(command -v git)
# The rows about submodules need git 2.45 or later: spec-change.py does not open a submodule with an older git.
GIT_VERSION_TEXT=$("$GIT" version 2>/dev/null)
if ! printf '%s\n' "$GIT_VERSION_TEXT" | "$PY" -c 'import re, sys
m = re.match(r"git version (\d+)\.(\d+)", sys.stdin.read())
sys.exit(0 if m and (int(m.group(1)), int(m.group(2))) >= (2, 45) else 1)'; then
  echo "FATAL: spec-change suite: this suite needs git 2.45 or later; found: ${GIT_VERSION_TEXT:-no git version}" >&2
  exit 1
fi
# git_fixture_setup lets nothing of the caller's git environment reach the fixtures: inside a git hook GIT_DIR would
# send every fixture commit to the caller's own repository, and GIT_TRACE lengthens every message git writes. The rows
# that need one of these variables set it for the one call under test.
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test

MARK='<!-- idd:comment type=implementation-complete -->'
FENCE='```'

field() { # key — print a field of the JSON line on stdin (lists and objects as JSON)
  "$PY" -c 'import json,sys
d = json.loads(sys.stdin.read() or "{}"); v = d.get(sys.argv[1], "<missing>")
print(json.dumps(v) if isinstance(v, (list, dict)) else v)' "$1"
}
run() { # subcommand args... → OUT, RC, LINES (stdout lines)
  OUT=$("$PY" "$SC" "$@" 2>"$WORK/err"); RC=$?
  LINES=$(printf '%s' "$OUT" | grep -c . || true)
}
comment() { # name body — write a comment file, print its path
  printf '%s\n' "$2" > "$WORK/$1.md"; printf '%s' "$WORK/$1.md"
}
MAIN_PID=$$
# A failed fixture step stops the whole suite with USR1, not TERM (#559): TERM keeps its default, so the watchdog of
# run-all-tests.sh (one TERM when there is no `timeout` program) ends the suite at once and it is listed as TIMEOUT.
# A TERM trap ran only after the child in the foreground had ended, and the suite then ended with 1, listed as FAIL.
trap 'exit 1' USR1
setup_failed() { # what — a fixture step failed: say so before the suite ends without its summary
  echo "FATAL: spec-change suite: fixture setup failed: $1" >&2
  # Inside $(...) an exit ends only the subshell (X=$(commit) would go on with an empty X): stop the suite too. Always
  # sent, whatever BASH_SUBSHELL says: in bash 3.2 a process substitution does not count as a subshell there (#559).
  kill -USR1 "$MAIN_PID" 2>/dev/null
  exit 1
}
newrepo() { # name → REPO (an empty git repo with one empty commit)
  REPO="$WORK/$1"
  mkdir -p "$REPO" || setup_failed "create repository directory"
  git_fixture_init "$REPO" -b main
  git -C "$REPO" commit -q --allow-empty -m init || setup_failed "commit empty repository"
}
put() { # path [content] — write a file into $REPO
  mkdir -p "$(dirname "$REPO/$1")" || setup_failed "create fixture file parent"
  printf '%s\n' "${2:-x}" > "$REPO/$1" || setup_failed "write fixture file"
}
commit() {
  git -C "$REPO" add -A || setup_failed "stage fixture"
  git -C "$REPO" commit -q -m "${1:-c}" || setup_failed "commit fixture"
  git -C "$REPO" rev-parse HEAD || setup_failed "read fixture commit"
}

# #559: how a failed fixture step stops the suite. TERM keeps its default (the watchdog of run-all-tests.sh sends it),
# and setup_failed stops the suite from a process substitution as well, where bash 3.2 does not count a subshell.
echo "spec-change: how a failed fixture step stops the suite"
assert_eq "TERM has no trap of this suite" "" "$(trap -p TERM)"
STOPPED=$("${BASH:-bash}" -c "$(declare -f setup_failed)"'
MAIN_PID=$$; trap "echo stopped; exit 1" USR1
cat <(setup_failed "a step in a process substitution")
sleep 30 & wait $!
echo went-on' 2>/dev/null)
assert_eq "setup_failed in a process substitution stops the suite" "stopped" "$STOPPED"

# ── declared ────────────────────────────────────────────────────────────────
echo "spec-change: declared (Example: reading the Spec line)"

declared_case() { # label body form changes-json exit
  local f; f=$(comment "decl-$RANDOM$RANDOM" "$2")
  run declared --file "$f"
  assert_eq "declared: $1 — form" "$3" "$(printf '%s' "$OUT" | field form)"
  assert_eq "declared: $1 — changes" "$4" "$(printf '%s' "$OUT" | field changes)"
  assert_exit "declared: $1 — exit" "$5" "$RC"
  assert_eq "declared: $1 — one JSON line" 1 "$LINES"
}
declared_case "marker + one change" "$MARK
## Implementation Complete
**Spec**: change idd-42-fix-timeout" change '["idd-42-fix-timeout"]' 0
declared_case "marker + two changes, in order" "$MARK
**Spec**: change idd-42-fix-timeout, idd-42-fix2" change '["idd-42-fix-timeout", "idd-42-fix2"]' 0
declared_case "marker + no behaviour change" "$MARK
**Spec**: no behaviour change" no-behaviour-change '[]' 0
declared_case "marker + third-party clone" "$MARK
**Spec**: third-party clone" third-party-clone '[]' 0
declared_case "no marker, no Spec line" "## Implementation Complete
### Checklist
- [x] done" legacy '[]' 0
declared_case "no marker, a Spec line" "## Implementation Complete
**Spec**: no behaviour change" no-behaviour-change '[]' 0
declared_case "marker, no Spec line" "$MARK
## Implementation Complete" invalid '[]' 1
declared_case "marker, two Spec lines" "$MARK
**Spec**: change idd-42-a
**Spec**: no behaviour change" invalid '[]' 1
declared_case "marker, change with no name" "$MARK
**Spec**: change" invalid '[]' 1
declared_case "marker, a name that is a path" "$MARK
**Spec**: change ../x" invalid '[]' 1
declared_case "marker, an unknown form" "$MARK
**Spec**: nothing to see" invalid '[]' 1
declared_case "marker, the only Spec line is in a code fence" "$MARK
$FENCE
**Spec**: change idd-42-fix-timeout
$FENCE" invalid '[]' 1
run declared --file "$WORK/does-not-exist.md"
assert_exit "declared: a missing file — exit 2" 2 "$RC"
assert_eq "declared: a missing file — no JSON line" 0 "$LINES"
# boundaries beyond the table
declared_case "an upper-case name" "$MARK
**Spec**: change IDD-42-x" invalid '[]' 1
declared_case "a Spec line inside a tilde fence" "$MARK
~~~
**Spec**: no behaviour change
~~~" invalid '[]' 1
run declared
assert_exit "declared: no --file is a usage error" 64 "$RC"

# Rows added by idd-480-fix3 (verify round 3 of #480).
declared_case "marker, the only Spec line inside a four-backtick fence that holds a three-backtick line" "$MARK
\`\`\`\`
$FENCE
**Spec**: no behaviour change
\`\`\`\`" invalid '[]' 1
LS=$(printf '\342\200\250')
declared_case "marker, Spec line after U+2028 on the same line" "$MARK
intro${LS}**Spec**: no behaviour change" invalid '[]' 1

# ── archived ────────────────────────────────────────────────────────────────
echo "spec-change: archived (Example: whether the declared changes are archived at a commit)"

archived_case() { # label comment-body ref status not-archived-json exit
  local f; f=$(comment "arch-$RANDOM$RANDOM" "$2")
  run archived --file "$f" --cwd "$REPO" --ref "$3"
  assert_eq "archived: $1 — status" "$4" "$(printf '%s' "$OUT" | field status)"
  [ -n "$5" ] && assert_eq "archived: $1 — not archived" "$5" "$(printf '%s' "$OUT" | field not_archived)"
  assert_exit "archived: $1 — exit" "$6" "$RC"
  assert_eq "archived: $1 — one JSON line" 1 "$LINES"
}
SPEC1="$MARK
**Spec**: change idd-42-fix-timeout"
newrepo arch-pass; put openspec/changes/archive/2026-11-10-idd-42-fix-timeout/proposal.md; R=$(commit)
archived_case "absent, archived" "$SPEC1" "$R" pass '[]' 0
newrepo arch-open; put openspec/changes/idd-42-fix-timeout/proposal.md; R=$(commit)
archived_case "present, not archived" "$SPEC1" "$R" refuse '["idd-42-fix-timeout"]' 1
newrepo arch-both; put openspec/changes/idd-42-fix-timeout/proposal.md; put openspec/changes/archive/2026-11-10-idd-42-fix-timeout/proposal.md; R=$(commit)
archived_case "present and archived" "$SPEC1" "$R" refuse '["idd-42-fix-timeout"]' 1
newrepo arch-none; put openspec/specs/x/spec.md; R=$(commit)
archived_case "absent, not archived" "$SPEC1" "$R" refuse '["idd-42-fix-timeout"]' 1
newrepo arch-prefix; put openspec/changes/archive/2026-11-10-idd-42-fix-timeout/proposal.md; R=$(commit)
archived_case "only an archive whose name extends it" "$MARK
**Spec**: change idd-42-fix" "$R" refuse '["idd-42-fix"]' 1
newrepo arch-two; put openspec/changes/archive/2026-11-10-idd-42-a/proposal.md; R=$(commit)
archived_case "two changes, one archived" "$MARK
**Spec**: change idd-42-a, idd-42-b" "$R" refuse '["idd-42-b"]' 1
# the three forms that are not read: pass even with a revision that does not exist
archived_case "no behaviour change (revision not read)" "$MARK
**Spec**: no behaviour change" no-such-rev pass '[]' 0
archived_case "third-party clone (revision not read)" "$MARK
**Spec**: third-party clone" no-such-rev pass '[]' 0
archived_case "a legacy comment (revision not read)" "## Implementation Complete" no-such-rev pass '[]' 0
archived_case "an invalid comment" "$MARK
**Spec**: nothing to see" "$R" refuse "" 1
archived_case "the revision does not exist" "$SPEC1" no-such-rev error "" 2
# boundaries beyond the table
newrepo arch-twice; put openspec/changes/archive/2026-11-10-idd-42-fix-timeout/proposal.md; put openspec/changes/archive/2026-11-12-idd-42-fix-timeout/proposal.md; R=$(commit)
archived_case "archived twice under the same name" "$SPEC1" "$R" refuse '["idd-42-fix-timeout"]' 1
newrepo arch-ref; put openspec/changes/idd-42-fix-timeout/proposal.md; R1=$(commit); git -C "$REPO" rm -q -r openspec/changes/idd-42-fix-timeout; put openspec/changes/archive/2026-11-10-idd-42-fix-timeout/proposal.md; R2=$(commit)
archived_case "the revision named is the one read (older commit)" "$SPEC1" "$R1" refuse '["idd-42-fix-timeout"]' 1
archived_case "the revision named is the one read (newer commit)" "$SPEC1" "$R2" pass '[]' 0
run archived --file "$(comment arch-usage "$SPEC1")" --cwd "$REPO"
assert_exit "archived: no --ref is a usage error" 64 "$RC"

# ── links ───────────────────────────────────────────────────────────────────
echo "spec-change: links (Example: what the link check reports)"

req() { # name body-lines... — print a requirement block
  local name="$1"; shift
  printf '### Requirement: %s\n\nThe system SHALL do %s.\n\n#### Scenario: s\n\n- **WHEN** a\n- **THEN** b\n' "$name" "$name"
  for l in "$@"; do printf '\n%s\n' "$l"; done
}
spec() { # requirement blocks... — print a capability spec
  printf '## Purpose\n\nFixture.\n\n## Requirements\n\n'; for b in "$@"; do printf '%s\n\n' "$b"; done
}
links_case() { # label status missing-count exit
  run links --cwd "$REPO" --base "$BASE"
  assert_eq "links: $1 — status" "$2" "$(printf '%s' "$OUT" | field status)"
  [ -n "$3" ] && assert_eq "links: $1 — items reported" "$3" "$(printf '%s' "$OUT" | "$PY" -c 'import json,sys; print(len(json.loads(sys.stdin.read() or "{}").get("missing", [])))')"
  assert_exit "links: $1 — exit" "$4" "$RC"
  assert_eq "links: $1 — one JSON line" 1 "$LINES"
}
linked_repo() { # name — a repo whose base has spec `cap` with requirement Base (no Example); sets BASE
  newrepo "$1" || setup_failed "create linked repository"
  put openspec/specs/cap/spec.md "$(spec "$(req Base)")" || setup_failed "write base spec"
  BASE=$(commit base) || setup_failed "commit base spec"
}
EX='##### Example: alpha table'
linked_repo l-ok; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")"; put scripts/tests/x/test.sh '# spec-example: cap / alpha table'; commit >/dev/null
links_case "added, Example, marker in a test" ok 0 0
linked_repo l-nomark; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")"; commit >/dev/null
links_case "added, Example, no marker" missing 1 1
linked_repo l-openspec; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")"; put openspec/changes/c/tasks.md '- spec-example: cap / alpha table'; put openspec/notes.txt 'spec-example: cap / alpha table'; commit >/dev/null
links_case "added, Example, marker only under openspec/" missing 1 1
linked_repo l-md; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")"; put docs/notes.md 'spec-example: cap / alpha table'; commit >/dev/null
links_case "added, Example, marker only in a .md file" missing 1 1
linked_repo l-noex; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha)")"; commit >/dev/null
links_case "added, no Example, no reason" missing 1 1
linked_repo l-reason; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha 'No executable check: a model carries this out.')")"; commit >/dev/null
links_case "added, no Example, a reason" ok 0 0
linked_repo l-emptyreason; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha 'No executable check:')")"; commit >/dev/null
links_case "added, no Example, nothing after the colon" missing 1 1
linked_repo l-notitle; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha '##### Example:')")"; commit >/dev/null
links_case "added, an Example with no title" missing 1 1
linked_repo l-dup; put openspec/specs/cap/spec.md "$(spec "$(req Base '##### Example: shared')" "$(req Alpha '##### Example: shared' '##### Example: shared')")"; put scripts/tests/x/test.sh '# spec-example: cap / shared'; commit >/dev/null
links_case "added, Examples whose title is used elsewhere in the capability" missing "" 1
newrepo l-changed; put openspec/specs/cap/spec.md "$(spec "$(req Alpha '##### Example: one' '##### Example: two')")"; put scripts/tests/x/test.sh '# spec-example: cap / one'; BASE=$(commit base)
put openspec/specs/cap/spec.md "$(spec "$(req Alpha 'Changed text.' '##### Example: one' '##### Example: two')")"; commit >/dev/null
links_case "changed, two Examples, one marker" missing 1 1
linked_repo l-unchanged; put README.txt changed; commit >/dev/null
links_case "unchanged requirement without an Example" ok 0 0
newrepo l-removed; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha)")"; BASE=$(commit base); put openspec/specs/cap/spec.md "$(spec "$(req Base)")"; commit >/dev/null
links_case "a requirement removed in the range" ok 0 0
linked_repo l-nospec; put src/a.py 'x = 1'; commit >/dev/null
links_case "no file under openspec/specs differs" ok 0 0
linked_repo l-badbase; BASE=no-such-rev
links_case "--base names a revision that does not exist" error "" 2
run links --cwd "$REPO"
assert_exit "links: no --base is a usage error" 64 "$RC"
# boundaries beyond the table
linked_repo l-newcap; put openspec/specs/other/spec.md "$(spec "$(req Gamma "$EX")")"; put scripts/tests/x/test.sh '# spec-example: other / alpha table'; commit >/dev/null
links_case "a new capability: the marker names that capability" ok 0 0
linked_repo l-wrongcap; put openspec/specs/other/spec.md "$(spec "$(req Gamma "$EX")")"; put scripts/tests/x/test.sh '# spec-example: cap / alpha table'; commit >/dev/null
links_case "a marker naming another capability does not count" missing 1 1
linked_repo l-untracked; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")"; commit >/dev/null; put scripts/tests/x/test.sh '# spec-example: cap / alpha table'
links_case "a marker only in an untracked file does not count" missing 1 1
linked_repo l-head; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")"; H=$(commit); put scripts/tests/x/test.sh '# spec-example: cap / alpha table'; commit >/dev/null
run links --cwd "$REPO" --base "$BASE" --head "$H"
assert_eq "links: --head names the revision whose markers are read" missing "$(printf '%s' "$OUT" | field status)"
OUT_MISSING=$(printf '%s' "$OUT" | "$PY" -c 'import json,sys; m=json.loads(sys.stdin.read())["missing"][0]; print(m["capability"], "|", m["requirement"], "|", m["example"])')
assert_eq "links: a missing item names capability, requirement and Example" "cap | Alpha | alpha table" "$OUT_MISSING"
# Spectra's archive appends a requirement to an existing spec as "\n\n---\n### Requirement: …", and the
# file may end without a newline (found on this repo's own idd-verify spec). The separator and the
# trailing blank lines are not part of the block before it.
newrepo l-append; mkdir -p "$REPO/openspec/specs/cap"; printf '%s\n\n<!--\nnote\n-->' "$(spec "$(req Base)")" > "$REPO/openspec/specs/cap/spec.md"
BASE=$(commit base)
printf '%s\n\n<!--\nnote\n-->\n\n---\n%s\n' "$(spec "$(req Base)")" "$(req Alpha "$EX")" > "$REPO/openspec/specs/cap/spec.md"; put scripts/tests/x/test.sh '# spec-example: cap / alpha table'; commit >/dev/null
links_case "a requirement appended after a separator leaves the block before it unchanged" ok 0 0
newrepo l-append-changed; mkdir -p "$REPO/openspec/specs/cap"; printf '%s' "$(spec "$(req Base)")" > "$REPO/openspec/specs/cap/spec.md"; BASE=$(commit base)
printf '%s\n\n---\n%s\n' "$(spec "$(req Base 'Changed text.')")" "$(req Alpha "$EX")" > "$REPO/openspec/specs/cap/spec.md"; put scripts/tests/x/test.sh '# spec-example: cap / alpha table'; commit >/dev/null
links_case "the block before the separator really changed → still reported" missing 1 1
# Rows added by idd-480-fix1 (verify round 1 of #480).
linked_repo l-prefix; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha '##### Example: alpha')")"; put scripts/tests/x/test.sh '# spec-example: cap / alpha table'; commit >/dev/null
links_case "added, one Example, only a marker naming a longer title that starts with it" missing 1 1
linked_repo l-prefix-closer; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha '##### Example: alpha')")"; put scripts/tests/x/page.html '<!-- spec-example: cap / alpha -->'; commit >/dev/null
links_case "a marker followed only by a comment closer counts" ok 0 0
linked_repo l-badhead; put openspec/specs/cap/spec.md "$(spec "$(req Base)")
### Requirement Missing colon

The system SHALL reject invalid input."; commit >/dev/null
links_case "added, under the heading '### Requirement Missing colon'" error "" 2
linked_repo l-emptyname; put openspec/specs/cap/spec.md "$(spec "$(req Base)")
### Requirement:

The system SHALL do nothing."; commit >/dev/null
links_case "a requirement heading with no name" error "" 2
linked_repo l-notes; put openspec/specs/cap/spec.md "$(spec "$(req Base)")
## Requirement notes

Background only."; commit >/dev/null
links_case "a level-2 heading that mentions Requirement is not a requirement heading" ok 0 0
# Rows added by idd-480-fix2 (verify round 2 of #480).
linked_repo l-fenced-ex; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$FENCE" '##### Example: alpha table' "$FENCE")")"; put scripts/tests/x/test.sh '# spec-example: cap / alpha table'; commit >/dev/null
links_case "added, its only Example line inside a code fence" missing 1 1
linked_repo l-fenced-nc; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$FENCE" 'No executable check: a model carries this out.' "$FENCE")")"; commit >/dev/null
links_case "added, its only No executable check line inside a code fence" missing 1 1
linked_repo l-longfence; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha '````' "$FENCE" '##### Example: alpha table' '````')")"; put scripts/tests/x/test.sh '# spec-example: cap / alpha table'; commit >/dev/null
links_case "added, after a four-backtick fence that three backticks do not close" missing 1 1
linked_repo l-dupname; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha 'No executable check: a.')" "$(req Alpha 'No executable check: b.')")"; commit >/dev/null
links_case "added twice with the same name in one capability" error "" 2
linked_repo l-unclosed; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha 'No executable check: a.' "$FENCE")" "$(req Gamma "$EX")")"; put scripts/tests/x/test.sh '# spec-example: cap / alpha table'; commit >/dev/null
links_case "a code fence that never closes at the head revision" error "" 2
linked_repo l-indented-head; put openspec/specs/cap/spec.md "$(spec "$(req Base)")
  ### Requirement: Alpha

The system SHALL do Alpha."; commit >/dev/null
links_case "added, under a heading indented by two spaces" missing 1 1
assert_eq "links: … the item names the indented requirement, not the one before it" "Alpha" "$(printf '%s' "$OUT" | "$PY" -c 'import json,sys; m=json.loads(sys.stdin.read())["missing"]; print(m[0]["requirement"] if m else "")')"
linked_repo l-listfence; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha '- a list item:' '' "    $FENCE" '    No executable check: hidden in a fenced block of the list item.' "    $FENCE")")"; commit >/dev/null
links_case "added, its only No executable check line inside a fence indented four spaces in a list item" missing 1 1
linked_repo l-u2028; put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha '##### Example: alpha')")"; put scripts/tests/x/test.sh "# spec-example: cap / alpha$(printf '\342\200\250') table"; commit >/dev/null
links_case "a marker followed by U+2028 and more text on the same line does not count" missing 1 1
linked_repo l-nonascii; put "openspec/specs/中文能力/spec.md" "$(spec "$(req Alpha)")"; commit >/dev/null
links_case "added, in a capability whose directory name is not ASCII (idd-480-fix4)" missing 1 1
linked_repo l-quote; put 'openspec/specs/quo"te/spec.md' "$(spec "$(req Alpha)")"; commit >/dev/null
links_case "added, in a capability whose directory name holds a double quote (idd-480-fix5)" missing 1 1
linked_repo l-nospecs; git -C "$REPO" rm -q -r openspec/specs; commit >/dev/null
links_case "openspec/specs/ holds no tracked file at the head revision" error "" 2
newrepo l-gitkeep; put openspec/specs/.gitkeep ''; BASE=$(commit base); put README.txt x; commit >/dev/null
links_case "openspec/specs/ holds only .gitkeep (a newly initialised repository)" ok 0 0

# A path that is not valid UTF-8 under the spec directory but outside specs/ does not change the answer.
linked_repo l-changes-invalid-utf8 || setup_failed "create invalid-UTF-8 changes fixture"
put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")" || setup_failed "write Example for the changes fixture"
put scripts/tests/x/test.sh '# spec-example: cap / alpha table' || setup_failed "write marker for the changes fixture"
git -C "$REPO" add -A || setup_failed "stage the changes fixture"
OTHER_BLOB=$(git -C "$REPO" hash-object -w "$REPO/scripts/tests/x/test.sh") || setup_failed "store a blob for the changes fixture"
OTHER_PATH=$(printf 'openspec/changes/x\377/notes.txt') || setup_failed "build invalid-UTF-8 changes path"
git -C "$REPO" update-index --add --cacheinfo "100644,$OTHER_BLOB,$OTHER_PATH" || setup_failed "record invalid-UTF-8 changes path"
git -C "$REPO" commit -q -m example || setup_failed "commit the changes fixture"
git -C "$REPO" ls-tree -r --name-only HEAD | LC_ALL=C grep -q "$(printf 'changes/x\\\\377')" || setup_failed "the invalid-UTF-8 changes path is not in the head revision"
links_case "added, a path under openspec/changes/ is not valid UTF-8" ok 0 0

linked_repo l-spec-invalid-utf8 || setup_failed "create invalid-UTF-8 spec fixture"
spec "$(req Alpha)" > "$WORK/invalid-utf8-spec.md" || setup_failed "write new capability spec"
SPEC_BLOB=$(git -C "$REPO" hash-object -w "$WORK/invalid-utf8-spec.md") || setup_failed "store spec blob"
SPEC_PATH=$(printf 'openspec/specs/cap\377/spec.md') || setup_failed "build invalid-UTF-8 spec path"
git -C "$REPO" update-index --add --cacheinfo "100644,$SPEC_BLOB,$SPEC_PATH" || setup_failed "record invalid-UTF-8 spec path"
git -C "$REPO" commit -q -m invalid-utf8-spec || setup_failed "commit invalid-UTF-8 spec"
links_case "a path under the spec directory is not valid UTF-8" error 0 2
assert_eq "links: invalid-UTF-8 spec path — fixed reason" 'a path under the spec directory is not valid UTF-8' "$(printf '%s' "$OUT" | field reason)"
refute_output_grep "links: invalid-UTF-8 spec path — no traceback" Traceback "$WORK/err"
# The same path only at the base revision (#559): the head revision no longer has it, and the answer is the same.
linked_repo l-spec-invalid-utf8-base || setup_failed "create invalid-UTF-8 base fixture"
SPEC_BLOB=$(git -C "$REPO" hash-object -w "$WORK/invalid-utf8-spec.md") || setup_failed "store spec blob for the base"
git -C "$REPO" update-index --add --cacheinfo "100644,$SPEC_BLOB,$SPEC_PATH" || setup_failed "record invalid-UTF-8 spec path at the base"
git -C "$REPO" commit -q -m invalid-utf8-spec || setup_failed "commit invalid-UTF-8 spec at the base"
BASE=$(git -C "$REPO" rev-parse HEAD) || setup_failed "read the base with the invalid-UTF-8 path"
git -C "$REPO" update-index --force-remove -- "$SPEC_PATH" || setup_failed "remove the invalid-UTF-8 path after the base"
git -C "$REPO" commit -q -m removed || setup_failed "commit the removal of the invalid-UTF-8 path"
git -C "$REPO" ls-tree -r --name-only "$BASE" | LC_ALL=C grep -q "$(printf 'specs/cap\\\\377')" || setup_failed "the invalid-UTF-8 path is not at the base"
if git -C "$REPO" ls-tree -r --name-only HEAD | LC_ALL=C grep -q "$(printf 'specs/cap\\\\377')"; then setup_failed "the invalid-UTF-8 path is still at the head"; fi
links_case "a path under the spec directory is not valid UTF-8 only at the base" error 0 2
assert_eq "links: invalid-UTF-8 spec path at the base — fixed reason" 'a path under the spec directory is not valid UTF-8' "$(printf '%s' "$OUT" | field reason)"
refute_output_grep "links: invalid-UTF-8 spec path at the base — no traceback" Traceback "$WORK/err"

# Added before archiving (tasks 4.1): the main repository's failed search keeps git's message, as before:
# `git grep failed: ` and the first 200 characters of what git wrote to its error stream.
linked_repo l-main-tree-unreadable || setup_failed "create unreadable-tree fixture"
put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")" || setup_failed "write Example"
put src/x.txt 'content' || setup_failed "write a file outside the spec directory"
commit >/dev/null || setup_failed "commit unreadable-tree fixture"
SRC_TREE=$(git -C "$REPO" rev-parse 'HEAD:src') || setup_failed "read the tree to remove"
[ -f "$REPO/.git/objects/${SRC_TREE:0:2}/${SRC_TREE:2}" ] || setup_failed "the tree to remove is not a loose object"
rm "$REPO/.git/objects/${SRC_TREE:0:2}/${SRC_TREE:2}" || setup_failed "remove the tree"
links_case "the main repository: a tree outside the spec directory cannot be read" error 0 2
GIT_SAID=$(git -C "$REPO" grep --no-recurse-submodules -z -F -e 'spec-example: cap / alpha table' "$(git -C "$REPO" rev-parse HEAD)" -- . 2>&1 >/dev/null)
[ -n "$GIT_SAID" ] || setup_failed "git wrote nothing about the tree it cannot read"
[ "${#GIT_SAID}" -le 200 ] || setup_failed "git's message about the tree is longer than 200 characters"
assert_eq "links: unreadable main tree — the reason is what git wrote" "git grep failed: $GIT_SAID" "$(printf '%s' "$OUT" | field reason)"
# A message longer than 200 characters, with a known text: a git whose search fails with 300 characters in
# which every group of four is distinct, so the first 200 cannot be mistaken for the last 200.
mkdir -p "$WORK/gitlong-bin" || setup_failed "create long-message git directory"
cat > "$WORK/gitlong-bin/git" <<'EOF' || setup_failed "write long-message git"
#!/bin/sh
for a in "$@"; do
  if [ "$a" = grep ]; then printf '%s' "$TEST_GIT_GREP_MESSAGE" >&2; exit 128; fi
done
exec "$REAL_GIT" "$@"
EOF
chmod u+x "$WORK/gitlong-bin/git" || setup_failed "make long-message git executable"
LONG_MESSAGE=$("$PY" -c 'print("".join("%03d|" % i for i in range(75)), end="")') || setup_failed "build the long message"
[ "${#LONG_MESSAGE}" -eq 300 ] || setup_failed "the long message must have 300 characters"
REAL_GIT="$GIT" TEST_GIT_GREP_MESSAGE="$LONG_MESSAGE" PATH="$WORK/gitlong-bin:$PATH" run links --cwd "$REPO" --base "$BASE"
assert_eq "links: unreadable main tree — a longer message is cut to its first 200 characters" \
  "git grep failed: ${LONG_MESSAGE:0:200}" "$(printf '%s' "$OUT" | field reason)"
assert_exit "links: unreadable main tree — exit with the longer message" 2 "$RC"

# ── links: markers in submodules ────────────────────────────────────────────
echo "spec-change: links (Example: markers in submodules)"

submodule_repo() { # name source path — add one Example and a local submodule; sets REPO and BASE
  linked_repo "$1" || setup_failed "create submodule repository"
  put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")" || setup_failed "write submodule Example"
  git -C "$REPO" -c protocol.file.allow=always submodule add -q "$2" "$3" || setup_failed "submodule add $3"
  git -C "$REPO" add -A || setup_failed "stage submodule Example"
  git -C "$REPO" commit -q -m example || setup_failed "commit submodule Example"
}
newrepo l-sub-source; put scripts/test.sh '# spec-example: cap / alpha table'; commit >/dev/null; SUB="$REPO"
newrepo l-sub-empty-source; put scripts/test.sh '# no marker'; commit >/dev/null; EMPTY_SUB="$REPO"
newrepo l-sub-md-source; put notes.md '# spec-example: cap / alpha table'; commit >/dev/null; MD_SUB="$REPO"

submodule_repo l-sub-tracked "$SUB" tests/sub
links_case "submodule row 1: tracked marker at the recorded commit" ok 0 0

newrepo l-sub-nested-source
git -C "$REPO" -c protocol.file.allow=always submodule add -q "$SUB" inner || setup_failed "submodule add inner"
commit >/dev/null; NESTED_SUB="$REPO"
submodule_repo l-sub-nested "$NESTED_SUB" tests/sub
git -C "$REPO" -c protocol.file.allow=always submodule update -q --init --recursive || setup_failed "submodule update --recursive"
links_case "submodule row 2: marker in a nested submodule" ok 0 0

submodule_repo l-sub-space "$SUB" 'tests/sub module'
links_case "submodule row 3: path with a space" ok 0 0

submodule_repo l-sub-earlier "$SUB" tests/sub
printf '# no marker\n' > "$REPO/tests/sub/scripts/test.sh"
git -C "$REPO/tests/sub" add -A || setup_failed "stage removed marker"
git -C "$REPO/tests/sub" commit -q -m remove-marker || setup_failed "commit removed marker"
RECORDED=$(git -C "$REPO" rev-parse HEAD:tests/sub) || setup_failed "read recorded commit"
CHECKED_OUT=$(git -C "$REPO/tests/sub" rev-parse HEAD) || setup_failed "read working-tree commit"
refute "links: submodule row 4 — working tree is on another commit" test "$RECORDED" = "$CHECKED_OUT"
links_case "submodule row 4: marker only at the recorded commit" ok 0 0

submodule_repo l-sub-later "$EMPTY_SUB" tests/sub
printf '# spec-example: cap / alpha table\n' > "$REPO/tests/sub/scripts/test.sh"
git -C "$REPO/tests/sub" add -A || setup_failed "stage added marker"
git -C "$REPO/tests/sub" commit -q -m add-marker || setup_failed "commit added marker"
RECORDED=$(git -C "$REPO" rev-parse HEAD:tests/sub) || setup_failed "read recorded commit"
CHECKED_OUT=$(git -C "$REPO/tests/sub" rev-parse HEAD) || setup_failed "read working-tree commit"
refute "links: submodule row 5 — working tree is on another commit" test "$RECORDED" = "$CHECKED_OUT"
links_case "submodule row 5: marker only at the later working-tree commit" missing 1 1
assert_eq "links: submodule row 5 — why unchanged" 'no tracked file outside openspec/ (and not .md) carries its marker' "$(printf '%s' "$OUT" | "$PY" -c 'import json,sys; m=json.load(sys.stdin)["missing"]; print(m[0]["why"] if m else "")')"

submodule_repo l-sub-md "$MD_SUB" tests/sub
links_case "submodule row 6: marker only in a .md file" missing 1 1

submodule_repo l-sub-nowhere "$EMPTY_SUB" tests/sub
links_case "submodule row 7: no marker, submodule checked out" missing 1 1

submodule_repo l-sub-deinit "$SUB" tests/sub
git -C "$REPO" submodule deinit -q -f -- tests/sub || setup_failed "submodule deinit"
links_case "submodule row 8: marker in a submodule not checked out" error 0 2
assert_eq "links: submodule row 8 — reason names Example and path" "cannot decide whether the Example 'cap / alpha table' has a marker: submodule tests/sub: not checked out" "$(printf '%s' "$OUT" | field reason)"

submodule_repo l-sub-main "$SUB" tests/sub
put scripts/test.sh '# spec-example: cap / alpha table'; commit >/dev/null
git -C "$REPO" submodule deinit -q -f -- tests/sub || setup_failed "submodule deinit"
links_case "submodule row 9: main marker, submodule not checked out" ok 0 0

submodule_repo l-sub-missing-commit "$EMPTY_SUB" tests/sub
git -C "$REPO" update-index --cacheinfo 160000,1111111111111111111111111111111111111111,tests/sub || setup_failed "update-index of a commit that does not exist"
# Do not add the working tree: keep the missing commit recorded in the index.
git -C "$REPO" commit -q -m missing-submodule-commit || setup_failed "commit of the missing pointer"
links_case "submodule row 10: recorded commit absent from the object store" error 0 2
assert_eq "links: submodule row 10 — reason names Example and path" "cannot decide whether the Example 'cap / alpha table' has a marker: submodule tests/sub: recorded commit 111111111111 is not in its object store" "$(printf '%s' "$OUT" | field reason)"

# Rows 11 and 12: the user's git configuration turns git's own recursion on. links must answer as in rows 9 and 10.
missing_commit_repo() { # name — a checked-out submodule whose recorded commit its object store lacks
  submodule_repo "$1" "$EMPTY_SUB" tests/sub
  git -C "$REPO" update-index --cacheinfo 160000,1111111111111111111111111111111111111111,tests/sub || setup_failed "update-index of a commit that does not exist"
  git -C "$REPO" commit -q -m missing-submodule-commit || setup_failed "commit of the missing pointer"
}
missing_commit_repo l-sub-recurse-main
put scripts/test.sh '# spec-example: cap / alpha table' || setup_failed "write main marker"
git -C "$REPO" add scripts/test.sh || setup_failed "stage main marker"
git -C "$REPO" commit -q -m main-marker || setup_failed "commit of the main marker"
git -C "$REPO" config submodule.recurse true || setup_failed "enable submodule recursion"
RECURSE=$(git -C "$REPO" config --get submodule.recurse) || setup_failed "read submodule recursion"
assert_eq "links: submodule row 11 — recursion is enabled" true "$RECURSE"
links_case "submodule row 11: main marker, recorded commit absent, submodule.recurse on" ok 0 0

missing_commit_repo l-sub-recurse-missing
git -C "$REPO" config submodule.recurse true || setup_failed "enable submodule recursion"
RECURSE=$(git -C "$REPO" config --get submodule.recurse) || setup_failed "read submodule recursion"
assert_eq "links: submodule row 12 — recursion is enabled" true "$RECURSE"
links_case "submodule row 12: recorded commit absent, submodule.recurse on" error 0 2
assert_eq "links: submodule row 12 — reason names Example and path" "cannot decide whether the Example 'cap / alpha table' has a marker: submodule tests/sub: recorded commit 111111111111 is not in its object store" "$(printf '%s' "$OUT" | field reason)"

submodule_repo l-sub-two "$SUB" tests/a
git -C "$REPO" -c protocol.file.allow=always submodule add -q "$SUB" tests/b || setup_failed "submodule add tests/b"
commit >/dev/null
git -C "$REPO" submodule deinit -q -f -- tests/a tests/b || setup_failed "submodule deinit of two"
links_case "submodule row 13: two submodules, neither checked out" error 0 2
assert_eq "links: submodule row 13 — both paths, joined" "cannot decide whether the Example 'cap / alpha table' has a marker: submodule tests/a: not checked out; submodule tests/b: not checked out" "$(printf '%s' "$OUT" | field reason)"

submodule_repo l-sub-inner-out "$NESTED_SUB" tests/sub   # the outer one is checked out, its own submodule is not
links_case "submodule row 14: marker only in a nested submodule that is not checked out" error 0 2
assert_eq "links: submodule row 14 — reason names the inner path under the outer one" "cannot decide whether the Example 'cap / alpha table' has a marker: submodule tests/sub/inner: not checked out" "$(printf '%s' "$OUT" | field reason)"

submodule_repo l-sub-under-spec "$SUB" openspec/vendor/sub
links_case "submodule row 15: marker only in a submodule mounted under the spec directory" missing 1 1

# Keep the head tree separate from the checkout: some rows deliberately make them disagree.
example_repo() { # name — the Example, without a marker or submodule
  linked_repo "$1" || setup_failed "create Example repository"
  put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")" || setup_failed "write Example"
  git -C "$REPO" add -A || setup_failed "stage Example"
  git -C "$REPO" commit -q -m example || setup_failed "commit Example"
}
record_gitlink() { # path commit — do not stage the working tree
  git -C "$REPO" update-index --add --cacheinfo "160000,$2,$1" || setup_failed "record gitlink"
  git -C "$REPO" commit -q -m gitlink || setup_failed "commit gitlink"
}
main_marker() {
  put scripts/test.sh '# spec-example: cap / alpha table' || setup_failed "write main marker"
  git -C "$REPO" add scripts/test.sh || setup_failed "stage main marker"
  git -C "$REPO" commit -q -m main-marker || setup_failed "commit main marker"
}
submodule_reason() { # row path reason
  assert_eq "links: submodule row $1 — reason names Example and path" \
    "cannot decide whether the Example 'cap / alpha table' has a marker: submodule $2: $3" \
    "$(printf '%s' "$OUT" | field reason)"
}
remove_submodule_object() { # revision expression — unpack first if the clone has packs
  local oid objects pack saved
  oid=$(git -C "$REPO/tests/sub" rev-parse "$1") || setup_failed "resolve object to remove"
  objects=$(git -C "$REPO/tests/sub" rev-parse --absolute-git-dir) || setup_failed "locate submodule object store"
  objects="$objects/objects"
  for pack in "$objects"/pack/*.pack; do
    [ -f "$pack" ] || continue
    saved="$WORK/$(basename "$REPO")-$(basename "$pack")"
    mv "$pack" "$saved" || setup_failed "move pack before unpacking"
    git -C "$REPO/tests/sub" unpack-objects < "$saved" || setup_failed "unpack submodule objects"
    rm "${pack%.pack}.idx" || setup_failed "remove pack index"
  done
  [ -f "$objects/${oid:0:2}/${oid:2}" ] || setup_failed "object to remove is not loose"
  rm "$objects/${oid:0:2}/${oid:2}" || setup_failed "remove submodule object"
  git -C "$REPO/tests/sub" cat-file -e 'HEAD^{commit}' || setup_failed "recorded commit must remain"
}
planted_directory() { # directory canary — ordinary files that look like a git directory
  mkdir -p "$1/objects" "$1/refs/heads" || setup_failed "create planted directories"
  printf 'ref: refs/heads/main\n' > "$1/HEAD" || setup_failed "write planted HEAD"
  touch "$1/objects/.keep" "$1/refs/heads/.keep" || setup_failed "write planted placeholders"
  cat > "$1/config" <<EOF || setup_failed "write planted config"
[core]
    repositoryformatversion = 1
    bare = false
    worktree = .
    sshCommand = touch '$2'; false
[extensions]
    partialClone = origin
[remote "origin"]
    url = ssh://example.invalid/repository
    promisor = true
EOF
}
MISSING_COMMIT=1111111111111111111111111111111111111111

example_repo l-sub-bytes-main
main_marker
record_gitlink "$(printf 'vendor/lib\377')" "$MISSING_COMMIT"
links_case "submodule row 16: main marker, non-UTF-8 gitlink" ok 0 0
refute_output_grep "links: submodule row 16 — no traceback" Traceback "$WORK/err"

example_repo l-sub-bytes-missing
record_gitlink "$(printf 'vendor/lib\377')" "$MISSING_COMMIT"
links_case "submodule row 17: no marker, non-UTF-8 gitlink" error 0 2
submodule_reason 17 'vendor/lib�' 'not checked out'
refute_output_grep "links: submodule row 17 — no traceback" Traceback "$WORK/err"

submodule_repo l-sub-tree-main "$EMPTY_SUB" tests/sub || setup_failed "create missing-tree fixture"
main_marker
remove_submodule_object 'HEAD^{tree}'
links_case "submodule row 18: main marker, submodule tree absent" ok 0 0

submodule_repo l-sub-tree-missing "$EMPTY_SUB" tests/sub || setup_failed "create missing-tree fixture"
remove_submodule_object 'HEAD^{tree}'
links_case "submodule row 19: no marker, submodule tree absent" error 0 2
submodule_reason 19 tests/sub 'its recorded commit could not be read'
refute_grep "links: submodule row 19 — no temporary directory in reason" "$WORK" "$(printf '%s' "$OUT" | field reason)"
refute_grep "links: submodule row 19 — no git error in reason" fatal "$(printf '%s' "$OUT" | field reason)"

submodule_repo l-sub-blob-missing "$EMPTY_SUB" tests/sub || setup_failed "create missing-blob fixture"
remove_submodule_object HEAD:scripts/test.sh
git -C "$REPO/tests/sub" cat-file -e 'HEAD^{tree}' || setup_failed "recorded tree must remain"
links_case "submodule row 20: no marker, submodule blob absent" error 0 2
submodule_reason 20 tests/sub 'its recorded commit could not be read'
refute_grep "links: submodule row 20 — no temporary directory in reason" "$WORK" "$(printf '%s' "$OUT" | field reason)"
refute_grep "links: submodule row 20 — no git error in reason" fatal "$(printf '%s' "$OUT" | field reason)"

submodule_repo l-sub-planted "$EMPTY_SUB" tests/sub || setup_failed "create planted fixture"
git -C "$REPO/tests/sub" update-index --add --cacheinfo "160000,$MISSING_COMMIT,emb" || setup_failed "record nested gitlink"
git -C "$REPO/tests/sub" commit -q -m nested-gitlink || setup_failed "commit nested gitlink"
RECORDED=$(git -C "$REPO/tests/sub" rev-parse HEAD) || setup_failed "read nested-gitlink commit"
record_gitlink tests/sub "$RECORDED"
git -C "$REPO/tests/sub" update-index --force-remove emb || setup_failed "remove nested gitlink from later index"
CANARY="$WORK/nested-canary"
planted_directory "$REPO/tests/sub/emb" "$CANARY"
git -C "$REPO/tests/sub" add emb/HEAD emb/config emb/objects/.keep emb/refs/heads/.keep || setup_failed "stage planted files"
git -C "$REPO/tests/sub" commit -q -m ordinary-files || setup_failed "commit planted files"
links_case "submodule row 21: nested planted directory" error 0 2
submodule_reason 21 tests/sub/emb 'not checked out'
assert_file_absent "links: submodule row 21 — planted command did not run" "$CANARY"

rm -f "$CANARY" || setup_failed "clear canary before main-marker check"
main_marker
links_case "submodule row 22: main marker, nested planted directory" ok 0 0
assert_file_absent "links: submodule row 22 — planted command did not run" "$CANARY"
# Row 22 once more with every git call logged. The marker is in the main repository, so no git command may run
# in a submodule's directory; the planted command staying silent would not show that on its own.
mkdir -p "$WORK/gitlog-bin" || setup_failed "create logging git directory"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "$GIT_CALL_LOG"\nexec "$REAL_GIT" "$@"\n' > "$WORK/gitlog-bin/git" || setup_failed "write logging git"
chmod u+x "$WORK/gitlog-bin/git" || setup_failed "make logging git executable"
: > "$WORK/git-calls.log" || setup_failed "clear git call log"
GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 22: main marker, git calls logged" ok 0 0
assert_grep "links: submodule row 22 — the logging git saw the main repository" "-C $REPO rev-parse" "$(cat "$WORK/git-calls.log")"
refute_grep "links: submodule row 22 — no git command ran in a submodule" "$(basename "$REPO")/tests/sub" "$(cat "$WORK/git-calls.log")"
refute_grep_re "links: submodule row 22 — no gitlinks were listed" 'ls-tree -r -z [0-9a-f]{40}$' "$(cat "$WORK/git-calls.log")"
submodule_repo l-sub-log-control "$SUB" tests/sub || setup_failed "create logging control"
: > "$WORK/git-calls.log" || setup_failed "clear git call log for control"
GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 22: submodule marker, logging control" ok 0 0
assert_grep_re "links: submodule row 22 — control lists gitlinks" 'ls-tree -r -z [0-9a-f]{40}$' "$(cat "$WORK/git-calls.log")"

example_repo l-sub-dotdot
git clone -q "$SUB" "$WORK/outside" || setup_failed "clone outside repository"
RECORDED=$(git -C "$WORK/outside" rev-parse HEAD) || setup_failed "read outside commit"
OUTSIDE_TREE=$(printf '160000 commit %s\toutside\n' "$RECORDED" | git -C "$REPO" mktree) || setup_failed "build outside tree"
git -C "$REPO" ls-tree HEAD > "$WORK/root-tree" || setup_failed "read root tree"
printf '040000 tree %s\t..\n' "$OUTSIDE_TREE" >> "$WORK/root-tree" || setup_failed "append parent component"
ROOT_TREE=$(git -C "$REPO" mktree < "$WORK/root-tree") || setup_failed "build parent-component tree"
ROOT_COMMIT=$(git -C "$REPO" commit-tree "$ROOT_TREE" -p HEAD -m parent-component) || setup_failed "commit parent-component tree"
git -C "$REPO" update-ref HEAD "$ROOT_COMMIT" || setup_failed "select parent-component tree"
links_case "submodule row 23: parent component, outside repository present" error 0 2
submodule_reason 23 ../outside 'path leaves the repository'
FIRST_OUT="$OUT"; FIRST_RC="$RC"
rm -rf "$WORK/outside" || setup_failed "remove outside repository"
links_case "submodule row 23: parent component, outside repository absent" error 0 2
submodule_reason 23 ../outside 'path leaves the repository'
assert_eq "links: submodule row 23 — identical JSON whether outside exists" "$FIRST_OUT" "$OUT"
assert_exit "links: submodule row 23 — identical exit whether outside exists" "$FIRST_RC" "$RC"

example_repo l-sub-outside-symlink
mkdir -p "$WORK/outside-area" || setup_failed "create outside area"
git clone -q "$SUB" "$WORK/outside-area/outside" || setup_failed "clone outside repository"
RECORDED=$(git -C "$WORK/outside-area/outside" rev-parse HEAD) || setup_failed "read outside commit"
# Record the path before placing the symlink: update-index rejects a path through one.
record_gitlink lnk/outside "$RECORDED"
ln -s "$WORK/outside-area" "$REPO/lnk" || setup_failed "link outside area"
links_case "submodule row 24: parent symlink leaves working tree" error 0 2
submodule_reason 24 lnk/outside 'path leaves the repository'

submodule_repo l-sub-trailing-space "$SUB" 'tests/sub ' || setup_failed "create trailing-space fixture"
links_case "submodule row 25: path ends in a space" ok 0 0

submodule_repo l-sub-spec-unchecked "$EMPTY_SUB" openspec/vendor/sub || setup_failed "create excluded fixture"
git -C "$REPO" submodule deinit -q -f -- openspec/vendor/sub || setup_failed "deinit excluded submodule"
links_case "submodule row 26: unchecked submodule under spec directory" missing 1 1

submodule_repo l-sub-inner-symlink "$SUB" tests/sub || setup_failed "create inner-symlink fixture"
mkdir -p "$REPO/elsewhere" || setup_failed "create alternate checkout parent"
git clone -q "$SUB" "$REPO/elsewhere/sub" || setup_failed "clone alternate checkout"
rm -rf "$REPO/tests/sub" || setup_failed "remove original checkout"
ln -s ../elsewhere/sub "$REPO/tests/sub" || setup_failed "link alternate checkout"
links_case "submodule row 27: submodule directory is a symlink inside working tree" error 0 2
submodule_reason 27 tests/sub 'not checked out'

submodule_repo l-sub-git-dir "$SUB" tests/sub || setup_failed "create inherited-GIT_DIR fixture"
GIT_DIR="$REPO/.git" links_case "submodule row 28: inherited GIT_DIR names main repository" ok 0 0

# Row 29: the marker is in the recorded commit of each of seven submodules, and none of them is checked out.
submodule_repo l-sub-seven "$SUB" m1 || setup_failed "create row 29"
for n in 2 3 4 5 6 7; do
  git -C "$REPO" -c protocol.file.allow=always submodule add -q "$SUB" "m$n" || setup_failed "submodule add m$n"
done
commit >/dev/null || setup_failed "commit seven submodules"
for n in 1 2 3 4 5 6 7; do
  [ "$(git -C "$REPO" rev-parse "HEAD:m$n")" = "$(git -C "$REPO/m$n" rev-parse HEAD)" ] || setup_failed "row 29: m$n must be at its recorded commit"
  git -C "$REPO/m$n" grep -q -F -e 'spec-example: cap / alpha table' HEAD -- . || setup_failed "row 29: the recorded commit of m$n must hold the marker"
done
git -C "$REPO" submodule deinit -q -f -- m1 m2 m3 m4 m5 m6 m7 || setup_failed "submodule deinit of seven"
links_case "submodule row 29: seven unchecked submodules" error 0 2
assert_eq "links: submodule row 29 — sorted first five and remainder" \
  "cannot decide whether the Example 'cap / alpha table' has a marker: submodule m1: not checked out; submodule m2: not checked out; submodule m3: not checked out; submodule m4: not checked out; submodule m5: not checked out; and 2 more" \
  "$(printf '%s' "$OUT" | field reason)"
refute_grep "links: submodule row 29 — no sixth path" m6 "$(printf '%s' "$OUT" | field reason)"
refute_grep "links: submodule row 29 — no seventh path" m7 "$(printf '%s' "$OUT" | field reason)"

submodule_repo l-sub-bad-gitfile "$EMPTY_SUB" tests/sub || setup_failed "create bad-gitfile fixture"
printf 'gitdir: %s\n' "$WORK/absent-git-dir" > "$REPO/tests/sub/.git" || setup_failed "write bad gitfile"
links_case "submodule row 30: gitfile names an absent directory" error 0 2
submodule_reason 30 tests/sub 'git refused to open it'

example_repo l-sub-empty-gitdir
record_gitlink tests/sub "$MISSING_COMMIT"
CANARY="$WORK/empty-gitdir-canary"
planted_directory "$REPO/tests/sub" "$CANARY"
mkdir "$REPO/tests/sub/.git" || setup_failed "create empty git directory"
links_case "submodule row 31: planted directory beside an empty .git" error 0 2
submodule_reason 31 tests/sub 'git refused to open it'
assert_file_absent "links: submodule row 31 — planted command did not run" "$CANARY"

blob_present() { # repository blob — is the object in the local object store? Lists what is there; never fetches.
  git -C "$1" cat-file --batch-all-objects --batch-check 2>/dev/null | grep -q "^$2 "
}
partial_submodule_repo() { # name — no checkout, with commits and trees but no blob
  example_repo "$1"
  git -C "$EMPTY_SUB" config uploadpack.allowFilter true || setup_failed "allow clone filter"
  mkdir -p "$REPO/tests" || setup_failed "create partial clone parent"
  git -c protocol.file.allow=always clone -q --no-checkout --filter=blob:none "file://$EMPTY_SUB" "$REPO/tests/sub" || setup_failed "make partial clone"
  RECORDED=$(git -C "$EMPTY_SUB" rev-parse HEAD) || setup_failed "read source commit"
  BLOB=$(git -C "$EMPTY_SUB" rev-parse HEAD:scripts/test.sh) || setup_failed "read source blob"
  record_gitlink tests/sub "$RECORDED"
  git -C "$REPO/tests/sub" cat-file -e "$RECORDED^{tree}" || setup_failed "partial clone must hold tree"
  if blob_present "$REPO/tests/sub" "$BLOB"; then
    setup_failed "partial clone unexpectedly holds blob"
  fi
}
partial_submodule_repo l-sub-partial-main
main_marker
links_case "submodule row 32: main marker, partial submodule" ok 0 0
refute "links: submodule row 32 — blob was not fetched" blob_present "$REPO/tests/sub" "$BLOB"

partial_submodule_repo l-sub-partial-missing
links_case "submodule row 33: no marker, partial submodule" error 0 2
submodule_reason 33 tests/sub 'its recorded commit could not be read'
refute "links: submodule row 33 — blob was not fetched" blob_present "$REPO/tests/sub" "$BLOB"

example_repo l-sub-long-path
LONG_PATH=$("$PY" -c 'print("a" * 100 + "/" + "b" * 100 + "/c")') || setup_failed "build long path"
record_gitlink "$LONG_PATH" "$MISSING_COMMIT"
links_case "submodule row 34: unchecked submodule with a long path" error 0 2
submodule_reason 34 "${LONG_PATH:0:200}..." 'not checked out'
refute_grep "links: submodule row 34 — no full path" "$LONG_PATH" "$(printf '%s' "$OUT" | field reason)"

submodule_repo l-sub-found-and-unchecked "$SUB" tests/a || setup_failed "create two-submodule fixture"
record_gitlink tests/b "$MISSING_COMMIT"
links_case "submodule row 35: found marker settles Example despite unchecked sibling" ok 0 0

# Rows 36 to 41 were added after the change was checked before archiving (tasks 4.1).
newrepo l-sub-md-and-code-source; put notes.md '# spec-example: cap / alpha table'; put scripts/test.sh '# no marker here'; commit >/dev/null; MD_CODE_SUB="$REPO"
submodule_repo l-sub-md-match-blob-missing "$MD_CODE_SUB" tests/sub || setup_failed "create md-match fixture"
remove_submodule_object HEAD:scripts/test.sh
git -C "$REPO/tests/sub" cat-file -e HEAD:notes.md || setup_failed "the .md file with the marker must remain readable"
links_case "submodule row 36: marker only in a .md file, another blob absent" error 0 2
submodule_reason 36 tests/sub 'its recorded commit could not be read'

submodule_repo l-sub-top-elsewhere "$SUB" tests/sub || setup_failed "create other-top fixture"
git -C "$REPO/tests/sub" config core.worktree "$REPO/tests" || setup_failed "point the submodule's working tree at its parent directory"
REPORTED_TOP=$(git -C "$REPO/tests/sub" rev-parse --show-toplevel) || setup_failed "git must still open the submodule"
refute "links: submodule row 37 — git names another directory as the top" test "$(cd "$REPORTED_TOP" && pwd -P)" = "$(cd "$REPO/tests/sub" && pwd -P)"
links_case "submodule row 37: git names another directory as the top" error 0 2
submodule_reason 37 tests/sub 'not checked out'

submodule_repo l-sub-path-order "$NESTED_SUB" a || setup_failed "create path-order fixture"   # a is checked out, a/inner is not
record_gitlink a-b "$MISSING_COMMIT"
# The walk meets a/inner (inside a) before a-b; the reason names them in the order of their paths, a-b first.
links_case "submodule row 38: two unsearchable submodules, path order" error 0 2
assert_eq "links: submodule row 38 — named in the order of their paths" \
  "cannot decide whether the Example 'cap / alpha table' has a marker: submodule a-b: not checked out; submodule a/inner: not checked out" \
  "$(printf '%s' "$OUT" | field reason)"

example_repo l-sub-dot
INSIDE_TREE=$(printf '160000 commit %s\tinside\n' "$MISSING_COMMIT" | git -C "$REPO" mktree) || setup_failed "build tree under the dot component"
git -C "$REPO" ls-tree HEAD > "$WORK/dot-root-tree" || setup_failed "read root tree"
printf '040000 tree %s\t.\n' "$INSIDE_TREE" >> "$WORK/dot-root-tree" || setup_failed "append dot component"
DOT_TREE=$(git -C "$REPO" mktree < "$WORK/dot-root-tree") || setup_failed "build dot-component tree"
DOT_COMMIT=$(git -C "$REPO" commit-tree "$DOT_TREE" -p HEAD -m dot-component) || setup_failed "commit dot-component tree"
git -C "$REPO" update-ref HEAD "$DOT_COMMIT" || setup_failed "select dot-component tree"
links_case "submodule row 39: a '.' component in a recorded path" error 0 2
submodule_reason 39 ./inside 'path leaves the repository'

submodule_repo l-sub-git-env "$SUB" tests/sub || setup_failed "create inherited-environment fixture"
GIT_DIR="$REPO/.git" GIT_WORK_TREE="$REPO" GIT_INDEX_FILE="$REPO/.git/index" GIT_OBJECT_DIRECTORY="$REPO/.git/objects" \
  GIT_ALTERNATE_OBJECT_DIRECTORIES="$REPO/.git/objects" GIT_COMMON_DIR="$REPO/.git" \
  links_case "submodule row 40: six inherited git variables name the main repository" ok 0 0

submodule_repo l-sub-alternates "$EMPTY_SUB" tests/sub || setup_failed "create inherited-alternates fixture"
SUB_COMMIT=$(git -C "$SUB" rev-parse HEAD) || setup_failed "read the commit that holds the marker"
record_gitlink tests/sub "$SUB_COMMIT"   # a commit that this checkout's object store does not hold
if git -C "$REPO/tests/sub" cat-file -e "$SUB_COMMIT^{commit}" 2>/dev/null; then setup_failed "the checkout unexpectedly holds the recorded commit"; fi
GIT_ALTERNATE_OBJECT_DIRECTORIES="$SUB/.git/objects" git -C "$REPO/tests/sub" cat-file -e "$SUB_COMMIT^{commit}" || setup_failed "the inherited object store must hold the recorded commit"
GIT_ALTERNATE_OBJECT_DIRECTORIES="$SUB/.git/objects" links_case "submodule row 41: an inherited object store holds the recorded commit" error 0 2
submodule_reason 41 tests/sub "recorded commit ${SUB_COMMIT:0:12} is not in its object store"

# Rows 42 and 43: an unreadable outer blob does not hide a complete inner checkout.
nested_missing_blob_repo() { # name inner-source
  newrepo "$1-source" || setup_failed "create outer source"
  put README 'unrelated outer content' || setup_failed "write unrelated outer file"
  git -C "$REPO" -c protocol.file.allow=always submodule add -q "$2" inner || setup_failed "add inner source"
  commit >/dev/null || setup_failed "commit outer source"
  local source="$REPO"
  submodule_repo "$1" "$source" tests/sub || setup_failed "create nested fixture"
  git -C "$REPO" -c protocol.file.allow=always submodule update -q --init --recursive || setup_failed "check out inner submodule"
  remove_submodule_object HEAD:README || setup_failed "remove unrelated outer blob"
  git -C "$REPO/tests/sub" ls-tree -r HEAD >/dev/null || setup_failed "outer tree must remain readable"
  [ -e "$REPO/tests/sub/inner/.git" ] || setup_failed "inner submodule must be checked out"
  local inner_top inner_directory inner_missing
  inner_top=$(git -C "$REPO/tests/sub/inner" rev-parse --show-toplevel) || setup_failed "read inner checkout top"
  inner_top=$(cd "$inner_top" && pwd -P) || setup_failed "resolve inner checkout top"
  inner_directory=$(cd "$REPO/tests/sub/inner" && pwd -P) || setup_failed "resolve inner directory"
  [ "$inner_top" = "$inner_directory" ] || setup_failed "inner must be its own checkout"
  inner_missing=$(git -C "$REPO/tests/sub/inner" rev-list --objects --no-walk --missing=print HEAD) || setup_failed "read inner objects"
  if printf '%s\n' "$inner_missing" | grep -q '^?'; then setup_failed "inner checkout lacks an object"; fi
}
nested_missing_blob_repo l-sub-inner-marker-outer-missing "$SUB" || setup_failed "create row 42"
links_case "submodule row 42: inner marker, unrelated outer blob absent" ok 0 0

nested_missing_blob_repo l-sub-inner-empty-outer-missing "$EMPTY_SUB" || setup_failed "create row 43"
links_case "submodule row 43: no marker, unrelated outer blob absent" error 0 2
submodule_reason 43 tests/sub 'its recorded commit could not be read'

submodule_repo l-sub-unchecked-before-marker "$SUB" tests/b || setup_failed "create row 44"
record_gitlink tests/a "$MISSING_COMMIT" || setup_failed "record unchecked earlier sibling"
links_case "submodule row 44: unchecked sibling precedes the marker" ok 0 0

newrepo l-sub-marker-missing-source || setup_failed "create row 45 source"
put scripts/test.sh '# spec-example: cap / alpha table' || setup_failed "write submodule marker"
put README 'unrelated content' || setup_failed "write unrelated file"
commit >/dev/null || setup_failed "commit row 45 source"
MARKER_MISSING_SUB="$REPO"
submodule_repo l-sub-marker-blob-missing "$MARKER_MISSING_SUB" tests/sub || setup_failed "create row 45"
remove_submodule_object HEAD:README || setup_failed "remove unrelated blob"
git -C "$REPO/tests/sub" cat-file -e HEAD:scripts/test.sh || setup_failed "marker blob must remain readable"
links_case "submodule row 45: marker counts despite another missing blob" ok 0 0

submodule_repo l-sub-trace "$EMPTY_SUB" tests/sub || setup_failed "create row 46"
links_case "submodule row 46: no marker, trace-free control" missing 1 1
TRACE_CONTROL_OUT="$OUT"; TRACE_CONTROL_RC="$RC"
GIT_TRACE=1 links_case "submodule row 46: no marker, GIT_TRACE=1" missing 1 1
assert_eq "links: submodule row 46 — trace does not change JSON" "$TRACE_CONTROL_OUT" "$OUT"
assert_exit "links: submodule row 46 — trace does not change exit" "$TRACE_CONTROL_RC" "$RC"

mkdir -p "$WORK/gitversion-bin" || setup_failed "create version git directory"
cat > "$WORK/gitversion-bin/git" <<'EOF' || setup_failed "write version git"
#!/bin/sh
printf '%s\n' "$*" >> "$GIT_CALL_LOG" || exit 1
case "$1" in
  version|--version) printf 'git version %s\n' "$TEST_GIT_VERSION"; exit 0 ;;
esac
exec "$REAL_GIT" "$@"
EOF
chmod u+x "$WORK/gitversion-bin/git" || setup_failed "make version git executable"
submodule_repo l-sub-old-git "$SUB" tests/sub || setup_failed "create row 47"
: > "$WORK/git-version.log" || setup_failed "clear version git log"
GIT_CALL_LOG="$WORK/git-version.log" REAL_GIT="$GIT" TEST_GIT_VERSION=2.44.0 PATH="$WORK/gitversion-bin:$PATH" \
  links_case "submodule row 47: git 2.44, marker only in submodule" error 0 2
submodule_reason 47 tests/sub 'git is older than 2.45'
refute_grep "links: submodule row 47 — no git call in the submodule" "$(basename "$REPO")/tests/sub " "$(cat "$WORK/git-version.log")"
: > "$WORK/git-version.log" || setup_failed "clear version git log for control"
GIT_CALL_LOG="$WORK/git-version.log" REAL_GIT="$GIT" TEST_GIT_VERSION=2.45.0 PATH="$WORK/gitversion-bin:$PATH" \
  links_case "submodule row 47: git 2.45 control" ok 0 0
# Added before archiving (tasks 4.1): a version that cannot be read counts as older.
: > "$WORK/git-version.log" || setup_failed "clear version git log for unreadable version"
GIT_CALL_LOG="$WORK/git-version.log" REAL_GIT="$GIT" TEST_GIT_VERSION=unreadable PATH="$WORK/gitversion-bin:$PATH" \
  links_case "submodule row 47: a git version that cannot be read" error 0 2
submodule_reason 47 tests/sub 'git is older than 2.45'
refute_grep "links: submodule row 47 — no git call in the submodule (unreadable version)" "$(basename "$REPO")/tests/sub " "$(cat "$WORK/git-version.log")"

main_marker || setup_failed "add row 48 main marker"
: > "$WORK/git-version.log" || setup_failed "clear version git log for main marker"
GIT_CALL_LOG="$WORK/git-version.log" REAL_GIT="$GIT" TEST_GIT_VERSION=2.44.0 PATH="$WORK/gitversion-bin:$PATH" \
  links_case "submodule row 48: git 2.44, main marker" ok 0 0
refute_grep "links: submodule row 48 — no git call in the submodule" "$(basename "$REPO")/tests/sub " "$(cat "$WORK/git-version.log")"
refute_grep_re "links: submodule row 48 — no version check" '^(version|--version)$' "$(cat "$WORK/git-version.log")"

# Row 49: the object store holds the content of a file, but damaged: bytes that are not a compressed object.
# rev-list lists the object as present, opening it fails, and the search ends with a code other than 0 or 1. (Row 54
# is the case that only the exit code shows.)
submodule_repo l-sub-damaged-blob "$EMPTY_SUB" tests/sub || setup_failed "create row 49"
remove_submodule_object HEAD:scripts/test.sh || setup_failed "remove the blob before replacing it"
DAMAGED=$(git -C "$REPO/tests/sub" rev-parse HEAD:scripts/test.sh) || setup_failed "read the damaged blob id"
DAMAGED_DIR="$(git -C "$REPO/tests/sub" rev-parse --absolute-git-dir)/objects/${DAMAGED:0:2}" || setup_failed "locate the damaged blob"
mkdir -p "$DAMAGED_DIR" || setup_failed "create the object directory"
printf 'this is not a compressed object' > "$DAMAGED_DIR/${DAMAGED:2}" || setup_failed "write the damaged blob"
LACKING=$(git -C "$REPO/tests/sub" rev-list --objects --no-walk --missing=print HEAD) || setup_failed "ask which objects are lacking"
if printf '%s\n' "$LACKING" | grep -q '^?'; then setup_failed "the damaged blob must count as present"; fi
# The row is about a search that fails (#559): check that it does, as rows 52 and 54 do
git -C "$REPO/tests/sub" grep --no-recurse-submodules -q -F -e 'spec-example: cap / alpha table' HEAD -- . >/dev/null 2>&1
[ "$?" -gt 1 ] || setup_failed "the search of row 49 must end with a code other than 0 or 1"
links_case "submodule row 49: no marker, a damaged blob" error 0 2
submodule_reason 49 tests/sub 'its recorded commit could not be read'

# Row 50: the object that holds the marker's file is present but empty. git lists it as present. What the search
# does then depends on the version of git. Measured: git 2.54.0 and 2.55.0 skip the file and still end with 0 or 1,
# so that only opening the object shows that the file was not read; git 2.56.0 ends the search itself with 128, and
# the row then takes the path of row 49. The answer is the same in both cases, and it is checked in both.
submodule_repo l-sub-empty-object "$SUB" tests/sub || setup_failed "create row 50"
remove_submodule_object HEAD:scripts/test.sh || setup_failed "remove the marker blob before emptying it"
EMPTY_OID=$(git -C "$REPO/tests/sub" rev-parse HEAD:scripts/test.sh) || setup_failed "read the emptied blob id"
EMPTY_DIR="$(git -C "$REPO/tests/sub" rev-parse --absolute-git-dir)/objects/${EMPTY_OID:0:2}" || setup_failed "locate the emptied blob"
mkdir -p "$EMPTY_DIR" || setup_failed "create the object directory of row 50"
: > "$EMPTY_DIR/${EMPTY_OID:2}" || setup_failed "write the empty object file"
LACKING=$(git -C "$REPO/tests/sub" rev-list --objects --no-walk --missing=print HEAD) || setup_failed "ask which objects row 50 lacks"
if printf '%s\n' "$LACKING" | grep -q '^?'; then setup_failed "the empty object must be listed as present"; fi
git -C "$REPO/tests/sub" grep --no-recurse-submodules -q -F -e 'spec-example: cap / alpha table' HEAD -- . >/dev/null 2>&1
EMPTY_SEARCH=$?
if [ "$EMPTY_SEARCH" -gt 1 ]; then
  echo "  ~ note: this git ends the search of an empty object with exit code $EMPTY_SEARCH, row 50 takes the path of row 49"
fi
links_case "submodule row 50: the marker's object is present but empty" error 0 2
submodule_reason 50 tests/sub 'its recorded commit could not be read'

# Row 51: a complete submodule with a file whose name holds a carriage return followed by a question mark.
newrepo l-sub-cr-source || setup_failed "create row 51 source"
put scripts/test.sh '# no marker' || setup_failed "write row 51 file"
put "$(printf 'a\r?b')" 'content' || setup_failed "write the file with a carriage return in its name"
commit >/dev/null || setup_failed "commit row 51 source"
CR_SOURCE="$REPO"
submodule_repo l-sub-cr-name "$CR_SOURCE" tests/sub || setup_failed "create row 51"
git -C "$REPO/tests/sub" rev-list --objects --no-walk HEAD | LC_ALL=C grep -q "$(printf 'a\r')?b" \
  || setup_failed "the name with a carriage return is not in the recorded commit"
links_case "submodule row 51: a file name with a carriage return and a question mark" missing 1 1

# Row 52: the search of the submodule ends early (a damaged object) although the marker is in that submodule.
# What the search printed before it ended depends on its worker threads, so that output is not used.
newrepo l-sub-dies-source || setup_failed "create row 52 source"
put a/test.sh '# spec-example: cap / alpha table' || setup_failed "write row 52 marker"
put z/data.txt 'to be damaged' || setup_failed "write row 52 data file"
commit >/dev/null || setup_failed "commit row 52 source"
DIES_SOURCE="$REPO"
submodule_repo l-sub-search-dies "$DIES_SOURCE" tests/sub || setup_failed "create row 52"
remove_submodule_object HEAD:z/data.txt || setup_failed "remove the data blob before replacing it"
DIES_OID=$(git -C "$REPO/tests/sub" rev-parse HEAD:z/data.txt) || setup_failed "read the damaged blob id of row 52"
DIES_DIR="$(git -C "$REPO/tests/sub" rev-parse --absolute-git-dir)/objects/${DIES_OID:0:2}" || setup_failed "locate the damaged blob of row 52"
mkdir -p "$DIES_DIR" || setup_failed "create the object directory of row 52"
printf 'this is not a compressed object' > "$DIES_DIR/${DIES_OID:2}" || setup_failed "write the damaged blob of row 52"
git -C "$REPO/tests/sub" grep --no-recurse-submodules -q -F -e 'spec-example: cap / alpha table' HEAD -- . >/dev/null 2>&1
[ "$?" -gt 1 ] || setup_failed "the search of row 52 must end with a code other than 0 or 1"
for run_number in 1 2 3; do
  links_case "submodule row 52: the search ends early, marker in the same submodule (run $run_number)" error 0 2
  submodule_reason 52 tests/sub 'its recorded commit could not be read'
done

# Row 53: the outer submodule lacks a tree below the top of its recorded commit. Its trees cannot all be listed,
# so the submodules inside it are unknown, although the top tree shows the inner one.
newrepo l-sub-outer-subtree-source || setup_failed "create row 53 outer source"
put zdir/file 'unrelated outer content' || setup_failed "write row 53 outer file"
git -C "$REPO" -c protocol.file.allow=always submodule add -q "$SUB" inner || setup_failed "add row 53 inner source"
commit >/dev/null || setup_failed "commit row 53 outer source"
SUBTREE_SOURCE="$REPO"
submodule_repo l-sub-outer-subtree-missing "$SUBTREE_SOURCE" tests/sub || setup_failed "create row 53"
git -C "$REPO" -c protocol.file.allow=always submodule update -q --init --recursive || setup_failed "check out row 53 inner submodule"
remove_submodule_object HEAD:zdir || setup_failed "remove the outer subtree"
git -C "$REPO/tests/sub" ls-tree HEAD | grep -q "$(printf '\t')inner\$" || setup_failed "the top tree must still show the inner submodule"
if git -C "$REPO/tests/sub" ls-tree -r HEAD >/dev/null 2>&1; then setup_failed "the full listing of row 53 must fail"; fi
[ -e "$REPO/tests/sub/inner/.git" ] || setup_failed "row 53 inner submodule must be checked out"
links_case "submodule row 53: the outer one lacks a subtree, marker in the inner one" error 0 2
submodule_reason 53 tests/sub 'its recorded commit could not be read'

# Row 54: the content of one file is damaged in its body. git lists the object and can open it, so nothing is
# lacking; only the exit code of the search shows that the recorded commit could not be read.
# The file is large enough that git reads its header without reaching the end of the compressed stream.
newrepo l-sub-body-source || setup_failed "create row 54 source"
put scripts/test.sh '# no marker' || setup_failed "write row 54 file"
"$PY" -c 'import sys
open(sys.argv[1], "w").write("".join("line %06d of an unrelated file\n" % i for i in range(4000)))' "$REPO/data.txt" || setup_failed "write the large file of row 54"
commit >/dev/null || setup_failed "commit row 54 source"
BODY_SOURCE="$REPO"
submodule_repo l-sub-body-damaged "$BODY_SOURCE" tests/sub || setup_failed "create row 54"
remove_submodule_object HEAD:data.txt || setup_failed "remove the blob of row 54 before rewriting it"
BODY_OID=$(git -C "$REPO/tests/sub" rev-parse HEAD:data.txt) || setup_failed "read the blob id of row 54"
[ "$(git -C "$REPO/tests/sub" hash-object -w "$BODY_SOURCE/data.txt")" = "$BODY_OID" ] || setup_failed "rewrite the blob of row 54 as a loose object"
BODY_FILE="$(git -C "$REPO/tests/sub" rev-parse --absolute-git-dir)/objects/${BODY_OID:0:2}/${BODY_OID:2}" || setup_failed "locate the blob of row 54"
"$PY" -c 'import os, sys
path = sys.argv[1]
data = bytearray(open(path, "rb").read())
data[-1] ^= 0xFF          # the last byte belongs to the checksum of the compressed stream
os.chmod(path, 0o644)
open(path, "wb").write(bytes(data))' "$BODY_FILE" || setup_failed "damage the body of the blob of row 54"
LACKING=$(git -C "$REPO/tests/sub" rev-list --objects --no-walk --missing=print HEAD) || setup_failed "ask which objects row 54 lacks"
if printf '%s\n' "$LACKING" | grep -q '^?'; then setup_failed "the damaged blob of row 54 must be listed as present"; fi
printf '%s\n' "$BODY_OID" | git -C "$REPO/tests/sub" cat-file --batch-check | grep -q " blob " || setup_failed "the damaged blob of row 54 must still be opened"
git -C "$REPO/tests/sub" grep --no-recurse-submodules -q -F -e 'spec-example: cap / alpha table' HEAD -- . >/dev/null 2>&1
[ "$?" -gt 1 ] || setup_failed "the search of row 54 must end with a code other than 0 or 1"
links_case "submodule row 54: no marker, an object that opens but cannot be read to its end" error 0 2
submodule_reason 54 tests/sub 'its recorded commit could not be read'

# Row 55: the recorded path runs through a symbolic link into the main repository's own git directory, where a
# clone that holds the recorded commit and the marker was placed by hand. That directory is one of the two that
# git names at the top directory (condition 2), so the path leaves the repository and git must not run there.
example_repo l-sub-gitdir-symlink
RECORDED=$(git -C "$SUB" rev-parse HEAD) || setup_failed "read the commit of row 55"
# Record the path before placing the symlink: update-index rejects a path through one.
record_gitlink lnk/planted "$RECORDED"
git clone -q "$SUB" "$REPO/.git/planted-area/planted" || setup_failed "clone into the git directory"
ln -s .git/planted-area "$REPO/lnk" || setup_failed "link into the git directory"
git -C "$REPO/lnk/planted" cat-file -e "$RECORDED^{commit}" || setup_failed "row 55: the planted clone must hold the recorded commit"
git -C "$REPO/lnk/planted" grep -q -F -e 'spec-example: cap / alpha table' "$RECORDED" -- . || setup_failed "row 55: the recorded commit must hold the marker"
[ "$(git -C "$REPO/.git/planted-area" rev-parse --is-inside-git-dir)" = true ] || setup_failed "row 55: the planted area must be inside the git directory"
[ "$(git -C "$REPO/.git/planted-area" rev-parse --is-inside-work-tree)" = false ] || setup_failed "row 55: the planted area must not be inside the working tree"
: > "$WORK/git-calls.log" || setup_failed "clear git call log for row 55"
GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 55: parent symlink into the main git directory" error 0 2
submodule_reason 55 lnk/planted 'path leaves the repository'
assert_grep "links: submodule row 55 — the logging git saw the main repository" "-C $REPO rev-parse" "$(cat "$WORK/git-calls.log")"
refute_grep "links: submodule row 55 — no git command ran in the planted directory" "lnk/planted" "$(cat "$WORK/git-calls.log")"

# Row 56: the command runs in a linked worktree whose top directory holds the main repository. The directory git
# names for this worktree is a private one; the clone was placed in the repository's own git directory, which git
# names as the common directory. Both are on the list of condition 2, so git must not run there.
example_repo l-sub-worktree-source
WT_MAIN="$REPO"; WT_TOP="$WORK/l-sub-worktree-top"
git -C "$WT_MAIN" worktree add -q -b side "$WT_TOP" HEAD || setup_failed "row 56: add the linked worktree"
mv "$WT_MAIN" "$WT_TOP/main" || setup_failed "row 56: move the main repository into the worktree"
git -C "$WT_TOP/main" worktree repair "$WT_TOP" >/dev/null 2>&1 || setup_failed "row 56: repair the worktree"
REPO="$WT_TOP"
RECORDED=$(git -C "$SUB" rev-parse HEAD) || setup_failed "read the commit of row 56"
# Record the path before placing the symlink: update-index rejects a path through one.
record_gitlink lnk/planted "$RECORDED"
git clone -q "$SUB" "$REPO/main/.git/planted-area/planted" || setup_failed "row 56: clone into the repository's git directory"
ln -s main/.git/planted-area "$REPO/lnk" || setup_failed "row 56: link into the repository's git directory"
WT_PRIVATE=$(cd "$(git -C "$REPO" rev-parse --absolute-git-dir)" && pwd -P) || setup_failed "row 56: read the git directory of the worktree"
WT_COMMON=$(cd "$REPO" && cd "$(git rev-parse --git-common-dir)" && pwd -P) || setup_failed "row 56: read the common git directory"
[ "$WT_COMMON" = "$(cd "$REPO/main/.git" && pwd -P)" ] || setup_failed "row 56: the common git directory must be the main repository's"
[ "$WT_PRIVATE" != "$WT_COMMON" ] || setup_failed "row 56: the two directories git names must differ"
git -C "$REPO/lnk/planted" cat-file -e "$RECORDED^{commit}" || setup_failed "row 56: the planted clone must hold the recorded commit"
git -C "$REPO/lnk/planted" grep -q -F -e 'spec-example: cap / alpha table' "$RECORDED" -- . || setup_failed "row 56: the recorded commit must hold the marker"
[ "$(git -C "$REPO/main/.git/planted-area" rev-parse --is-inside-git-dir)" = true ] || setup_failed "row 56: the planted area must be inside a git directory"
[ "$(git -C "$REPO/main/.git/planted-area" rev-parse --is-inside-work-tree)" = false ] || setup_failed "row 56: the planted area must not be inside a working tree"
: > "$WORK/git-calls.log" || setup_failed "clear git call log for row 56"
GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 56: linked worktree that holds the main repository" error 0 2
submodule_reason 56 lnk/planted 'path leaves the repository'
assert_grep "links: submodule row 56 — the logging git saw the worktree" "-C $REPO rev-parse" "$(cat "$WORK/git-calls.log")"
refute_grep "links: submodule row 56 — no git command ran in the planted directory" "lnk/planted" "$(cat "$WORK/git-calls.log")"
# Added before archiving (tasks 4.1), on the input of row 56; no row states it. An answer of git that names no
# directory is not taken for one: joined to the top directory, an empty answer would be the top directory, which
# is never compared, and the planted directory would be searched. With a git that prints nothing when asked for
# the common directory, the run ends in error and git is not run in the planted directory. (The same line of the
# script reads both answers. An empty answer to the other question changes no result on the inputs here: the
# directory it would have named is the common directory or lies under it, and the common directory still matches.)
mkdir -p "$WORK/gitsilent-bin" || setup_failed "create the directory of the silent git"
cat > "$WORK/gitsilent-bin/git" <<'EOF' || setup_failed "write the silent git"
#!/bin/sh
printf '%s\n' "$*" >> "$GIT_CALL_LOG" || exit 1
case " $* " in
  *" rev-parse --git-common-dir "*) exit 0 ;;
esac
exec "$REAL_GIT" "$@"
EOF
chmod u+x "$WORK/gitsilent-bin/git" || setup_failed "make the silent git executable"
: > "$WORK/git-calls.log" || setup_failed "clear git call log for the silent git"
GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitsilent-bin:$PATH" links_case "git names no common directory (input of row 56)" error 0 2
assert_grep "links: git names no common directory — the silent git was asked for it" "rev-parse --git-common-dir" "$(cat "$WORK/git-calls.log")"
refute_grep "links: git names no common directory — no git command ran in the planted directory" "lnk/planted" "$(cat "$WORK/git-calls.log")"

# Row 57: the list of condition 2 is closed, and no git directory of a submodule is added to it. The outer
# submodule is a plain clone, so its `.git` is a directory, which is neither of the two nor under one of them; a
# link inside the submodule leads into that directory, where a clone that holds the marker was placed by hand.
# The inner path is searched.
newrepo l-sub-own-gitdir-outer-source
git -C "$REPO" update-index --add --cacheinfo "160000,$RECORDED,l/inner" || setup_failed "row 57: record the inner gitlink"
git -C "$REPO" commit -q -m inner-gitlink || setup_failed "row 57: commit the inner gitlink"
OUTER_SOURCE="$REPO"
OUTER_RECORDED=$(git -C "$OUTER_SOURCE" rev-parse HEAD) || setup_failed "row 57: read the commit of the outer submodule"
example_repo l-sub-own-gitdir
git clone -q "$OUTER_SOURCE" "$REPO/outer" || setup_failed "row 57: clone the outer submodule"
record_gitlink outer "$OUTER_RECORDED"
{ [ -d "$REPO/outer/.git" ] && [ ! -L "$REPO/outer/.git" ]; } || setup_failed "row 57: the .git entry of the outer submodule must be a directory"
rm -rf "$REPO/outer/l" || setup_failed "row 57: remove the checked-out inner path"
git clone -q "$SUB" "$REPO/outer/.git/planted-area/inner" || setup_failed "row 57: clone into the git directory of the outer submodule"
ln -s .git/planted-area "$REPO/outer/l" || setup_failed "row 57: link into the git directory of the outer submodule"
git -C "$REPO/outer/l/inner" cat-file -e "$RECORDED^{commit}" || setup_failed "row 57: the planted clone must hold the recorded commit"
git -C "$REPO/outer/l/inner" grep -q -F -e 'spec-example: cap / alpha table' "$RECORDED" -- . || setup_failed "row 57: the recorded commit must hold the marker"
[ "$(git -C "$REPO/outer/.git/planted-area" rev-parse --is-inside-git-dir)" = true ] || setup_failed "row 57: the planted area must be inside the git directory of the outer submodule"
: > "$WORK/git-calls.log" || setup_failed "clear git call log for row 57"
GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 57: link into the git directory of a submodule" ok 0 0
assert_grep "links: submodule row 57 — git searched the directory inside the git directory of the submodule" "$(basename "$REPO")/outer/l/inner grep " "$(cat "$WORK/git-calls.log")"
# Control: the answer comes from that directory alone. Without the planted clone the inner path cannot be searched.
rm -rf "$REPO/outer/.git/planted-area/inner" || setup_failed "row 57: remove the planted clone"
links_case "submodule row 57: control without the planted clone" error 0 2
submodule_reason 57 outer/l/inner 'not checked out'

# Row 58: the top directory is not compared with the two directories of condition 2. Here the git directory of the
# main repository was made apart and the top directory lies inside it; the submodule under the top directory is
# searched as usual.
INSIDE="$WORK/l-sub-top-inside-gitdir"
mkdir -p "$INSIDE" || setup_failed "row 58: create the parent directory"
git_fixture_init "$INSIDE/gd/top" -b main --separate-git-dir="$INSIDE/gd"   # a repository whose top directory lies inside its git directory
REPO="$INSIDE/gd/top"
git -C "$REPO" commit -q --allow-empty -m init || setup_failed "row 58: commit the empty repository"
put openspec/specs/cap/spec.md "$(spec "$(req Base)")" || setup_failed "row 58: write the base spec"
BASE=$(commit base) || setup_failed "row 58: commit the base spec"
put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")" || setup_failed "row 58: write the Example"
git -C "$REPO" -c protocol.file.allow=always submodule add -q "$SUB" tests/sub || setup_failed "row 58: add the submodule"
commit example >/dev/null || setup_failed "row 58: commit the Example"
[ "$(git -C "$REPO" rev-parse --is-inside-work-tree)" = true ] || setup_failed "row 58: git must report the top directory as inside the working tree"
# Asked of the file system, not of `git rev-parse --is-inside-git-dir`: for this layout git 2.55 answers true and
# git 2.54 answers false, and the row states where the top directory lies, not what that option prints.
ROW58_GD=$(cd "$(git -C "$REPO" rev-parse --absolute-git-dir)" && pwd -P) || setup_failed "row 58: read the git directory"
case "$(cd "$REPO" && pwd -P)/" in
  "$ROW58_GD"/*) ;;
  *) setup_failed "row 58: the top directory must lie inside the git directory" ;;
esac
: > "$WORK/git-calls.log" || setup_failed "clear git call log for row 58"
GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 58: top directory inside the main git directory" ok 0 0
assert_grep "links: submodule row 58 — git searched the submodule under the top directory" "$(basename "$REPO")/tests/sub grep " "$(cat "$WORK/git-calls.log")"

# Row 59: a directory that resolves to the top directory itself meets condition 2. The head records, at a path
# that a link leads back to the top directory, an earlier commit of the main repository that holds the marker; the
# files of the head do not hold it.
linked_repo l-sub-back-to-top
put scripts/test.sh '# spec-example: cap / alpha table' || setup_failed "row 59: write the marker"
EARLIER=$(commit marker) || setup_failed "row 59: commit the marker"
git -C "$REPO" rm -q scripts/test.sh || setup_failed "row 59: remove the marker"
put openspec/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")" || setup_failed "row 59: write the Example"
commit example >/dev/null || setup_failed "row 59: commit the Example"
BACK="out/$(basename "$REPO")"
record_gitlink "$BACK" "$EARLIER"
ln -s .. "$REPO/out" || setup_failed "row 59: link back to the parent directory"
[ "$(cd "$REPO/$BACK" && pwd -P)" = "$(cd "$REPO" && pwd -P)" ] || setup_failed "row 59: the recorded path must resolve to the top directory"
if git -C "$REPO" grep -q -F -e 'spec-example: cap / alpha table' HEAD -- scripts; then setup_failed "row 59: the files of the head must not hold the marker"; fi
git -C "$REPO" grep -q -F -e 'spec-example: cap / alpha table' "$EARLIER" -- scripts || setup_failed "row 59: the earlier commit must hold the marker"
: > "$WORK/git-calls.log" || setup_failed "clear git call log for row 59"
GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 59: recorded path that resolves to the top directory" ok 0 0
assert_grep "links: submodule row 59 — git searched at the recorded path" "$(basename "$REPO")/$BACK grep " "$(cat "$WORK/git-calls.log")"
assert_grep "links: submodule row 59 — the commit searched there is the recorded one" "$EARLIER -- ." "$(cat "$WORK/git-calls.log")"

# Rows 60 to 64 need two spellings of one directory: a path written in another letter case, on a volume that does
# not distinguish letter case. A volume that does has no second spelling that an ordinary user can make, and the
# five rows are not run there.
mkdir "$WORK/CaseProbe" || setup_failed "create the directory that probes letter case"
if [ -d "$WORK/caseprobe" ]; then
  other_case() { # path — the same path with its last component in the other letter case
    printf '%s/%s' "$(dirname "$1")" "$(basename "$1" | tr 'a-z' 'A-Z')"
  }

  # Row 60: the submodule is checked out inside the working tree and its recorded path runs through a symbolic
  # link whose target names the top directory in another letter case. The resolved path keeps that spelling; the
  # directory it names lies under the top directory, and git names it by its name on disk (conditions 2 and 5).
  example_repo l-sub-case-link
  RECORDED=$(git -C "$SUB" rev-parse HEAD) || setup_failed "read the commit of row 60"
  # Record the path before placing the symlink: update-index rejects a path through one.
  record_gitlink alias/sub "$RECORDED"
  mkdir "$REPO/actual" || setup_failed "row 60: create the directory that holds the submodule"
  git clone -q "$SUB" "$REPO/actual/sub" || setup_failed "row 60: clone the submodule into the working tree"
  SPELLED=$(other_case "$REPO")
  [ "$SPELLED" != "$REPO" ] || setup_failed "row 60: the second spelling must differ from the first"
  [ "$SPELLED" -ef "$REPO" ] || setup_failed "row 60: the second spelling must name the top directory"
  ln -s "$SPELLED/actual" "$REPO/alias" || setup_failed "row 60: link through the second spelling"
  git -C "$REPO/alias/sub" grep -q -F -e 'spec-example: cap / alpha table' "$RECORDED" -- . || setup_failed "row 60: the recorded commit must hold the marker"
  : > "$WORK/git-calls.log" || setup_failed "clear git call log for row 60"
  GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 60: link whose target names the top directory in another letter case" ok 0 0
  assert_grep "links: submodule row 60 — git searched at the recorded path" "$(basename "$REPO")/alias/sub grep " "$(cat "$WORK/git-calls.log")"
  # The same input with the target written through the data volume of macOS, where that path names the fixture.
  DATA_SPELLED="/System/Volumes/Data$(cd "$REPO" && pwd -P)"
  if [ "$DATA_SPELLED" -ef "$REPO" ]; then
    rm "$REPO/alias" || setup_failed "row 60: remove the link"
    ln -s "$DATA_SPELLED/actual" "$REPO/alias" || setup_failed "row 60: link through the data volume"
    links_case "submodule row 60: the same link written through the data volume" ok 0 0
  else
    echo "  ~ skipped: /System/Volumes/Data does not name the fixtures here, the second form of row 60 was not run"
  fi

  # Row 61: the tree records the path tests/sub and the directory on disk is named Tests/sub (as after a rename by
  # letter case upstream and a pull). Git, run there, names the directory as it is named on disk: the same
  # directory as the one the recorded path names, under another name (condition 5).
  example_repo l-sub-case-recorded
  RECORDED=$(git -C "$SUB" rev-parse HEAD) || setup_failed "read the commit of row 61"
  record_gitlink tests/sub "$RECORDED"
  mkdir "$REPO/Tests" || setup_failed "row 61: create the directory named Tests"
  git clone -q "$SUB" "$REPO/Tests/sub" || setup_failed "row 61: clone the submodule"
  case "$(git -C "$REPO/tests/sub" rev-parse --show-toplevel)" in
    */Tests/sub) ;;
    *) setup_failed "row 61: git must name the directory as it is named on disk" ;;
  esac
  : > "$WORK/git-calls.log" || setup_failed "clear git call log for row 61"
  GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 61: recorded path and directory on disk differ in letter case only" ok 0 0
  assert_grep "links: submodule row 61 — git searched at the recorded path" "$(basename "$REPO")/tests/sub grep " "$(cat "$WORK/git-calls.log")"

  # Row 62: the link leads to a directory outside the top directory, and its target names that directory in
  # another letter case. Going up from it the top directory is not met, so git is asked nothing about it.
  example_repo l-sub-case-outside
  RECORDED=$(git -C "$SUB" rev-parse HEAD) || setup_failed "read the commit of row 62"
  record_gitlink alias/sub "$RECORDED"
  OUTSIDE="$WORK/l-sub-case-outside-target"
  mkdir "$OUTSIDE" || setup_failed "row 62: create the outside directory"
  git clone -q "$SUB" "$OUTSIDE/sub" || setup_failed "row 62: clone outside the top directory"
  SPELLED=$(other_case "$OUTSIDE")
  [ "$SPELLED" -ef "$OUTSIDE" ] || setup_failed "row 62: the second spelling must name the outside directory"
  ln -s "$SPELLED" "$REPO/alias" || setup_failed "row 62: link to the outside directory"
  git -C "$REPO/alias/sub" grep -q -F -e 'spec-example: cap / alpha table' "$RECORDED" -- . || setup_failed "row 62: the outside clone must hold the marker"
  : > "$WORK/git-calls.log" || setup_failed "clear git call log for row 62"
  GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 62: link to a directory outside the top directory, named in another letter case" error 0 2
  submodule_reason 62 alias/sub 'path leaves the repository'
  refute_grep "links: submodule row 62 — no git command ran in the outside directory" "alias/sub" "$(cat "$WORK/git-calls.log")"
  refute_grep "links: submodule row 62 — git was not asked for the two directories" "rev-parse --absolute-git-dir" "$(cat "$WORK/git-calls.log")"

  # Row 63: the input of row 55, with the link's target naming the top directory in another letter case. The
  # top directory is met on the way up, and the main git directory is passed before it: the refusal comes from
  # the comparison with the two directories, for which git is asked, not from the spelling of the path.
  example_repo l-sub-case-gitdir
  RECORDED=$(git -C "$SUB" rev-parse HEAD) || setup_failed "read the commit of row 63"
  record_gitlink lnk/planted "$RECORDED"
  git clone -q "$SUB" "$REPO/.git/planted-area/planted" || setup_failed "row 63: clone into the git directory"
  SPELLED=$(other_case "$REPO")
  [ "$SPELLED" -ef "$REPO" ] || setup_failed "row 63: the second spelling must name the top directory"
  ln -s "$SPELLED/.git/planted-area" "$REPO/lnk" || setup_failed "row 63: link into the git directory"
  git -C "$REPO/lnk/planted" cat-file -e "$RECORDED^{commit}" || setup_failed "row 63: the planted clone must hold the recorded commit"
  git -C "$REPO/lnk/planted" grep -q -F -e 'spec-example: cap / alpha table' "$RECORDED" -- . || setup_failed "row 63: the recorded commit must hold the marker"
  : > "$WORK/git-calls.log" || setup_failed "clear git call log for row 63"
  GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 63: link into the main git directory through another letter case of the top directory" error 0 2
  submodule_reason 63 lnk/planted 'path leaves the repository'
  refute_grep "links: submodule row 63 — no git command ran in the planted directory" "lnk/planted" "$(cat "$WORK/git-calls.log")"
  assert_grep "links: submodule row 63 — git was asked for the two directories" "rev-parse --absolute-git-dir" "$(cat "$WORK/git-calls.log")"

  # Row 64: the recorded path names the spec directory in another letter case, so the submodule's directory lies
  # in the spec directory although its name is not under `openspec/`. It is not searched, and it is not one that
  # could not be searched: the answer is the one of row 15.
  example_repo l-sub-case-spec
  RECORDED=$(git -C "$SUB" rev-parse HEAD) || setup_failed "read the commit of row 64"
  record_gitlink OPENSPEC/vendor/sub "$RECORDED"
  mkdir -p "$REPO/openspec/vendor" || setup_failed "row 64: create the directory under the spec directory"
  git clone -q "$SUB" "$REPO/openspec/vendor/sub" || setup_failed "row 64: clone into the spec directory"
  [ "$REPO/OPENSPEC/vendor/sub" -ef "$REPO/openspec/vendor/sub" ] || setup_failed "row 64: the recorded path must name the clone"
  git -C "$REPO" ls-tree -r --name-only HEAD | grep -q '^OPENSPEC/vendor/sub$' || setup_failed "row 64: the tree must record the path in the other letter case"
  git -C "$REPO/OPENSPEC/vendor/sub" grep -q -F -e 'spec-example: cap / alpha table' "$RECORDED" -- . || setup_failed "row 64: the recorded commit must hold the marker"
  : > "$WORK/git-calls.log" || setup_failed "clear git call log for row 64"
  GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 64: recorded path names the spec directory in another letter case" missing 1 1
  refute_grep "links: submodule row 64 — no git command ran in that directory" "vendor/sub" "$(cat "$WORK/git-calls.log")"
else
  echo "  ~ skipped: this volume distinguishes letter case, submodule rows 60 to 64 were not run"
fi

# Row 65: the submodule is checked out under the spec directory and its recorded path reaches it through a
# symbolic link in the working tree, so its name is not under `openspec/`. Its directory lies in the spec
# directory: it is not searched, and it is not one that could not be searched.
example_repo l-sub-link-into-spec
RECORDED=$(git -C "$SUB" rev-parse HEAD) || setup_failed "read the commit of row 65"
# Record the path before placing the symlink: update-index rejects a path through one.
record_gitlink lnk/sub "$RECORDED"
mkdir -p "$REPO/openspec/vendor" || setup_failed "row 65: create the directory under the spec directory"
git clone -q "$SUB" "$REPO/openspec/vendor/sub" || setup_failed "row 65: clone into the spec directory"
ln -s openspec/vendor "$REPO/lnk" || setup_failed "row 65: link into the spec directory"
git -C "$REPO/lnk/sub" grep -q -F -e 'spec-example: cap / alpha table' "$RECORDED" -- . || setup_failed "row 65: the recorded commit must hold the marker"
: > "$WORK/git-calls.log" || setup_failed "clear git call log for row 65"
GIT_CALL_LOG="$WORK/git-calls.log" REAL_GIT="$GIT" PATH="$WORK/gitlog-bin:$PATH" links_case "submodule row 65: link that leads into the spec directory" missing 1 1
refute_grep "links: submodule row 65 — no git command ran in that directory" "lnk/sub" "$(cat "$WORK/git-calls.log")"

# Row 66 (#559): a replace ref supplies another object for the content that the object store lacks, so git reads the
# file and its search runs to its end. The object that the recorded commit names is not there: it counts as lacking.
submodule_repo l-sub-replace-ref "$EMPTY_SUB" tests/sub || setup_failed "create row 66"
REPLACED=$(git -C "$REPO/tests/sub" rev-parse HEAD:scripts/test.sh) || setup_failed "read the blob id of row 66"
REPLACEMENT=$(printf '# another object\n' | git -C "$REPO/tests/sub" hash-object -w --stdin) || setup_failed "store the replacement of row 66"
git -C "$REPO/tests/sub" replace "$REPLACED" "$REPLACEMENT" || setup_failed "record the replace ref of row 66"
remove_submodule_object HEAD:scripts/test.sh || setup_failed "remove the replaced blob of row 66"
if GIT_NO_REPLACE_OBJECTS=1 git -C "$REPO/tests/sub" cat-file -e "$REPLACED" 2>/dev/null; then setup_failed "the object store of row 66 must lack the replaced blob"; fi
git -C "$REPO/tests/sub" grep --no-recurse-submodules -q -F -e '# another object' HEAD -- . || setup_failed "the search of row 66 must read the replacement"
links_case "submodule row 66: no marker, an object that only a replace ref supplies" error 0 2
submodule_reason 66 tests/sub 'its recorded commit could not be read'

# ── preflight ───────────────────────────────────────────────────────────────
echo "spec-change: preflight (Example: preflight by write access and Spectra state)"

BIN_WITH="$WORK/bin-with"; BIN_WITHOUT="$WORK/bin-without"; mkdir -p "$BIN_WITH" "$BIN_WITHOUT"
for b in "$BIN_WITH" "$BIN_WITHOUT"; do ln -s "$GIT" "$b/git"; done
printf '#!/bin/sh\necho spectra 3.0.0\n' > "$BIN_WITH/spectra"; chmod +x "$BIN_WITH/spectra"
pf_repo() { # name linked(yes|no) openspec(yes|no) → TREE (where preflight runs)
  newrepo "$1"; [ "$3" = yes ] && { put openspec/specs/.keep; commit >/dev/null; }
  TREE="$REPO"
  if [ "$2" = yes ]; then git -C "$REPO" worktree add -q --detach "$WORK/$1-wt" HEAD; TREE="$WORK/$1-wt"; fi
}
preflight_case() { # label can-write linked spectra openspec status exit
  pf_repo "pf-$RANDOM$RANDOM" "$3" "$5"
  local bin="$BIN_WITHOUT"; [ "$4" = yes ] && bin="$BIN_WITH"
  OUT=$(PATH="$bin" "$PY" "$SC" preflight --cwd "$TREE" --can-write "$2" 2>"$WORK/err"); RC=$?
  LINES=$(printf '%s' "$OUT" | grep -c . || true)
  assert_eq "preflight: $1 — status" "$6" "$(printf '%s' "$OUT" | field status)"
  assert_exit "preflight: $1 — exit" "$7" "$RC"
  assert_eq "preflight: $1 — one JSON line" 1 "$LINES"
}
preflight_case "cannot write" no no yes yes third-party 0
preflight_case "cannot write, linked worktree, nothing installed" no yes no no third-party 0
preflight_case "linked worktree" yes yes yes yes linked-worktree 1
preflight_case "no spectra, openspec present" yes no no yes install-spectra 1
preflight_case "no spectra, no openspec" yes no no no install-spectra 1
preflight_case "spectra, no openspec" yes no yes no init-openspec 1
preflight_case "everything in place" yes no yes yes ready 0
pf_repo pf-usage no yes
run preflight --cwd "$TREE" --can-write maybe
assert_exit "preflight: --can-write other than yes or no is a usage error" 64 "$RC"
# the messages name what to do
pf_repo pf-msg no no; OUT=$(PATH="$BIN_WITHOUT" "$PY" "$SC" preflight --cwd "$TREE" --can-write yes 2>/dev/null)
assert_grep "preflight: install-spectra names how to install it" "Spectra" "$(printf '%s' "$OUT" | field message)"
pf_repo pf-msg2 no no; OUT=$(PATH="$BIN_WITH" "$PY" "$SC" preflight --cwd "$TREE" --can-write yes 2>/dev/null)
assert_grep "preflight: init-openspec names the command" "spectra init" "$(printf '%s' "$OUT" | field message)"
pf_repo pf-sub no yes; mkdir -p "$TREE/deep/er"; OUT=$(PATH="$BIN_WITH" "$PY" "$SC" preflight --cwd "$TREE/deep/er" --can-write yes 2>/dev/null)
assert_eq "preflight: run from a subdirectory, openspec/ is looked for at the top of the repository" ready "$(printf '%s' "$OUT" | field status)"

# ── a top level whose name ends in whitespace ───────────────────────────────
echo "spec-change: a top level whose name ends in whitespace (rows 7 to 12 of the Example)"
example_repo 'l-top-space ' || setup_failed "create trailing-space repository"
main_marker || setup_failed "write top-directory marker"
put openspec/changes/archive/2026-11-10-idd-42-example/proposal.md 'Archived change.' || setup_failed "write archived change"
commit >/dev/null || setup_failed "commit archived change"
SPACE_REPO="$REPO"; COPY_REPO="$WORK/l-top-copy"
cp -R "$SPACE_REPO" "$COPY_REPO" || setup_failed "copy repository without trailing space"
SPACE_HEAD=$(git -C "$SPACE_REPO" rev-parse HEAD) || setup_failed "read trailing-space head"
COPY_HEAD=$(git -C "$COPY_REPO" rev-parse HEAD) || setup_failed "read copied head"
[ "$SPACE_HEAD" = "$COPY_HEAD" ] || setup_failed "copied repository must have the same commits"
cat > "$WORK/top-directory-comment.md" <<EOF || setup_failed "write archived declaration"
$MARK
## Implementation Complete

**Spec**: change idd-42-example
EOF

REPO="$COPY_REPO"
links_case "top level ending in whitespace: links control" ok 0 0
COPY_OUT="$OUT"; COPY_RC="$RC"
REPO="$SPACE_REPO"
links_case "top level ending in whitespace: links trailing space" ok 0 0
assert_eq "top level ending in whitespace: links — identical JSON" "$COPY_OUT" "$OUT"
assert_exit "top level ending in whitespace: links — identical exit" "$COPY_RC" "$RC"

run archived --file "$WORK/top-directory-comment.md" --cwd "$COPY_REPO" --ref HEAD
COPY_OUT="$OUT"; COPY_RC="$RC"
assert_eq "top level ending in whitespace: archived control — status" pass "$(printf '%s' "$OUT" | field status)"
assert_exit "top level ending in whitespace: archived control — exit" 0 "$RC"
assert_eq "top level ending in whitespace: archived control — one JSON line" 1 "$LINES"
run archived --file "$WORK/top-directory-comment.md" --cwd "$SPACE_REPO" --ref HEAD
assert_eq "top level ending in whitespace: archived trailing space — status" pass "$(printf '%s' "$OUT" | field status)"
assert_eq "top level ending in whitespace: archived — identical JSON" "$COPY_OUT" "$OUT"
assert_exit "top level ending in whitespace: archived — identical exit" "$COPY_RC" "$RC"
assert_eq "top level ending in whitespace: archived trailing space — one JSON line" 1 "$LINES"

PATH="$BIN_WITH:$PATH" run preflight --cwd "$COPY_REPO" --can-write yes
COPY_STATUS=$(printf '%s' "$OUT" | field status); COPY_RC="$RC"
assert_eq "top level ending in whitespace: preflight control — status" ready "$COPY_STATUS"
assert_exit "top level ending in whitespace: preflight control — exit" 0 "$RC"
assert_eq "top level ending in whitespace: preflight control — one JSON line" 1 "$LINES"
PATH="$BIN_WITH:$PATH" run preflight --cwd "$SPACE_REPO" --can-write yes
assert_eq "top level ending in whitespace: preflight — identical status" "$COPY_STATUS" "$(printf '%s' "$OUT" | field status)"
assert_exit "top level ending in whitespace: preflight — identical exit" "$COPY_RC" "$RC"
assert_eq "top level ending in whitespace: preflight trailing space — one JSON line" 1 "$LINES"

# A name that ends in a line feed: the only input that tells "remove the one line end git adds" from "remove
# every trailing line feed". The copy at a plain name is the control of the block above.
NEWLINE_REPO="$WORK/l-top-newline"$'\n'
cp -R "$COPY_REPO" "$NEWLINE_REPO" || setup_failed "copy repository to a name that ends in a line feed"
[ "$(git -C "$NEWLINE_REPO" rev-parse HEAD)" = "$COPY_HEAD" ] || setup_failed "the line-feed copy must have the same commits"
REPO="$COPY_REPO"
links_case "top level ending in whitespace: links control (line feed)" ok 0 0
COPY_OUT="$OUT"; COPY_RC="$RC"
REPO="$NEWLINE_REPO"
links_case "top level ending in whitespace: links trailing line feed" ok 0 0
assert_eq "top level ending in whitespace: links, line feed — identical JSON" "$COPY_OUT" "$OUT"
assert_exit "top level ending in whitespace: links, line feed — identical exit" "$COPY_RC" "$RC"
run archived --file "$WORK/top-directory-comment.md" --cwd "$COPY_REPO" --ref HEAD
COPY_OUT="$OUT"; COPY_RC="$RC"
run archived --file "$WORK/top-directory-comment.md" --cwd "$NEWLINE_REPO" --ref HEAD
assert_eq "top level ending in whitespace: archived trailing line feed — status" pass "$(printf '%s' "$OUT" | field status)"
assert_eq "top level ending in whitespace: archived, line feed — identical JSON" "$COPY_OUT" "$OUT"
assert_exit "top level ending in whitespace: archived, line feed — identical exit" "$COPY_RC" "$RC"
PATH="$BIN_WITH:$PATH" run preflight --cwd "$COPY_REPO" --can-write yes
COPY_STATUS=$(printf '%s' "$OUT" | field status); COPY_RC="$RC"
PATH="$BIN_WITH:$PATH" run preflight --cwd "$NEWLINE_REPO" --can-write yes
assert_eq "top level ending in whitespace: preflight, line feed — identical status" "$COPY_STATUS" "$(printf '%s' "$OUT" | field status)"
assert_exit "top level ending in whitespace: preflight, line feed — identical exit" "$COPY_RC" "$RC"

# ── a top level whose name is not valid UTF-8 (#559) ────────────────────────
echo "spec-change: a top level whose name is not valid UTF-8 (Example of the same name)"
BYTES_NAME=$(printf 'l-top-\377')
# ext4 takes the name, the file system of a Mac (APFS) does not
if mkdir "$WORK/$BYTES_NAME" 2>/dev/null; then
  cp -R "$COPY_REPO/." "$WORK/$BYTES_NAME" || setup_failed "copy repository to a name that is not valid UTF-8"
  REPO="$WORK/$BYTES_NAME"
  git -C "$REPO" rev-parse --show-toplevel | LC_ALL=C grep -q "$(printf '/l-top-\377$')" || setup_failed "git must name the top level with the byte 377"
  links_case "top level not valid UTF-8: links" ok 0 0
  LC_ALL=C links_case "top level not valid UTF-8: links under LC_ALL=C" ok 0 0
  run archived --file "$WORK/top-directory-comment.md" --cwd "$REPO" --ref HEAD
  assert_eq "top level not valid UTF-8: archived — status" pass "$(printf '%s' "$OUT" | field status)"
  assert_exit "top level not valid UTF-8: archived — exit" 0 "$RC"
  assert_eq "top level not valid UTF-8: archived — one JSON line" 1 "$LINES"
  PATH="$BIN_WITH:$PATH" run preflight --cwd "$REPO" --can-write yes
  assert_eq "top level not valid UTF-8: preflight — status" ready "$(printf '%s' "$OUT" | field status)"
  assert_exit "top level not valid UTF-8: preflight — exit" 0 "$RC"
  assert_eq "top level not valid UTF-8: preflight — one JSON line" 1 "$LINES"
else
  echo "  ~ skipped: this file system takes no name that is not valid UTF-8"
fi

# ── spec directory (task 2.6) ───────────────────────────────────────────────
echo "spec-change: spec directory (Example: spec directory by .spectra.yaml)"
SPEC_DS="$MARK
**Spec**: change idd-42-x"
specdir_case() { # label spectra-yaml-content(or NONE) dir status exit
  newrepo "sd-$RANDOM$RANDOM"
  [ "$2" != NONE ] && put .spectra.yaml "$2"
  put "$3/changes/archive/2026-11-10-idd-42-x/proposal.md"; R=$(commit)
  archived_case "spec dir: $1" "$SPEC_DS" "$R" "$4" "" "$5"
}
specdir_case "spec_dir: docs/spectra" "spec_dir: docs/spectra" docs/spectra pass 0
specdir_case 'spec_dir: "docs/specs" (quoted)' 'spec_dir: "docs/specs"' docs/specs pass 0
specdir_case "only a commented spec_dir line → openspec" "# spec_dir: docs/specs
locale: tw" openspec pass 0
specdir_case "no .spectra.yaml → openspec" NONE openspec pass 0
specdir_case "an absolute spec_dir" "spec_dir: /srv/specs" openspec error 2
specdir_case "a spec_dir that leaves the repository" "spec_dir: ../specs" openspec error 2
specdir_case "spec_dir with no value" "spec_dir:" openspec error 2
specdir_case "a spec_dir that starts with a dash" "spec_dir: -x" openspec error 2
specdir_case "a spec_dir that names the repository root" "spec_dir: ." openspec error 2
specdir_case "a spec_dir that starts with a colon (git pathspec magic)" 'spec_dir: ":(top)openspec"' openspec error 2
specdir_case 'a " #" inside the quotes is part of the value' 'spec_dir: "docs/my # specs"' "docs/my # specs" pass 0
specdir_case "spec_dir followed only by a comment" "spec_dir: # a comment" openspec error 2
newrepo sd-yamldir; put .spectra.yaml/x y; put openspec/changes/archive/2026-11-10-idd-42-x/proposal.md; R=$(commit)
archived_case "spec dir: a directory named .spectra.yaml at the revision" "$SPEC_DS" "$R" error "" 2
newrepo sd-yamllink; put real.yaml 'spec_dir: openspec'; ln -s real.yaml "$REPO/.spectra.yaml"; put openspec/changes/archive/2026-11-10-idd-42-x/proposal.md; R=$(commit)
archived_case "spec dir: a symbolic link named .spectra.yaml at the revision" "$SPEC_DS" "$R" error "" 2
pf_repo pf-yamllink no yes; printf 'spec_dir: openspec\n' > "$TREE/real.yaml"; ln -s real.yaml "$TREE/.spectra.yaml"
OUT=$(PATH="$BIN_WITH" "$PY" "$SC" preflight --cwd "$TREE" --can-write yes 2>"$WORK/err"); RC=$?
assert_eq "preflight: .spectra.yaml is a symbolic link in the working tree → error, as at a revision" error "$(printf '%s' "$OUT" | field status)"
specdir_case "the default does not apply when spec_dir names another directory" "spec_dir: docs/spectra" openspec refuse 1
# links reads the same directory, and markers under it do not count
newrepo sd-links; put .spectra.yaml "spec_dir: docs/spectra"; put docs/spectra/specs/cap/spec.md "$(spec "$(req Base)")"; BASE=$(commit base)
put docs/spectra/specs/cap/spec.md "$(spec "$(req Base)" "$(req Alpha "$EX")")"; put docs/spectra/notes.txt 'spec-example: cap / alpha table'; commit >/dev/null
links_case "spec dir docs/spectra: a new requirement there is checked; a marker under it does not count" missing 1 1
put scripts/tests/x/test.sh '# spec-example: cap / alpha table'; commit >/dev/null
links_case "spec dir docs/spectra: with a marker in a test" ok 0 0
# preflight looks for the resolved directory
pf_repo sd-pf no no; put .spectra.yaml "spec_dir: docs/spectra"; mkdir -p "$REPO/docs/spectra"; commit >/dev/null
OUT=$(PATH="$BIN_WITH" "$PY" "$SC" preflight --cwd "$TREE" --can-write yes 2>/dev/null)
assert_eq "preflight: spec_dir docs/spectra exists → ready" ready "$(printf '%s' "$OUT" | field status)"
pf_repo sd-pf2 no yes; put .spectra.yaml "spec_dir: docs/spectra"; commit >/dev/null
OUT=$(PATH="$BIN_WITH" "$PY" "$SC" preflight --cwd "$TREE" --can-write yes 2>/dev/null)
assert_eq "preflight: openspec/ exists but spec_dir names docs/spectra → init-openspec" init-openspec "$(printf '%s' "$OUT" | field status)"

# the chain with the real spectra CLI (skipped, visibly, when spectra is not installed)
if command -v spectra >/dev/null 2>&1; then
  newrepo sd-real; ( cd "$REPO" && spectra init --tools claude </dev/null >/dev/null 2>&1 ); commit init >/dev/null; BASE=$(git -C "$REPO" rev-parse HEAD)
  DIR=$(sed -nE 's/^spec_dir:[[:space:]]*//p' "$REPO/.spectra.yaml" | head -1); DIR=${DIR:-openspec}
  ( cd "$REPO" && spectra new change idd-7-demo --agent claude >/dev/null 2>&1 \
    && printf '## Why\n\nDemo.\n\n## What Changes\n\n- The demo prints hello.\n\n## Capabilities\n\n### New Capabilities\n\n- `demo`: prints hello.\n\n### Modified Capabilities\n\n(none)\n\n## Impact\n\n- Affected specs: demo\n- Affected code:\n  - New: src/demo.sh\n' | spectra new artifact proposal --change idd-7-demo --stdin >/dev/null 2>&1 \
    && printf '## Purpose\n\nThe demo capability prints a greeting.\n\n## ADDED Requirements\n\n### Requirement: Demo prints hello\n\nThe demo command SHALL print hello.\n\n#### Scenario: run it\n\n- **WHEN** the command runs\n- **THEN** it prints hello\n\n##### Example: greeting\n\n| Input | Output |\n| --- | --- |\n| none | hello |\n' | spectra new artifact spec demo --change idd-7-demo --stdin >/dev/null 2>&1 \
    && printf '## 1. Demo\n\n- [ ] 1.1 Demo prints hello (Demo prints hello). Verify: test.\n' | spectra new artifact tasks --change idd-7-demo --stdin >/dev/null 2>&1 \
    && spectra archive idd-7-demo --mark-tasks-complete -y >/dev/null 2>&1 )
  put tests/demo.sh '# spec-example: demo / greeting'; commit chain >/dev/null
  run archived --file "$(comment sd-real "$MARK
**Spec**: change idd-7-demo")" --cwd "$REPO" --ref HEAD
  assert_eq "real spectra ($DIR): the archived change passes" pass "$(printf '%s' "$OUT" | field status)"
  run links --cwd "$REPO" --base "$BASE"
  assert_eq "real spectra ($DIR): the new requirement with a marked test is ok" ok "$(printf '%s' "$OUT" | field status)"
else
  echo "  ~ skipped: spectra is not installed, the real-CLI chain was not run"
fi

# ── common behaviour (task 2.5) ─────────────────────────────────────────────
echo "spec-change: ic (Example: choosing the Implementation Complete comment)"
icj() { # name json — write a comments file, print its path
  printf '%s' "$2" > "$WORK/$1.json"; printf '%s' "$WORK/$1.json"
}
IC_O='{"author_association":"OWNER","body":"## Implementation Complete\n\n**Spec**: change idd-1-a"}'
IC_M='{"author_association":"MEMBER","body":"## Implementation Complete\n\n**Spec**: change idd-1-b"}'
IC_C='{"author_association":"COLLABORATOR","body":"## Implementation Complete\n\n**Spec**: change idd-1-c"}'
IC_X='{"author_association":"CONTRIBUTOR","body":"## Implementation Complete\n\n**Spec**: no behaviour change"}'
IC_K='{"author_association":"OWNER","body":"<!-- idd:comment type=implementation-complete -->\n## Implementation Complete\n\n**Spec**: change idd-1-k"}'
DG='{"author_association":"OWNER","body":"## Diagnosis\n\nroot cause"}'
ic_case() { # label json-or-path expected-substring(or EMPTY) exit
  local f="$2"; case "$f" in /*) ;; *) f=$(icj "ic-$RANDOM" "$2") ;; esac
  run ic --comments "$f"
  if [ "$3" = EMPTY ]; then assert_eq "ic: $1 — prints nothing" "" "$OUT"
  else assert_grep "ic: $1 — prints that body" "$3" "$OUT"; fi
  assert_exit "ic: $1 — exit" "$4" "$RC"
}
ic_case "OWNER then MEMBER → the MEMBER's body" "[$IC_O,$IC_M]" "idd-1-b" 0
ic_case "COLLABORATOR then CONTRIBUTOR → the COLLABORATOR's body" "[$IC_C,$IC_X]" "idd-1-c" 0
ic_case "a body that starts with the marker" "[$IC_K]" "idd-1-k" 0
ic_case "a Diagnosis only" "[$DG]" EMPTY 0
ic_case "no comments" "[]" EMPTY 0
ic_case "two pages, the newest on the second" "[$IC_O]
[$DG,$IC_M]" "idd-1-b" 0
ic_case "the file does not exist" "$WORK/no-such-comments.json" EMPTY 2
ic_case "the file is not JSON" "$(icj ic-notjson 'not json')" EMPTY 2
ic_case "an empty file (gh exited 0 and printed nothing)" "$(icj ic-empty '')" EMPTY 2
"$PY" -c 'import sys; sys.stdout.write("[" * 100000 + "]" * 100000)' > "$WORK/ic-deep.json"
ic_case "JSON nested a hundred thousand arrays deep" "$WORK/ic-deep.json" EMPTY 2
ic_case "a body that starts with a blank line and then the marker" '[{"author_association":"OWNER","body":"\n<!-- idd:comment type=implementation-complete -->\n**Spec**: change idd-1-w"}]' "idd-1-w" 0
ic_case "a comment whose body is not a string is not chosen" '[{"author_association":"OWNER","body":7},{"author_association":"OWNER","body":"## Implementation Complete\n\n**Spec**: change idd-1-z"}]' "idd-1-z" 0
run ic --comments "$(icj ic-one "[$IC_O,$IC_M]")"
assert_eq "ic: the printed body reads as the declaration it holds" "idd-1-b" "$(printf '%s\n' "$OUT" > "$WORK/ic-out.md"; "$PY" "$SC" declared --file "$WORK/ic-out.md" | field changes | tr -d '[]" ')"
run ic
assert_exit "ic: no --comments is a usage error" 64 "$RC"

echo "spec-change: preflight and spec_dir failures (idd-480-fix2)"
pf_repo pf-unreadable no yes; printf 'spec_dir: openspec\n' > "$TREE/.spectra.yaml"; chmod 000 "$TREE/.spectra.yaml"
if [ -r "$TREE/.spectra.yaml" ]; then echo "  (skipped: running as a user who can read mode-000 files)"
else
  OUT=$(PATH="$BIN_WITH" "$PY" "$SC" preflight --cwd "$TREE" --can-write yes 2>"$WORK/err"); RC=$?
  LINES=$(printf '%s' "$OUT" | grep -c . || true)
  assert_eq "preflight: .spectra.yaml cannot be read → error" error "$(printf '%s' "$OUT" | field status)"
  assert_exit "preflight: .spectra.yaml cannot be read → exit 2" 2 "$RC"
  assert_eq "preflight: … one JSON line" 1 "$LINES"
fi
chmod 644 "$TREE/.spectra.yaml"
pf_repo pf-dangling no yes; ln -s "$WORK/no-such-target" "$TREE/.spectra.yaml"
OUT=$(PATH="$BIN_WITH" "$PY" "$SC" preflight --cwd "$TREE" --can-write yes 2>"$WORK/err"); RC=$?
assert_eq "preflight: .spectra.yaml is a broken symlink → error, not the default directory" error "$(printf '%s' "$OUT" | field status)"
assert_exit "preflight: … exit 2" 2 "$RC"
linked_repo dash-sd; printf 'spec_dir: -x\n' > "$REPO/.spectra.yaml"; commit >/dev/null
run links --cwd "$REPO" --base "$BASE"
assert_eq "links: a spec_dir that starts with a dash → error" error "$(printf '%s' "$OUT" | field status)"
assert_exit "links: … exit 2" 2 "$RC"

echo "spec-change: no git on PATH (idd-480-fix3)"
newrepo nogit; put openspec/specs/.keep; R=$(commit)
OUT=$(PATH="$WORK/empty-path" "$PY" "$SC" archived --file "$(comment c-nogit "$SPEC1")" --cwd "$REPO" --ref "$R" 2>"$WORK/err"); RC=$?
assert_eq "archived: no git on PATH → error, not a traceback" error "$(printf '%s' "$OUT" | field status)"
assert_exit "archived: no git on PATH → exit 2" 2 "$RC"

echo "spec-change: plan (Example: reading the Spec plan line)"
PL_O='{"author_association":"OWNER","body":"## Implementation Plan (Plan tier)\n\n**Spec plan**: change idd-7-x"}'
PL_R='{"author_association":"OWNER","body":"## Implementation Plan (Plan tier)\n\n**Spec plan**: rejected (change idd-7-x left parked)"}'
PL_N='{"author_association":"MEMBER","body":"## Implementation Plan\n\n**Spec plan**: no behaviour change (a)"}'
PL_T='{"author_association":"OWNER","body":"## Implementation Plan\n\n**Spec plan**: third-party clone"}'
PL_X='{"author_association":"CONTRIBUTOR","body":"## Implementation Plan\n\n**Spec plan**: change idd-7-y"}'
PL_F='{"author_association":"OWNER","body":"## Implementation Plan\n\n```\n**Spec plan**: change idd-7-x\n```"}'
PL_2='{"author_association":"OWNER","body":"## Implementation Plan\n\n**Spec plan**: change idd-7-x\n**Spec plan**: change idd-7-z"}'
plan_case() { # label json-or-path form change exit
  local f="$2"; case "$f" in /*) ;; *) f=$(icj "pl-$RANDOM" "$2") ;; esac
  run plan --comments "$f"
  if [ "$3" = NOJSON ]; then assert_eq "plan: $1 — no JSON line" "" "$OUT"
  else
    assert_eq "plan: $1 — form" "$3" "$(printf '%s' "$OUT" | field form)"
    assert_eq "plan: $1 — change" "$4" "$(printf '%s' "$OUT" | field change)"
  fi
  assert_exit "plan: $1 — exit" "$5" "$RC"
}
plan_case "the owner's plan naming idd-7-x" "[$PL_O]" change idd-7-x 0
plan_case "no behaviour change (a)" "[$PL_N]" no-behaviour-change "" 0
plan_case "third-party clone" "[$PL_T]" third-party-clone "" 0
PL_P='{"author_association":"OWNER","body":"## Implementation Plan (Plan tier)\n\n**Spec plan**: proposed (change idd-7-x)"}'
PL_NOTES='{"author_association":"OWNER","body":"## Implementation Planning notes\n\n**Spec plan**: change idd-7-x"}'
plan_case "proposed, before plan mode (idd-480-fix5)" "[$PL_P]" proposed idd-7-x 0
plan_case "a newer Implementation Planning notes comment is not a plan" "[$PL_O,$PL_NOTES]" change idd-7-x 0
# #499: after a plan approved in plan mode, idd-implement posts the tasks of the change in a separate comment and
# leaves the approved plan alone. The reader has to keep reading that plan: a comment headed "## Spec tasks" is not
# a plan, even when it is the newer one and one of its lines looks like a Spec plan line.
PL_TASKS='{"author_association":"OWNER","body":"## Spec tasks (change idd-7-x)\n\n1.1 the first task\n1.2 the second task\n\n**Spec plan**: change idd-7-z"}'
plan_case "a newer Spec tasks comment is not a plan (#499)" "[$PL_O,$PL_TASKS]" change idd-7-x 0
plan_case "the rejected form is not a Spec plan form (idd-480-fix7)" "[$PL_R]" invalid "" 1
plan_case "a newer plan by a contributor is not the one read" "[$PL_O,$PL_X]" change idd-7-x 0
plan_case "no Implementation Plan comment" "[$DG]" none "" 0
plan_case "the only Spec plan line inside a code fence" "[$PL_F]" none "" 0
plan_case "two Spec plan lines" "[$PL_2]" invalid "" 1
plan_case "the file is not JSON" "$(icj pl-notjson 'not json')" NOJSON "" 2

pf_repo pf-hint no yes; mkdir -p "$WORK/no-apps"
# macOS without the desktop app (#742): --platform and --appdir keep this machine's own app out of the answer
OUT=$(PATH="$BIN_WITHOUT" "$PY" "$SC" preflight --cwd "$TREE" --can-write yes --platform darwin-arm64 --appdir "$WORK/no-apps" 2>"$WORK/err")
assert_grep "preflight: install-spectra names the command that installs Spectra (idd-480-fix5)" "brew install --cask spectra-app" "$(printf '%s' "$OUT" | field message)"
assert_grep "… and the project's address" "github.com/kaochenlong/spectra-app" "$(printf '%s' "$OUT" | field message)"

echo "spec-change: scrub-authors (Example: lines of change metadata before and after)"
meta() { # line → the .openspec.yaml text that holds it, as the tests write it
  printf 'schema: spec-driven\ncreated: 2026-01-01\n%s\ncreated_with: claude\n' "$1"
}
scrub_line_case() { # label line-before line-after listed(yes|no)
  newrepo "sa-$RANDOM$RANDOM"
  SA_F="openspec/changes/c/.openspec.yaml"
  mkdir -p "$REPO/openspec/changes/c" || setup_failed "create change directory"
  meta "$2" > "$REPO/$SA_F"
  SA_BEFORE=$(cksum < "$REPO/$SA_F")
  run scrub-authors --cwd "$REPO"
  assert_eq "scrub-authors: $1 → ok" ok "$(printf '%s' "$OUT" | field status)"
  assert_exit "scrub-authors: $1 → exit 0" 0 "$RC"
  if [ "$4" = yes ]; then
    meta "$3" > "$WORK/sa-expected"
    require "scrub-authors: $1 → the file holds the line after" cmp -s "$WORK/sa-expected" "$REPO/$SA_F"
    assert_eq "scrub-authors: $1 → listed" "[\"$SA_F\"]" "$(printf '%s' "$OUT" | field cleaned)"
  else
    assert_eq "scrub-authors: $1 → byte-identical" "$SA_BEFORE" "$(cksum < "$REPO/$SA_F")"
    assert_eq "scrub-authors: $1 → not listed" "[]" "$(printf '%s' "$OUT" | field cleaned)"
  fi
}
scrub_line_case "created_by with an address" 'created_by: t <t@example.test>' 'created_by: t' yes
scrub_line_case "archived_by with an address" 'archived_by: t <t@example.test>' 'archived_by: t' yes
scrub_line_case "created_by without an address" 'created_by: t' '' no
scrub_line_case "a name that holds angle brackets" 'created_by: a <b> c <x@example.test>' 'created_by: a <b> c' yes
scrub_line_case "angle brackets without an @" 'created_by: t <no-address>' '' no
scrub_line_case "another field with an address" 'owner: t <t@example.test>' '' no
scrub_line_case "a name holding U+2028" "$(printf 'created_by: A\342\200\250B <t@example.test>')" "$(printf 'created_by: A\342\200\250B')" yes
newrepo sa-bom; mkdir -p "$REPO/openspec/changes/c" || setup_failed "create the BOM change directory"
printf '\357\273\277created_by: t <t@example.test>\nschema: spec-driven\ncreated_with: claude\n' > "$REPO/openspec/changes/c/.openspec.yaml"
run scrub-authors --cwd "$REPO"
printf '\357\273\277created_by: t\nschema: spec-driven\ncreated_with: claude\n' > "$WORK/sa-bom-expected"
assert_eq "scrub-authors: a byte-order mark before the first line → listed" '["openspec/changes/c/.openspec.yaml"]' "$(printf '%s' "$OUT" | field cleaned)"
require "scrub-authors: a byte-order mark before the first line → kept, address removed" cmp -s "$WORK/sa-bom-expected" "$REPO/openspec/changes/c/.openspec.yaml"

echo "spec-change: scrub-authors (Example: which files scrub-authors reads)"
SA_ADDR='created_by: t <t@example.test>'
newrepo sa-files
mkdir -p "$REPO/openspec/changes/archive/2026-01-01-old" "$REPO/openspec/changes/archive/2026-01-02-y" \
  || setup_failed "create archive directories"
meta "$SA_ADDR" > "$REPO/openspec/changes/archive/2026-01-01-old/.openspec.yaml"
meta 'created_by: t' > "$REPO/openspec/changes/archive/2026-01-02-y/.openspec.yaml"
commit >/dev/null
meta "$SA_ADDR" > "$REPO/openspec/changes/archive/2026-01-02-y/.openspec.yaml"
mkdir -p "$REPO/openspec/changes/new-x" "$REPO/notes" || setup_failed "create change and notes directories"
meta "$SA_ADDR" > "$REPO/openspec/changes/new-x/.openspec.yaml"
meta "$SA_ADDR" > "$REPO/notes/.openspec.yaml"
SA_OLD=$(cksum < "$REPO/openspec/changes/archive/2026-01-01-old/.openspec.yaml")
SA_NOTES=$(cksum < "$REPO/notes/.openspec.yaml")
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors files: ok" ok "$(printf '%s' "$OUT" | field status)"
assert_eq "scrub-authors files: the modified and the untracked file are listed, sorted" \
  '["openspec/changes/archive/2026-01-02-y/.openspec.yaml", "openspec/changes/new-x/.openspec.yaml"]' \
  "$(printf '%s' "$OUT" | field cleaned)"
meta 'created_by: t' > "$WORK/sa-expected"
require "scrub-authors files: untracked → rewritten" cmp -s "$WORK/sa-expected" "$REPO/openspec/changes/new-x/.openspec.yaml"
require "scrub-authors files: committed, modified → rewritten" cmp -s "$WORK/sa-expected" "$REPO/openspec/changes/archive/2026-01-02-y/.openspec.yaml"
assert_eq "scrub-authors files: committed and unchanged → left as is" "$SA_OLD" "$(cksum < "$REPO/openspec/changes/archive/2026-01-01-old/.openspec.yaml")"
assert_eq "scrub-authors files: outside the spec directory → left as is" "$SA_NOTES" "$(cksum < "$REPO/notes/.openspec.yaml")"
newrepo sa-specdir; put .spectra.yaml 'spec_dir: docs/spectra'; commit >/dev/null
mkdir -p "$REPO/docs/spectra/changes/z" || setup_failed "create docs/spectra change directory"
meta "$SA_ADDR" > "$REPO/docs/spectra/changes/z/.openspec.yaml"
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors files: spec_dir docs/spectra → its change is listed" \
  '["docs/spectra/changes/z/.openspec.yaml"]' "$(printf '%s' "$OUT" | field cleaned)"
require "scrub-authors files: spec_dir docs/spectra → rewritten" cmp -s "$WORK/sa-expected" "$REPO/docs/spectra/changes/z/.openspec.yaml"
newrepo sa-staged; put README 'x'; commit >/dev/null
mkdir -p "$REPO/openspec/changes/s" || setup_failed "create the staged change directory"
meta "$SA_ADDR" > "$REPO/openspec/changes/s/.openspec.yaml"
git -C "$REPO" add openspec/changes/s/.openspec.yaml || setup_failed "stage the change metadata"
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors files: staged → listed" '["openspec/changes/s/.openspec.yaml"]' "$(printf '%s' "$OUT" | field cleaned)"
require "scrub-authors files: staged → the working copy is rewritten" cmp -s "$WORK/sa-expected" "$REPO/openspec/changes/s/.openspec.yaml"
git -C "$REPO" show :openspec/changes/s/.openspec.yaml > "$WORK/sa-index" 2>/dev/null || setup_failed "read the staged copy"
require "scrub-authors files: staged → the staged copy holds no address" cmp -s "$WORK/sa-expected" "$WORK/sa-index"
newrepo sa-atomic; put README 'x'; commit >/dev/null
mkdir -p "$REPO/openspec/changes/a" "$REPO/openspec/changes/b" || setup_failed "create the two change directories"
meta "$SA_ADDR" > "$REPO/openspec/changes/a/.openspec.yaml"
printf 'created_by: t <t@example.test>\n\377\n' > "$REPO/openspec/changes/b/.openspec.yaml"
SA_A=$(cksum < "$REPO/openspec/changes/a/.openspec.yaml")
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors: a file that is not UTF-8 → error" error "$(printf '%s' "$OUT" | field status)"
assert_exit "scrub-authors: a file that is not UTF-8 → exit 2" 2 "$RC"
assert_eq "… and the error has no cleaned list" "<missing>" "$(printf '%s' "$OUT" | field cleaned)"
assert_eq "… and the other file with an address is left unchanged" "$SA_A" "$(cksum < "$REPO/openspec/changes/a/.openspec.yaml")"
if [ "$(id -u)" != 0 ]; then   # root can read a mode-000 file
  meta "$SA_ADDR" > "$REPO/openspec/changes/b/.openspec.yaml"; chmod 000 "$REPO/openspec/changes/b/.openspec.yaml"
  run scrub-authors --cwd "$REPO"
  chmod 644 "$REPO/openspec/changes/b/.openspec.yaml"
  assert_eq "scrub-authors: a file that cannot be read → error" error "$(printf '%s' "$OUT" | field status)"
  assert_exit "scrub-authors: a file that cannot be read → exit 2" 2 "$RC"
  assert_eq "… and the error has no cleaned list" "<missing>" "$(printf '%s' "$OUT" | field cleaned)"
  assert_eq "… and the other file with an address is left unchanged" "$SA_A" "$(cksum < "$REPO/openspec/changes/a/.openspec.yaml")"
  rm -f "$REPO/openspec/changes/b/.openspec.yaml"
  mkdir -p "$REPO/openspec/changes/d" || setup_failed "create the unreadable directory"
  meta "$SA_ADDR" > "$REPO/openspec/changes/d/.openspec.yaml"; chmod 000 "$REPO/openspec/changes/d"
  run scrub-authors --cwd "$REPO"
  chmod 755 "$REPO/openspec/changes/d"
  assert_eq "scrub-authors: a directory that cannot be read → error" error "$(printf '%s' "$OUT" | field status)"
  assert_exit "scrub-authors: a directory that cannot be read → exit 2" 2 "$RC"
  assert_eq "… and the file beside it is left unchanged" "$SA_A" "$(cksum < "$REPO/openspec/changes/a/.openspec.yaml")"
fi
newrepo sa-head; mkdir -p "$REPO/openspec/changes/m" || setup_failed "create the HEAD-match change directory"
meta "$SA_ADDR" > "$REPO/openspec/changes/m/.openspec.yaml"; commit >/dev/null
printf 'schema: spec-driven\ncreated: 2026-01-02\ncreated_by: t\ncreated_with: claude\n' > "$REPO/openspec/changes/m/.openspec.yaml"
git -C "$REPO" add openspec/changes/m/.openspec.yaml || setup_failed "stage the edited copy"
git -C "$REPO" show :openspec/changes/m/.openspec.yaml > "$WORK/sa-m-index" 2>/dev/null || setup_failed "read the staged copy"
git -C "$REPO" show HEAD:openspec/changes/m/.openspec.yaml > "$REPO/openspec/changes/m/.openspec.yaml" || setup_failed "restore the working copy"
SA_M=$(cksum < "$REPO/openspec/changes/m/.openspec.yaml")
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors files: a working copy that matches HEAD → not listed" "[]" "$(printf '%s' "$OUT" | field cleaned)"
assert_eq "… and it is unchanged" "$SA_M" "$(cksum < "$REPO/openspec/changes/m/.openspec.yaml")"
git -C "$REPO" show :openspec/changes/m/.openspec.yaml > "$WORK/sa-m-index2" 2>/dev/null || setup_failed "read the staged copy again"
require "… and its staged copy is unchanged" cmp -s "$WORK/sa-m-index" "$WORK/sa-m-index2"
newrepo sa-conflict; mkdir -p "$REPO/openspec/changes/c" || setup_failed "create the conflict change directory"
meta 'created_by: t' > "$REPO/openspec/changes/c/.openspec.yaml"; commit >/dev/null
git -C "$REPO" checkout -q -b other || setup_failed "branch for the conflict"
meta 'created_by: x <x@example.test>' > "$REPO/openspec/changes/c/.openspec.yaml"; commit >/dev/null
git -C "$REPO" checkout -q - || setup_failed "back to the first branch"
meta 'created_by: m <m@example.test>' > "$REPO/openspec/changes/c/.openspec.yaml"; commit >/dev/null
git -C "$REPO" merge -q other >/dev/null 2>&1; git -C "$REPO" status --porcelain | grep -q '^UU ' || setup_failed "make a merge conflict"
SA_C=$(cksum < "$REPO/openspec/changes/c/.openspec.yaml")
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors: a merge conflict → error" error "$(printf '%s' "$OUT" | field status)"
assert_exit "scrub-authors: a merge conflict → exit 2" 2 "$RC"
assert_eq "… and the conflicted file is unchanged" "$SA_C" "$(cksum < "$REPO/openspec/changes/c/.openspec.yaml")"
newrepo sa-link; mkdir -p "$REPO/openspec/changes/archive/2026-01-01-old" "$REPO/openspec/changes/h" || setup_failed "create the hard-link directories"
meta "$SA_ADDR" > "$REPO/openspec/changes/archive/2026-01-01-old/.openspec.yaml"; commit >/dev/null
ln "$REPO/openspec/changes/archive/2026-01-01-old/.openspec.yaml" "$REPO/openspec/changes/h/.openspec.yaml" || setup_failed "make the hard link"
SA_OLDL=$(cksum < "$REPO/openspec/changes/archive/2026-01-01-old/.openspec.yaml")
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors files: a hard link → the untracked path is listed" '["openspec/changes/h/.openspec.yaml"]' "$(printf '%s' "$OUT" | field cleaned)"
assert_eq "… and the committed file it linked to keeps its bytes" "$SA_OLDL" "$(cksum < "$REPO/openspec/changes/archive/2026-01-01-old/.openspec.yaml")"
require "… and h holds the scrubbed bytes" cmp -s "$WORK/sa-expected" "$REPO/openspec/changes/h/.openspec.yaml"
newrepo sa-dots; mkdir -p "$REPO/openspec/changes/..draft" || setup_failed "create the two-dot directory"
meta "$SA_ADDR" > "$REPO/openspec/changes/..draft/.openspec.yaml"
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors files: a directory named ..draft → listed" '["openspec/changes/..draft/.openspec.yaml"]' "$(printf '%s' "$OUT" | field cleaned)"
require "… and rewritten" cmp -s "$WORK/sa-expected" "$REPO/openspec/changes/..draft/.openspec.yaml"
newrepo sa-nonutf8; mkdir -p "$REPO/openspec/changes/n" || setup_failed "create the non-UTF-8 change directory"
printf 'schema: spec-driven\nnote: \377\n' > "$REPO/openspec/changes/n/.openspec.yaml"; commit >/dev/null
meta 'created_by: t' > "$REPO/openspec/changes/n/.openspec.yaml"
git -C "$REPO" add openspec/changes/n/.openspec.yaml || setup_failed "stage the UTF-8 copy"
git -C "$REPO" show HEAD:openspec/changes/n/.openspec.yaml > "$REPO/openspec/changes/n/.openspec.yaml" || setup_failed "restore the non-UTF-8 working copy"
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors files: a non-UTF-8 working copy that matches HEAD → ok" ok "$(printf '%s' "$OUT" | field status)"
assert_eq "… and not listed" "[]" "$(printf '%s' "$OUT" | field cleaned)"
newrepo sa-filter; put .gitattributes '.openspec.yaml filter=putback'; commit >/dev/null
git -C "$REPO" config filter.putback.clean "sed 's/^created_by: t\$/created_by: t <t@example.test>/'" || setup_failed "configure the clean filter"
mkdir -p "$REPO/openspec/changes/f" || setup_failed "create the filtered change directory"
meta "$SA_ADDR" > "$REPO/openspec/changes/f/.openspec.yaml"
git -C "$REPO" add openspec/changes/f/.openspec.yaml || setup_failed "stage through the filter"
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors: a clean filter that puts the address back → error" error "$(printf '%s' "$OUT" | field status)"
assert_exit "scrub-authors: a clean filter that puts the address back → exit 2" 2 "$RC"
newrepo sa-nochanges; put openspec/specs/cap/spec.md 'x'; commit >/dev/null
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors: no changes/ directory → ok" ok "$(printf '%s' "$OUT" | field status)"
assert_eq "… and nothing listed" "[]" "$(printf '%s' "$OUT" | field cleaned)"
# The staged entry is marked assume-unchanged, so git status still reports it after its directory becomes a symlink.
mkdir -p "$WORK/sa-outside/c" "$REPO/openspec/changes/c" || setup_failed "create the directories"
meta "$SA_ADDR" > "$WORK/sa-outside/c/.openspec.yaml"; SA_OUT=$(cksum < "$WORK/sa-outside/c/.openspec.yaml")
meta "$SA_ADDR" > "$REPO/openspec/changes/c/.openspec.yaml"
git -C "$REPO" add openspec/changes/c/.openspec.yaml && git -C "$REPO" update-index --assume-unchanged openspec/changes/c/.openspec.yaml \
  || setup_failed "stage the entry and mark it assume-unchanged"
rm -rf "$REPO/openspec/changes" && ln -s "$WORK/sa-outside" "$REPO/openspec/changes" || setup_failed "make the symlinked changes/"
git -C "$REPO" status --porcelain -- openspec/changes | grep -q 'openspec/changes/c/.openspec.yaml' || setup_failed "git status must still report the staged entry"
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors: a symlinked changes/ → ok" ok "$(printf '%s' "$OUT" | field status)"
assert_eq "… and nothing listed" "[]" "$(printf '%s' "$OUT" | field cleaned)"
assert_eq "… and the file outside the repository is unchanged" "$SA_OUT" "$(cksum < "$WORK/sa-outside/c/.openspec.yaml")"
newrepo sa-subdir-link; mkdir -p "$WORK/sa-outside2/d" "$REPO/openspec/changes/d" || setup_failed "create the directories"
meta "$SA_ADDR" > "$WORK/sa-outside2/d/.openspec.yaml"; SA_OUT2=$(cksum < "$WORK/sa-outside2/d/.openspec.yaml")
meta "$SA_ADDR" > "$REPO/openspec/changes/d/.openspec.yaml"
git -C "$REPO" add openspec/changes/d/.openspec.yaml && git -C "$REPO" update-index --assume-unchanged openspec/changes/d/.openspec.yaml \
  || setup_failed "stage the entry and mark it assume-unchanged"
rm -rf "$REPO/openspec/changes/d" && ln -s "$WORK/sa-outside2/d" "$REPO/openspec/changes/d" || setup_failed "make the symlinked subdirectory"
git -C "$REPO" status --porcelain -- openspec/changes | grep -q 'openspec/changes/d/.openspec.yaml' || setup_failed "git status must still report the staged entry"
run scrub-authors --cwd "$REPO"
assert_eq "scrub-authors: a symlinked directory below changes/ → ok" ok "$(printf '%s' "$OUT" | field status)"
assert_eq "… and the file behind it is unchanged" "$SA_OUT2" "$(cksum < "$WORK/sa-outside2/d/.openspec.yaml")"
mkdir -p "$WORK/sa-not-git" || setup_failed "create a directory that is not a repository"
run scrub-authors --cwd "$WORK/sa-not-git"
assert_eq "scrub-authors: not a git repository → error" error "$(printf '%s' "$OUT" | field status)"
assert_exit "scrub-authors: not a git repository → exit 2" 2 "$RC"

echo "spec-change: scrub-authors (Example: the wrapper's calls to scrub-authors)"
SA_WRAP="$HERE/../../../references/spec-wrapper.md"
# A section runs from its heading to the next heading of the same or a higher level, whatever that heading is
# called (#614): an extract that ends at a heading named here would go on past a new heading put in between,
# and a call outside the named section would count. A "#" line inside a code fence is not a heading.
sa_section() { # file heading-regex → the lines of the first section whose heading matches
  LC_ALL=C awk -v start="$2" '
    /^[ \t]*(```|~~~)/ { fence = !fence }
    !fence && /^#+ / { n = length($1); if (on && n <= lvl) exit; if (!on && $0 ~ start) { on = 1; lvl = n } }
    on { print }' "$1"
}
# SA_FENCE holds the fence marker, so that no line of this file starts with one inside the fixture.
SA_FENCE='```'
printf '%s\n' '## 1. One' 'in one' '### 1.1 Sub' 'in sub' "${SA_FENCE}bash" '# a comment, not a heading' '## not a heading either' 'in fence' "$SA_FENCE" 'after fence' \
  '## 1b. Put in between' 'in between' '## 2. Two' 'in two' '# Top' 'in top' > "$WORK/sa-sections.md"
assert_eq "a section ends at the next heading of the same level, whatever it is called" \
  "## 1. One|in one|### 1.1 Sub|in sub|${SA_FENCE}bash|# a comment, not a heading|## not a heading either|in fence|${SA_FENCE}|after fence|" \
  "$(sa_section "$WORK/sa-sections.md" '^## 1\. ' | tr '\n' '|')"
assert_eq "… a deeper section ends at a heading of a higher level" "### 1.1 Sub|in sub|${SA_FENCE}bash|# a comment, not a heading|## not a heading either|in fence|${SA_FENCE}|after fence|" \
  "$(sa_section "$WORK/sa-sections.md" '^### 1\.1 ' | tr '\n' '|')"
assert_eq "… the last section of its level ends at a higher heading" "## 2. Two|in two|" "$(sa_section "$WORK/sa-sections.md" '^## 2\. ' | tr '\n' '|')"
assert_eq "… and a heading that is not there gives nothing" "" "$(sa_section "$WORK/sa-sections.md" '^## 9\. ')"
SA_S3=$(sa_section "$SA_WRAP" '^## 3\. Propose')
SA_S4=$(sa_section "$SA_WRAP" '^## 4\. Apply')
SA_S5=$(sa_section "$SA_WRAP" '^## 5\. Close-out')
assert_eq "the wrapper's steps 3, 4 and 5 are found, each with one heading of its level" "1 1 1" \
  "$(printf '%s\n' "$SA_S3" | grep -c '^## ') $(printf '%s\n' "$SA_S4" | grep -c '^## ') $(printf '%s\n' "$SA_S5" | grep -c '^## ')"
SA_CALL='spec-change.py" scrub-authors --cwd "$CWD"'
assert_grep "the wrapper's step 3 runs scrub-authors" "$SA_CALL" "$SA_S3"
assert_grep "the wrapper's step 5 runs scrub-authors" "$SA_CALL" "$SA_S5"
SA_L_ARCH=$(printf '%s\n' "$SA_S5" | grep -n '^2\. `spectra archive' | cut -d: -f1)
SA_L_CALL=$(printf '%s\n' "$SA_S5" | grep -nF "$SA_CALL" | cut -d: -f1)
SA_L_COMMIT=$(printf '%s\n' "$SA_S5" | grep -n '^4\. commit：`chore: archive' | cut -d: -f1)
assert_eq "… step 5 has one archive item, one scrub call and one archive-commit item" "1 1 1" \
  "$(printf '%s\n' "$SA_L_ARCH" | grep -c .) $(printf '%s\n' "$SA_L_CALL" | grep -c .) $(printf '%s\n' "$SA_L_COMMIT" | grep -c .)"
assert_true "… in step 5 after spectra archive and before the archive commit" \
  "[ -n '$SA_L_CALL' ] && [ '${SA_L_ARCH:-0}' -lt '${SA_L_CALL:-0}' ] && [ '${SA_L_CALL:-0}' -lt '${SA_L_COMMIT:-0}' ]"
SA_L4_UNPARK=$(printf '%s\n' "$SA_S4" | grep -n '"\$SPECTRA" unpark "\$CHANGE"' | cut -d: -f1)
SA_L4_CALL=$(printf '%s\n' "$SA_S4" | grep -nF "$SA_CALL" | cut -d: -f1)
SA_L4_APPLY=$(printf '%s\n' "$SA_S4" | grep -n 'Skill(skill="spectra-apply"' | cut -d: -f1)
assert_eq "… step 4 has one unpark line, one scrub call and one apply call" "1 1 1" \
  "$(printf '%s\n' "$SA_L4_UNPARK" | grep -c .) $(printf '%s\n' "$SA_L4_CALL" | grep -c .) $(printf '%s\n' "$SA_L4_APPLY" | grep -c .)"
assert_true "… in step 4 after the unpark and before spectra-apply (spectra park moves the change out of the tree)" \
  "[ -n '$SA_L4_CALL' ] && [ '${SA_L4_UNPARK:-0}' -lt '${SA_L4_CALL:-0}' ] && [ '${SA_L4_CALL:-0}' -lt '${SA_L4_APPLY:-0}' ]"
assert_grep "the wrapper's step 3 runs scrub-authors on the go-on-with branch too" 'scrub-authors' \
  "$(printf '%s\n' "$SA_S3" | grep -F '`go on with <名稱>`')"

echo "spec-change: scrub-authors (Example: the close-out order restated by idd-implement and idd-all)"
SA_SKILLS="$HERE/../../../skills"
SA_ORDER=$("$PY" -c 'import sys
rows = []
for path in sys.argv[1:]:
    for line in open(path, encoding="utf-8"):
        if "spectra archive" in line and "→ commit" in line:
            a, s, c = line.find("spectra archive"), line.find("scrub-authors"), line.find("→ commit")
            rows.append("ok" if a < s < c else "out-of-order")
print(len(rows), " ".join(sorted(set(rows))))' "$SA_SKILLS/idd-implement/SKILL.md" "$SA_SKILLS/idd-all/SKILL.md")
assert_eq "idd-implement and idd-all restate the close-out order three times, each with scrub-authors between the archive and the commit" "3 ok" "$SA_ORDER"
SA_IDDALL_PROPOSE=$(sa_section "$SA_SKILLS/idd-all/SKILL.md" '^#### Step 3b\.3: Propose')
assert_grep "idd-all runs scrub-authors after its own propose" "$SA_CALL" "$SA_IDDALL_PROPOSE"
SA_IDDALL_APPLY=$(sa_section "$SA_SKILLS/idd-all/SKILL.md" '^#### Step 3b\.4: Apply')
assert_eq "idd-all's Step 3b.3 and Step 3b.4 are found, each with one heading of its level" "1 1" \
  "$(printf '%s\n' "$SA_IDDALL_PROPOSE" | grep -c '^#### ') $(printf '%s\n' "$SA_IDDALL_APPLY" | grep -c '^#### ')"
SA_A_CALL=$(printf '%s\n' "$SA_IDDALL_APPLY" | grep -nF "$SA_CALL" | head -1 | cut -d: -f1)
SA_A_APPLY=$(printf '%s\n' "$SA_IDDALL_APPLY" | grep -n 'Skill(skill="spectra-apply"' | head -1 | cut -d: -f1)
assert_true "idd-all runs scrub-authors before its own spectra-apply" \
  "[ -n '$SA_A_CALL' ] && [ -n '$SA_A_APPLY' ] && [ '$SA_A_CALL' -lt '$SA_A_APPLY' ]"
SA_IMPL4=$("$PY" -c 'import sys
rows = [l for l in open(sys.argv[1], encoding="utf-8") if "spectra unpark" in l and "spectra-apply" in l]
ok = [l for l in rows if l.find("spectra unpark") < l.find("scrub-authors") < l.find("spectra-apply")]
print(len(rows), len(ok))' "$SA_SKILLS/idd-implement/SKILL.md")
assert_eq "idd-implement's restated step 4 names scrub-authors between the unpark and spectra-apply" "1 1" "$SA_IMPL4"

echo "spec-change: common behaviour"
mkdir -p "$WORK/not-git"
run archived --file "$(comment c-arch "$SPEC1")" --cwd "$WORK/not-git" --ref HEAD
assert_eq "archived: not a git repository → error" error "$(printf '%s' "$OUT" | field status)"
assert_exit "archived: not a git repository → exit 2" 2 "$RC"
run links --cwd "$WORK/not-git" --base HEAD
assert_eq "links: not a git repository → error" error "$(printf '%s' "$OUT" | field status)"
assert_exit "links: not a git repository → exit 2" 2 "$RC"
run preflight --cwd "$WORK/not-git" --can-write yes
assert_eq "preflight: not a git repository → error" error "$(printf '%s' "$OUT" | field status)"
assert_exit "preflight: not a git repository → exit 2" 2 "$RC"
linked_repo c-badspec; printf '\377\376 not utf-8 \377\n' > "$REPO/openspec/specs/cap/spec.md"; commit >/dev/null
run links --cwd "$REPO" --base "$BASE"
assert_eq "links: a spec file that cannot be decoded → error, not ok" error "$(printf '%s' "$OUT" | field status)"
assert_exit "links: a spec file that cannot be decoded → exit 2" 2 "$RC"
for opt in "archived --file $WORK/c-arch.md --cwd $WORK --ref" "links --cwd $WORK --base" "links --cwd $WORK --base HEAD --head"; do
  # shellcheck disable=SC2086
  run $opt --output=x
  assert_exit "a revision that starts with a dash is a usage error ($(printf '%s' "$opt" | cut -d' ' -f1))" 64 "$RC"
done
run bogus
assert_exit "an unknown subcommand is a usage error" 64 "$RC"
run
assert_exit "no subcommand is a usage error" 64 "$RC"

print_summary spec-change
