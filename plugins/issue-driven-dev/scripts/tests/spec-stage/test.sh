#!/usr/bin/env bash
# spec-stage suite — the spec stage of a run goes on by itself where going on is safe, and loses nothing of a spec:
#   links        markers in Spectra's own form (#754); an exempt issue in a repository without specs (#660)
#   preflight    the owner keeps no specs (#626)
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

echo "spec-stage: links on an exempt issue in a repository without specs (#660)"
# spec-example: spec-on-every-issue / the link check of an issue that declares no change
decl() { printf '%s\n## Implementation Complete\n\n%s\n' "$MARK" "$1" > "$W/ic.md"; }
nospec() { # label declaration want-status want-exit
  decl "$2"; links --file "$W/ic.md"; assert_eq "$1 → $3" "$3" "$(f .status)"; assert_exit "$1 → exit $4" "$4" "$RC"
}
repo; echo x > "$R/analysis.py"; commit
nospec "no specs, no behaviour change" '**Spec**: no behaviour change' ok 0
assert_grep "… with the form as the reason" "no-behaviour-change" "$(f .reason)"
nospec "no specs, third-party clone" '**Spec**: third-party clone' ok 0
nospec "no specs, a change is declared" '**Spec**: change idd-1-x' error 2
nospec "no specs, an invalid line" '**Spec**: whatever' error 2
printf 'an old comment\n' > "$W/ic.md"; links --file "$W/ic.md"; assert_eq "no specs, a comment from before the rule → ok" ok "$(f .status)"
links; assert_eq "no specs, no comment given → error, as before" error "$(f .status)"
links --file "$W/absent.md"; assert_eq "the comment cannot be read → error" error "$(f .status)"
repo; mkdir -p "$R/openspec/specs/cap"; printf '### Requirement: Alpha\n\nIt SHALL.\n' > "$R/openspec/specs/cap/spec.md"; commit specs
nospec "a spec was added without a check, no behaviour change declared" '**Spec**: no behaviour change' missing 1
B=$(git -C "$R" rev-parse HEAD); git -C "$R" rm -qr openspec; commit "specs gone"
nospec "the specs were removed in the range" '**Spec**: no behaviour change' error 2
assert_grep "idd-verify hands the declaration to the link check" 'links --base "$BASE_SHA" --head "$FROZEN_SHA" --file "$SPEC_IC"' "$(cat "$VERIFY")"

echo "spec-stage: an owner who keeps no specs says so once (#626)"
# spec-example: spec-on-every-issue / the spec field of the configuration
BIN="$W/bin"; mkdir -p "$BIN"; printf '#!/bin/sh\necho body\n' > "$BIN/spectra"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$BIN/spectra"
pf() { run env PATH="$BIN:$PATH" python3 "$SC" preflight --cwd "${D:-$R}" --can-write "${1:-yes}"; }
cfg() { mkdir -p "$R/.claude/.idd"; printf '%s' "$1" > "$R/.claude/.idd/local.json"; }
sp() { # label config can-write want-status want-exit
  cfg "$2"; pf "$3"; assert_eq "$1 → $4" "$4" "$(f .status)"; assert_exit "$1 → exit $5" "$5" "$RC"
}
repo
sp 'spec "none"' '{"spec": "none"}' yes declined 0
sp 'spec "none" without write access' '{"spec": "none"}' no third-party 0
sp 'no spec field' '{"github_repo": "o/r"}' yes init-openspec 1
sp 'spec null' '{"spec": null}' yes init-openspec 1
sp 'another value' '{"spec": "off"}' yes error 2
assert_grep "… names the one valid value" '"none"' "$(f .message)"
sp 'not a string' '{"spec": false}' yes error 2
sp 'written twice' '{"spec": "none", "spec": "none"}' yes error 2
sp 'a file that is not JSON' '{"spec": ' yes init-openspec 1
cfg '{"spec": "none"}'; mkdir -p "$R/sub"; git_fixture_init "$R/sub" -b main; D="$R/sub" pf
assert_eq "a repository below the one with the configuration → declined" declined "$(f .status)"
git -C "$R" worktree add -q "$W/linked" -b side; D="$W/linked" pf; assert_eq "a linked worktree reads the main tree's configuration → declined" declined "$(f .status)"
# spec-example: spec-on-every-issue / declaring that the owner keeps no specs
decl '**Spec**: declined by the repository owner'
run python3 "$SC" declared --file "$W/ic.md"; assert_eq "declared reads the fourth form" "declined|0" "$(f .form)|$RC"
run python3 "$SC" archived --file "$W/ic.md" --cwd "$R" --ref HEAD; assert_eq "archived: nothing to archive" "pass|0" "$(f .status)|$RC"
repo; echo x > "$R/x"; commit; links --file "$W/ic.md"; assert_eq "links: nothing to link" "ok|0" "$(f .status)|$RC"
printf '[{"author_association":"OWNER","body":"## Implementation Plan (Plan tier)\\n\\n**Spec plan**: declined by the repository owner"}]' > "$W/c.json"
run python3 "$SC" plan --comments "$W/c.json"; assert_eq "plan reads it, as an approved plan" "declined|true|0" "$(f .form)|$(f .approved_plan)|$RC"
for x in "$REF" "$ALL"; do
  awk '/^#### Step 3b.0: Spec preflight|^## 1\. /{h=1} h && /^```bash$/{b=1; next} b && /^```$/{exit} b' "$x" > "$W/pf.sh"
  assert_grep "$(basename "$(dirname "$x")"): the preflight block lets declined:0 through" "declined:0" "$(cat "$W/pf.sh")"
  assert_grep "… and the table says what to do" '`declined`' "$(cat "$x")"
done
assert_grep "idd-verify knows the form" "legacy|declined|invalid" "$(cat "$VERIFY")"
assert_grep "… skips the review rules for it" "third-party-clone or declined" "$(cat "$VERIFY")"
assert_grep "… and adds no Blocking row for it" '`declined`' "$(grep -F '**規格對照（#480，code profile）**' "$VERIFY")"
assert_grep "the configuration reference describes the field" '### `spec` field (#626)' "$(cat "$PLUGIN/references/config-protocol.md")"

print_summary "spec-stage"
