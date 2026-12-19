#!/usr/bin/env bash
# spec-stage suite — the spec stage of a run goes on by itself where going on is safe, and loses nothing of a spec:
#   links        markers in Spectra's own form (#754); an exempt issue in a repository without specs (#660)
#   preflight    the owner keeps no specs (#626); Spectra prints the text of its skills (#648)
#   the contract an issue that needs no spec goes on without Spectra (#544); Spectra's skills in another
#                directory or without the skill files (#513, #613)
#   init         the spec directory is made and committed by the run (#503)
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

echo "spec-stage: an issue that needs no spec goes on without a spec directory (#544)"
# spec-example: spec-on-every-issue / what a missing spec directory or command holds
S1="$(section "$REF" '## 1\. ' '## 2\. ')"
for st in init-openspec install-spectra; do
  row="$(printf '%s\n' "$S1" | grep -F "| \`$st\` |")"
  assert_grep "contract step 1, $st: the question of step 2 comes first" "先做第 2 步的判斷" "$row"
done
assert_grep "a linked worktree still stops" "停下，不建立任何 artifact" "$(printf '%s\n' "$S1" | grep -F '| `linked-worktree` |')"
S06="$(section "$IMPL" '### Step 0.6: ' '### Step 1: ')"
assert_grep "idd-implement asks the same question first" "先決定這張 issue 留下什麼" "$S06"
assert_grep "idd-all's Spectra tier always writes a spec: it makes the directory" "建立規格目錄" "$(section "$ALL" '#### Step 3b.0: ' '#### Step 3b.0.5: ')"

echo "spec-stage: the text of Spectra's skills (#648, #613)"
# spec-example: spec-on-every-issue / the preflight asks Spectra for the text of its skills
fake() { # body of `instructions --skill` → a stand-in spectra in $W/fk
  mkdir -p "$W/fk"; printf '#!/bin/sh\n[ "$1 $2" = "instructions --skill" ] || exit 1\necho "$3" >> "$FK_LOG"\n%s\n' "$1" > "$W/fk/spectra"
  python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/fk/spectra"; : > "$W/fk.log"
}
pfk() { run env PATH="$W/fk:$PATH" FK_LOG="$W/fk.log" python3 "$SC" preflight --cwd "$R" --can-write yes; }
repo; mkdir -p "$R/openspec"
fake 'echo text'; pfk; assert_eq "all three print: ready" "ready|0" "$(f .status)|$RC"
assert_eq "… the names have no spectra- prefix" "propose apply verify" "$(paste -s -d ' ' "$W/fk.log")"
for bad in 'echo "Unknown skill" >&2; exit 1' 'exit 0' '[ "$3" = verify ] && exit 2; echo text'; do
  fake "$bad"; pfk; assert_eq "'$bad' → install-spectra, nothing to install" "install-spectra||1" "$(f .status)|$(f .install)|$RC"
  assert_grep "… the message says to update" "update Spectra" "$(f .message)"
done
# spec-example: spec-on-every-issue / which way Spectra's skills are run
SK="$(section "$REF" '### 呼叫 Spectra 的 skill' '## 2\. ')"
printf '%s\n' "$SK" | awk '/^```bash$/{b=1; next} /^```$/{b=0} b' > "$W/way.sh"
way() { OUT=$(cd "$1" && CWD="$2" bash --norc --noprofile "$W/way.sh" 2>&1); }
repo; A="$R"; mkdir -p "$A/sub"; repo
way "$A" "$A"; assert_eq "the run works in the session's directory" "→ spectra skills: Skill tool, when the session lists them" "$OUT"
way "$A/sub" "$A"; assert_eq "… also from a directory below it" "→ spectra skills: Skill tool, when the session lists them" "$OUT"
way "$A" "$R"; assert_eq "the run works in another clone (--cwd, #513)" "→ spectra skills: instructions" "$OUT"
way "$W" "$R"; assert_eq "the session is not in a repository" "→ spectra skills: instructions" "$OUT"
way "$A" ""; assert_eq "CWD is lost" "→ spectra skills: instructions" "$OUT"
assert_grep "the text is read in \$CWD" 'cd "$CWD" && "$SPECTRA" instructions --skill' "$SK"
assert_grep "… without the prefix" "不帶 \`spectra-\`" "$SK"
assert_grep "Implementation Complete says which way was taken" "Implementation Complete" "$SK"
assert_grep "the close-out's verify goes the same way" "呼叫 Spectra 的 skill" "$(section "$REF" '## 5\. ' '## 6\. ')"
assert_grep "idd-all's Spectra tier follows it" "呼叫 Spectra 的 skill" "$(section "$ALL" '### Phase 3b: ' '#### Step 3b.0: ')"

echo "spec-stage: the run makes the spec directory itself (#503)"
# spec-example: spec-on-every-issue / what init makes and commits
mkdir -p "$W/in"; cat > "$W/in/spectra" <<'SP'
#!/bin/sh
# what Spectra 3.1.0 does: skill files are overwritten, settings.json is rewritten, CLAUDE.md gets a block in front
echo "$(pwd -P)|$*" >> "$IN_LOG"
[ "$1" = init ] || { [ "$1" = instructions ] && echo text; exit 0; }
[ -n "${IN_FAIL:-}" ] && { echo "boom" >&2; exit 1; }
mkdir -p docs/spectra/specs docs/spectra/changes/archive; : > docs/spectra/specs/.gitkeep; : > docs/spectra/changes/archive/.gitkeep
printf 'spec_dir: docs/spectra\n' > .spectra.yaml; printf '\n.spectra/\n' >> .gitignore
case "$*" in *"--tools claude"*)
  mkdir -p .claude/skills/spectra-propose; echo generated > .claude/skills/spectra-propose/SKILL.md
  printf '{"includeGitInstructions": false}' > .claude/settings.json
  { echo '<!-- SPECTRA -->'; cat CLAUDE.md 2>/dev/null; } > c.tmp; mv c.tmp CLAUDE.md ;;
esac
SP
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/in/spectra"
init() { : > "$W/in.log"; run env PATH="$W/in:$PATH" IN_LOG="$W/in.log" "$@" python3 "$SC" init --cwd "$R" --issue 7; }
files() { git -C "$R" show --name-only --format= HEAD | sort | paste -s -d ' ' -; }
repo; init
assert_eq "a new repository: ok" "ok|0" "$(f .status)|$RC"
assert_eq "… with --tools claude, at the top" "$R|init --tools claude" "$(head -1 "$W/in.log")"
assert_eq "… one commit holds what was made" ".claude/skills/spectra-propose/SKILL.md .gitignore .spectra.yaml CLAUDE.md docs/spectra/changes/archive/.gitkeep docs/spectra/specs/.gitkeep" "$(files)"
assert_grep "… and names the issue" "(#7)" "$(git -C "$R" log -1 --format=%s)"
assert_eq "… nothing is left over, settings.json included" "" "$(git -C "$R" status --porcelain)"
run env PATH="$W/in:$PATH" IN_LOG="$W/in.log" python3 "$SC" preflight --cwd "$R" --can-write yes; assert_eq "… the preflight then answers ready" ready "$(f .status)"
H=$(git -C "$R" rev-parse HEAD); init; assert_eq "run again: ok, no second commit" "ok|$H" "$(f .status)|$(git -C "$R" rev-parse HEAD)"
assert_eq "… and Spectra is not asked to init again" "" "$(grep '|init' "$W/in.log")"
repo; mkdir -p "$R/.claude/skills/spectra-propose"; echo mine > "$R/.claude/skills/spectra-propose/SKILL.md"; echo '{"includeGitInstructions": true}' > "$R/.claude/settings.json"; echo '# mine' > "$R/CLAUDE.md"; commit
init; assert_eq "skill files are there already: kept, and --tools is not passed" "mine|$R|init" "$(cat "$R/.claude/skills/spectra-propose/SKILL.md")|$(head -1 "$W/in.log")"
repo; mkdir -p "$R/.claude"; printf '{bad' > "$R/.claude/settings.json"; echo '# mine' > "$R/CLAUDE.md"; commit
init; assert_eq "settings.json keeps its bytes" "{bad" "$(cat "$R/.claude/settings.json")"; assert_grep "… CLAUDE.md keeps its text" "# mine" "$(cat "$R/CLAUDE.md")"
repo; echo '# mine' > "$R/CLAUDE.md"; commit; echo 'not committed' >> "$R/CLAUDE.md"; echo other > "$R/other.txt"; git -C "$R" add other.txt
init; assert_eq "CLAUDE.md had changes of its own: left out of the commit and named" "ok|CLAUDE.md" "$(f .status)|$(f '.left | join(",")')"
refute_grep "… the commit has neither it nor the file that was staged" "CLAUDE.md other.txt" "$(files)"
assert_eq "… which is still staged" "A  other.txt" "$(git -C "$R" status --porcelain -- other.txt)"
assert_grep "… and the change of its own is still there" "not committed" "$(cat "$R/CLAUDE.md")"
repo; H=$(git -C "$R" rev-parse HEAD); init IN_FAIL=1; assert_eq "Spectra fails: error, no commit" "error|2|$H" "$(f .status)|$RC|$(git -C "$R" rev-parse HEAD)"
repo; echo docs/ > "$R/.gitignore"; commit; init; assert_eq "git ignores the directory: error" "error|2" "$(f .status)|$RC"
repo; git -C "$R" worktree add -q "$W/lw" -b lw; R="$W/lw"; init; assert_eq "a linked worktree: error, Spectra is not run" "error|" "$(f .status)|$(cat "$W/in.log")"
run env PATH="$W/in:$PATH" python3 "$SC" init --cwd "$R" --issue x; assert_exit "a bad issue number is a usage error" 64 "$RC"
assert_grep "the contract runs it" 'spec-change.py" init --cwd "$CWD" --issue' "$(section "$REF" '### 建立規格目錄' '### 呼叫 Spectra 的 skill')"

print_summary "spec-stage"
