#!/usr/bin/env bash
# spec-stage suite — the spec stage of a run goes on by itself where going on is safe, and loses nothing of a spec:
#   links        markers in Spectra's own form (#754); an exempt issue in a repository without specs (#660);
#                a trace block alone is no change of a requirement (#912)
#   preflight    the owner keeps no specs (#626); Spectra prints the text of its skills (#648)
#   the contract an issue that needs no spec goes on without Spectra (#544); Spectra's skills in another
#                directory or without the skill files (#513, #613)
#   init         the spec directory is made and committed by the run (#503)
#   delta-check  what an archive would drop or not apply, found while the change is still open (#557, #617)
#   archive-settle  the main specs hold what the change said (#557, #617); a capability left without a
#                requirement is removed (#664); the trace blocks name only files of the issue (#678); those of
#                earlier changes are put back (#913); every added or modified requirement has one (#915);
#                what only shows how a block begins is text (#912), also in specs made by random_specs.py
#   the contract's Implementation Complete carries the checklist (#551)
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
REF="$PLUGIN/references/spec-wrapper.md"
IMPL="$PLUGIN/skills/idd-implement/SKILL.md"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
VERIFY="$PLUGIN/skills/idd-verify/SKILL.md"
REF_TXT="$(cat "$REF")"
MARK='<!-- idd:comment type=implementation-complete -->'

repo() { # → R, a new repository with one commit
  R=$(git_fixture_mktemp) || exit 1; git_fixture_init "$R" -b main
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
lk "an Example, marked under a Scenario it no longer stands under" "$EX"'\n#### Scenario: second\n\n- **WHEN** y\n' '# spectra-scenario: cap / second / one' missing
lk "an Example under the second Scenario" '#### Scenario: first\n\n- **WHEN** x\n\n#### Scenario: second\n\n- **WHEN** y\n\n##### Example: one\n\ntext\n' '# spectra-scenario: cap / second / one' ok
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

echo "spec-stage: links on a requirement whose trace block changed (#912)"
# spectra-scenario: spec-on-every-issue / a change that only corrects trace blocks / which edits of a requirement the link check reads as a change
ed() { # label, the requirement at the base, the same at the head, want — it has neither an Example nor a marked test
  repo; mkdir -p "$R/openspec/specs/cap"; printf '## Requirements\n\n%b' "$2" > "$R/openspec/specs/cap/spec.md"; commit; B=$(git -C "$R" rev-parse HEAD)
  printf '## Requirements\n\n%b' "$3" > "$R/openspec/specs/cap/spec.md"; commit; links
  assert_eq "$1 → $4" "$4" "$(f .status)"
}
A_='### Requirement: Alpha\n\nIt SHALL.\n\nAlso this.\n'; T_='\n\n<!-- @trace\nsource: idd-1-x\nupdated: 2026-01-01\ncode:\n  - a.py\n-->\n'
ed "other files in the trace block" "$A_$T_" "$A_${T_/a.py/b.py}" ok
ed "the trace block is gone" "$A_$T_" "$A_" ok
ed "a trace block is new" "$A_" "$A_$T_" ok
ed "blank lines, a separator line, spaces at the end of a line" "$A_$T_" '### Requirement: Alpha\n\nIt SHALL.  \n\n\n---\nAlso this.\n'"$T_" ok
ed "one word and the trace block" "$A_$T_" "${A_/Also/Only}${T_/a.py/b.py}" missing
assert_eq "… it names the requirement" "Alpha|1" "$(f '.missing[0].requirement')|$RC"
ed "a trace block shown inside a code fence" "$A_\n\`\`\`$T_\`\`\`\n" "$A_\n\`\`\`${T_/a.py/b.py}\`\`\`\n" ok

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
assert_grep "… skips the review rules for it" 'NO_SPEC_RULES = ("third-party-clone", "legacy", "declined")' "$(cat "$PLUGIN/scripts/lib/reviewrules.py")"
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
assert_grep "a discuss that cannot be read does not stop the run: propose takes the Strategy" "略過 discuss" "$SK"
assert_grep "… idd-all says so where it calls discuss" "略過 discuss" "$(section "$ALL" '#### Step 3b.2: ' '#### Step 3b.3: ')"
assert_grep "idd-all's Spectra tier follows it" "呼叫 Spectra 的 skill" "$(section "$ALL" '### Phase 3b: ' '#### Step 3b.0: ')"
# spectra-scenario: spec-on-every-issue / a skill calls a Spectra skill outside the contract / every call says how it is run
# A call in a SKILL.md names the rule on its own line. Phase 3b of idd-all names it once, at its head (checked above).
unruled() { # SKILL.md files → the calls that do not name the rule
  for file in "$@"; do
    if [ "$file" = "$ALL" ]; then sed '/^### Phase 3b: /,/^### Phase 4/d' "$file"; else cat "$file"; fi \
      | grep -E 'Skill\(skill="spectra-' | grep -vF '照契約第 1 步的「呼叫 Spectra 的 skill」'
  done
}
assert_eq "every call of a Spectra skill in a SKILL.md names the rule (#560)" "" "$(unruled "$PLUGIN"/skills/*/SKILL.md)"
printf 'Skill(skill="spectra-apply", args="x")\n' > "$W/bare.md"
assert_eq "… a bare call is found" 'Skill(skill="spectra-apply", args="x")' "$(unruled "$W/bare.md")"
assert_eq "… and idd-implement has its two calls" 2 "$(grep -cE 'Skill\(skill="spectra-(propose|apply)"' "$IMPL")"
assert_grep "the contract's rule names idd-implement" '`idd-implement`' "$(printf '%s\n' "$SK" | grep -F '有兩種跑法')"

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
  { echo '<!-- SPECTRA:START v1 -->'; echo '<!-- SPECTRA:END -->'; echo; cat CLAUDE.md 2>/dev/null; } > c.tmp; mv c.tmp CLAUDE.md ;;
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
pin() { run env PATH="$W/in:$PATH" IN_LOG="$W/in.log" python3 "$SC" preflight --cwd "$R" --can-write yes; }
repo; echo docs/ > "$R/.gitignore"; commit; init; assert_eq "git ignores the directory: error" "error|2" "$(f .status)|$RC"
pin; assert_eq "… and the preflight does not call it ready afterwards" error "$(f .status)"
repo; echo '# mine' > "$R/CLAUDE.md"; commit; mkdir -p "$W/hooks"; printf '#!/bin/sh\nexit 1\n' > "$W/hooks/pre-commit"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/hooks/pre-commit"
git -C "$R" config core.hooksPath "$W/hooks"; init; assert_eq "a hook refuses the commit: error" "error|2" "$(f .status)|$RC"
pin; assert_eq "… the preflight sees that no commit holds the directory" "init-openspec|1" "$(f .status)|$RC"
git -C "$R" config --unset core.hooksPath; mkdir -p "$R/docs/spectra/changes/idd-7-x"; echo p > "$R/docs/spectra/changes/idd-7-x/proposal.md"; init
assert_eq "… init then commits what was made, without running Spectra again" "ok|" "$(f .status)|$(grep '|init' "$W/in.log")"
assert_eq "… CLAUDE.md with Spectra's section included, an open change not" ".claude/skills/spectra-propose/SKILL.md .gitignore .spectra.yaml CLAUDE.md docs/spectra/changes/archive/.gitkeep docs/spectra/specs/.gitkeep" "$(files)"
pin; assert_eq "… and the preflight answers ready" ready "$(f .status)"
repo; echo '# mine' > "$R/CLAUDE.md"; commit; git -C "$R" config core.hooksPath "$W/hooks"; init; git -C "$R" config --unset core.hooksPath; echo 'my own line' >> "$R/CLAUDE.md"; init
assert_eq "… a CLAUDE.md with more than Spectra's section stays out and is named" "ok|CLAUDE.md" "$(f .status)|$(f '.left | join(",")')"
repo; git -C "$R" worktree add -q "$W/lw" -b lw; R="$W/lw"; init; assert_eq "a linked worktree: error, Spectra is not run" "error|" "$(f .status)|$(cat "$W/in.log")"
run env PATH="$W/in:$PATH" python3 "$SC" init --cwd "$R" --issue x; assert_exit "a bad issue number is a usage error" 64 "$RC"
assert_grep "the contract runs it" 'spec-change.py" init --cwd "$CWD" --issue' "$(section "$REF" '### 建立規格目錄' '### 呼叫 Spectra 的 skill')"

echo "spec-stage: idd-plan in a repository without a spec directory (#503)"
# spec-example: spec-on-every-issue / who makes the spec directory
PNOTE="$(grep -F '先寫規格（#480' "$PLUGIN/skills/idd-plan/SKILL.md")"
assert_grep "idd-plan leaves the spec directory to idd-implement" "\`init-openspec\` 時本 skill 不建" "$PNOTE"
assert_grep "… and does not look for an open change, which Spectra cannot list there" "也不跑下面的查詢" "$PNOTE"
assert_grep "the contract says the same" "\`idd-plan\` 這時還沒有 branch，不跑" "$REF_TXT"
# zsh passes an unquoted ${X:+--flag "$X"} as one word, which spec-change.py refuses: a run from idd-plan stopped here
LOOK="$(grep -F 'spec-change.py" plan --comments "$C_JSON"' "$IMPL" | sed 's/^> *&& //; s/; echo .*//')"
printf '[]' > "$W/none.json"
for sh in bash zsh; do
  shp="$(command -v "$sh")" || continue; nf=(); [ "$sh" = bash ] || nf=(-f)
  OUT=$(CLAUDE_PLUGIN_ROOT="$RUN_ROOT" C_JSON="$W/none.json" SPEC_CHANGE=idd-7-x "$shp" ${nf[@]+"${nf[@]}"} -c "$LOOK" 2>&1); assert_eq "$sh: idd-implement hands the change name over" mismatch "$(f .form)"
  OUT=$(CLAUDE_PLUGIN_ROOT="$RUN_ROOT" C_JSON="$W/none.json" SPEC_CHANGE= "$shp" ${nf[@]+"${nf[@]}"} -c "$LOOK" 2>&1); assert_eq "$sh: … and none when there is none" none "$(f .form)"
done

echo "spec-stage: what the archive would lose, before it runs (#557, #617)"
# A stand-in spectra whose `validate` prints $VAL_OUT and exits $VAL_RC. The main specs an archive leaves are
# written by hand, as Spectra 3.1.0 left them in a trial run.
mkdir -p "$W/val"; printf '#!/bin/sh\nprintf "%%s\\n" "${VAL_OUT:-}"\nexit "${VAL_RC:-0}"\n' > "$W/val/spectra"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/val/spectra"
change() { # delta text → an open change idd-7-x with one capability
  mkdir -p "$R/openspec/changes/idd-7-x/specs/cap"; printf '%b' "$1" > "$R/openspec/changes/idd-7-x/specs/cap/spec.md"
}
dc() { run env PATH="$W/val:$PATH" "$@" python3 "$SC" delta-check --cwd "$R" --change idd-7-x; }
REQ_A='### Requirement: Alpha\n\nIt SHALL.\n'
# spec-example: spec-on-every-issue / sections of a delta that an archive drops
repo; change "## Purpose\n\nWhy.\n\n### Shared\n\nfixture\n\n## ADDED Requirements\n\n$REQ_A"; dc
assert_eq "Purpose with a subsection, ADDED: ok" "ok|0" "$(f .status)|$RC"
change "## Purpose\n\nWhy.\n\n## Fixture\n\ntext\n\n## ADDED Requirements\n\n$REQ_A"; dc
assert_eq "a third section: fix" "fix|1" "$(f .status)|$RC"
assert_grep "… it names the section" "Fixture" "$(f '.fix[0].what')"; assert_grep "… and where to put it" "### Fixture" "$(f '.fix[0].what')"
assert_eq "… and the file" "openspec/changes/idd-7-x/specs/cap/spec.md" "$(f '.fix[0].file')"
change "## ADDED Requirements\n\n$REQ_A\n\`\`\`\n## Not a heading\n\`\`\`\n"; dc; assert_eq "a heading inside a code fence: ok" ok "$(f .status)"
mkdir -p "$R/openspec/specs/cap"; printf '## Purpose\n\nx\n\n## Fixture\n\nold\n\n## Requirements\n' > "$R/openspec/specs/cap/spec.md"
change "## Fixture\n\ntext\n\n## ADDED Requirements\n\n$REQ_A"; dc; assert_eq "the main spec has a section of that name: still fix, the text of the delta is dropped" fix "$(f .status)"
run env PATH="$W/val:$PATH" python3 "$SC" delta-check --cwd "$R" --change idd-9-none; assert_eq "no such open change: error" "error|2" "$(f .status)|$RC"
# spec-example: spec-on-every-issue / renames that an archive does not apply
rn() { change "## RENAMED Requirements\n\n$2"; dc; assert_eq "$1 → $3" "$3" "$(f .status)"; }
repo; rn "no backticks, TO indented under FROM" '- FROM: ### Requirement: Old\n  TO: ### Requirement: New\n' ok
rn "both in backticks" '- FROM: `### Requirement: Old`\n- TO: `### Requirement: New`\n' fix
assert_grep "… it shows the form that is applied" "- FROM: ### Requirement: Old" "$(f '.fix[0].what')"
rn "TO as an item of its own" '- FROM: ### Requirement: Old\n- TO: ### Requirement: New\n' fix
rn "FROM without TO" '- FROM: ### Requirement: Old\n' fix
rn "two renames, one in backticks" '- FROM: ### Requirement: Old\n  TO: ### Requirement: New\n- FROM: `### Requirement: A`\n  TO: `### Requirement: B`\n' fix
W1='  warn: specs/cap/spec.md: Archive would refuse the delta for x: Delta for cap declares 1 MODIFIED operation(s) but 0 applied; the main spec does not hold'
change "## MODIFIED Requirements\n\n$REQ_A"; dc VAL_OUT="$W1"
assert_eq "validate warns that an operation is not applied: fix" fix "$(f .status)"; assert_grep "… with Spectra's line" "declares 1 MODIFIED operation(s) but 0 applied" "$(f '.fix[0].what')"
refute_grep "… and no word about renames: this delta has none" "3.1.0" "$(f '.fix[0].what')"
change "## RENAMED Requirements\n\n- FROM: ### Requirement: Old\n  TO: ### Requirement: Alpha\n\n## MODIFIED Requirements\n\n$REQ_A"; dc VAL_OUT="$W1"
assert_grep "the same line about a delta with a rename: the two names are explained" "3.1.0" "$(f '.fix[0].what')"
dc VAL_OUT="  error: bad delta" VAL_RC=1; assert_eq "validate fails: fix" fix "$(f .status)"; assert_grep "… with its output" "bad delta" "$(f '.fix[0].what')"
echo "spec-stage: Examples the link check would refuse after the archive (#657)"
# spec-example: spec-on-every-issue / Examples that fail the link check after the archive
X1='\n#### Scenario: s\n\n- **WHEN** x\n\n##### Example: one\n\ntext\n'
sx() { # label delta want [needle]
  change "$2"; dc; assert_eq "$1 → $3" "$3" "$(f .status)"; [ -z "${4:-}" ] || assert_grep "… it says why" "$4" "$(f '.fix[0].what')"
}
repo; sx "one Example" "## ADDED Requirements\n\n$REQ_A$X1" ok
sx "no Example and the line" "## ADDED Requirements\n\n$REQ_A\nNo executable check: prose\n" ok
sx "an Example, and the line under the requirement itself" "## ADDED Requirements\n\n$REQ_A\nNo executable check: prose\n$X1" ok
sx "the line below the Example" "## ADDED Requirements\n\n$REQ_A$X1\nNo executable check: prose\n" fix "No executable check"
sx "the line only inside a code fence" "## ADDED Requirements\n\n$REQ_A$X1\n\`\`\`\nNo executable check: prose\n\`\`\`\n" ok
sx "two Examples with one title" "## ADDED Requirements\n\n$REQ_A$X1$X1" fix "more than once"
sx "one title in two requirements" "## ADDED Requirements\n\n$REQ_A$X1\n### Requirement: Beta\n\nIt SHALL.\n$X1" fix "more than once"
sx "an Example without a title" "## ADDED Requirements\n\n$REQ_A\n##### Example:\n\ntext\n" fix "no title"
mkdir -p "$R/openspec/specs/cap"; printf '%b' "## Purpose\n\nx\n\n## Requirements\n\n### Requirement: Old\n\nIt SHALL.\n$X1" > "$R/openspec/specs/cap/spec.md"
sx "a title that another requirement of the main spec has" "## ADDED Requirements\n\n$REQ_A$X1" fix "more than once"
sx "the requirement that has it is modified" "## MODIFIED Requirements\n\n### Requirement: Old\n\nIt SHALL do more.\n$X1" ok
sx "… or removed" "## REMOVED Requirements\n\n### Requirement: Old\n\n## ADDED Requirements\n\n$REQ_A$X1" ok
# PR #853 review: a rename alone keeps the text, and with it the Example
sx "… only renamed, so its Example stays" "## RENAMED Requirements\n\n- FROM: ### Requirement: Old\n  TO: ### Requirement: New\n\n## ADDED Requirements\n\n$REQ_A$X1" fix "more than once"
sx "… renamed and modified" "## RENAMED Requirements\n\n- FROM: ### Requirement: Old\n  TO: ### Requirement: New\n\n## MODIFIED Requirements\n\n### Requirement: New\n\nIt SHALL do more.\n\n## ADDED Requirements\n\n$REQ_A$X1" ok
S4C="$(section "$REF" '## 4\. ' '## 5\. ')"; S5C="$(section "$REF" '## 5\. ' '## 6\. ')"
assert_grep "the contract bounds the corrections" "最多改兩次" "$S4C"
assert_grep "the contract checks the delta before apply" 'spec-change.py" delta-check' "$S4C"
assert_grep "… and before the archive" 'spec-change.py" delta-check' "$S5C"

echo "spec-stage: the main specs after the archive (#557, #617)"
# spec-example: spec-on-every-issue / what the main specs hold after the archive
arch() { # delta main-spec-before main-spec-after ('' = the file is absent)
  repo; mkdir -p "$R/openspec/specs/cap" "$R/openspec/changes/archive/2026-01-02-idd-7-x/specs/cap"
  [ -z "$2" ] || printf '%b' "$2" > "$R/openspec/specs/cap/spec.md"; echo code > "$R/a.py"; commit "work (#7)"
  printf '%b' "$1" > "$R/openspec/changes/archive/2026-01-02-idd-7-x/specs/cap/spec.md"
  if [ -n "$3" ]; then mkdir -p "$R/openspec/specs/cap"; printf '%b' "$3" > "$R/openspec/specs/cap/spec.md"; fi
}
settle() { run python3 "$SC" archive-settle --cwd "$R" --change idd-7-x --issue 7; }
P0='## Purpose\n\nWhy.\n\n## Requirements\n\n'; REQ_B='### Requirement: Beta\n\nIt SHALL.\n'
arch "## ADDED Requirements\n\n$REQ_B" "$P0$REQ_A" "$P0$REQ_A\n$REQ_B"; settle; assert_eq "added and there: ok" "ok|0" "$(f .status)|$RC"
arch "## Purpose\n\nWhy.\n\n## Fixture\n\nx\n\n## ADDED Requirements\n\n$REQ_A" "" "$P0$REQ_A"; settle
assert_eq "a section of the delta is gone: mismatch" "mismatch|1" "$(f .status)|$RC"; assert_grep "… it names the section" "Fixture" "$(f '.mismatch | join(" ")')"
arch "## ADDED Requirements\n\n$REQ_B" "## Purpose\n\nx\n\n## Notes\n\ny\n\n## Requirements\n\n$REQ_A" "$P0$REQ_A\n$REQ_B"; settle
assert_grep "a section the main spec had is gone: mismatch" "Notes" "$(f '.mismatch | join(" ")')"
REN='## RENAMED Requirements\n\n- FROM: `### Requirement: Alpha`\n- TO: `### Requirement: Omega`\n'
arch "$REN" "$P0$REQ_A" "$P0$REQ_A"; settle; assert_eq "the rename was not applied: mismatch" mismatch "$(f .status)"; assert_grep "… it names the requirement" "Omega" "$(f '.mismatch | join(" ")')"
arch "$REN" "$P0$REQ_A" "$P0"'### Requirement: Omega\n\nIt SHALL.\n'; settle; assert_eq "the rename was applied: ok" ok "$(f .status)"
arch "## MODIFIED Requirements\n\n$REQ_B" "$P0$REQ_A" "$P0$REQ_A"; settle; assert_eq "modified, not there: mismatch" mismatch "$(f .status)"
arch "## REMOVED Requirements\n\n$REQ_A" "$P0$REQ_A\n$REQ_B" "$P0$REQ_A\n$REQ_B"; settle; assert_eq "removed, still there: mismatch" mismatch "$(f .status)"
repo; settle; assert_eq "the change is not in the archive: error" "error|2" "$(f .status)|$RC"
arch "## MODIFIED Requirements\n\n### Requirement: Alpha\n\nIt SHALL do more.\n" "$P0$REQ_A" "$P0$REQ_A"; settle
assert_eq "modified, still with the old text: mismatch" mismatch "$(f .status)"; assert_grep "… it names the requirement" "Alpha" "$(f '.mismatch | join(" ")')"
arch "## MODIFIED Requirements\n\n### Requirement: Alpha\n\nIt SHALL do more.\n" "$P0$REQ_A" "$P0"'### Requirement: Alpha\n\nIt SHALL do more.\n\n\n<!-- @trace\nsource: idd-7-x\nupdated: x\ncode:\n  - a.py\n-->\n\n---\n'"$REQ_B"; settle
assert_eq "modified, with the new text and a trace block: ok" ok "$(f .status)"
arch "## Purpose\n\nWhy.\n\n### Shared\n\nfixture\n\n## ADDED Requirements\n\n$REQ_A" "" "$P0$REQ_A"; settle
assert_eq "the heading is there and its text is not: mismatch" mismatch "$(f .status)"
arch "## ADDED Requirements\n\n$REQ_B" "## Purpose\n\nx\n\n## Notes\n\ny\n\n## Requirements\n\n$REQ_A" "## Purpose\n\nx\n\n## Notes\n\n## Requirements\n\n$REQ_A\n$REQ_B"; settle
assert_grep "a section the main spec had lost its text: mismatch" "Notes" "$(f '.mismatch | join(" ")')"
repo; mkdir -p "$R/openspec/specs/cap"; printf '%b' "$P0$REQ_A" > "$R/openspec/specs/cap/spec.md"; change "## Purpose\n\nAnother.\n\n## ADDED Requirements\n\n$REQ_B"; dc
assert_eq "delta-check: a new Purpose for a capability that has one" fix "$(f .status)"; assert_grep "… it says the archive keeps the old one" "keeps the Purpose" "$(f '.fix[0].what')"
assert_grep "the contract runs it after the archive" 'spec-change.py" archive-settle' "$S5C"
for x in "$IMPL" "$ALL"; do assert_grep "$(basename "$(dirname "$x")") restates it in the order" "archive-settle" "$(grep -F 'scrub-authors' "$x")"; done

echo "spec-stage: a capability that lost its last requirement (#664)"
# spec-example: spec-on-every-issue / a capability without a requirement after the archive
arch "## REMOVED Requirements\n\n$REQ_A" "$P0$REQ_A" "$P0"; settle
assert_eq "the file is removed and named" "ok|openspec/specs/cap/spec.md" "$(f .status)|$(f '.removed | join(",")')"; assert_file_absent "… with its directory" "$R/openspec/specs/cap"
B=$(git -C "$R" rev-parse HEAD); commit "archive (#7)"; links
assert_eq "it was the only capability: the link check of the commit passes" "ok|0" "$(f .status)|$RC"
arch "## REMOVED Requirements\n\n$REQ_A" "$P0$REQ_A" "$P0"; echo n > "$R/openspec/specs/cap/notes.txt"; settle
assert_file_absent "another file in the directory: the spec is removed" "$R/openspec/specs/cap/spec.md"; assert_file_exists "… and the other file stays" "$R/openspec/specs/cap/notes.txt"
arch "## REMOVED Requirements\n\n$REQ_A" "$P0$REQ_A\n$REQ_B" "$P0$REQ_B"; settle
assert_eq "a requirement is left: nothing is removed" "ok|" "$(f .status)|$(f '.removed | join(",")')"; assert_file_exists "… the file stays" "$R/openspec/specs/cap/spec.md"

echo "spec-stage: the trace blocks name files of the issue (#678)"
# spec-example: spec-on-every-issue / the files a trace block keeps
tr_() { # files under code:, one per argument → the block Spectra writes
  local x; printf '\n<!-- @trace\nsource: idd-7-x\nupdated: 2026-01-02\ncode:\n'; for x in "$@"; do printf '  - %s\n' "$x"; done; printf -- '-->\n'
}
listed() { sed -n 's/^  - //p' "$R/openspec/specs/cap/spec.md" | paste -s -d ' ' -; }
add() { echo x > "$R/$1"; git -C "$R" add -- "$1"; git -C "$R" commit -qm "$2"; }   # file message → a commit of that file only
block_of() { # change → its trace block in the main spec
  awk -v s="source: $1" '/^<!-- @trace$/ {b = ""; on = 0} {b = b $0 "\n"} $0 == s {on = 1} /^-->$/ && on {printf "%s", b; on = 0}' "$R/openspec/specs/cap/spec.md"
}
arch "## ADDED Requirements\n\n$REQ_B" "$P0$REQ_A" "$P0$REQ_A\n$REQ_B"; { tr_ a.py mail/private.md base.txt; } >> "$R/openspec/specs/cap/spec.md"; mkdir "$R/mail"; echo x > "$R/mail/private.md"; settle
assert_eq "an untracked file and one of another commit go, the issue's file stays" "a.py" "$(listed)"
assert_eq "… and are named" "base.txt,mail/private.md" "$(f '.untraced | join(",")')"
arch "## ADDED Requirements\n\n$REQ_B" "$P0$REQ_A" "$P0$REQ_A\n$REQ_B"; tr_ mail/private.md >> "$R/openspec/specs/cap/spec.md"; settle
assert_eq "nothing would be left: the issue's own files are listed" "a.py" "$(listed)"
arch "## ADDED Requirements\n\n$REQ_B" "$P0$REQ_A" "$P0$REQ_A\n$REQ_B"; tr_ mail/private.md >> "$R/openspec/specs/cap/spec.md"
add gone.py "more work (#7)"; git -C "$R" rm -q gone.py; git -C "$R" commit -qm "less work (#7)"; settle
assert_eq "… without a file that a later commit deleted" "a.py" "$(listed)"
arch "## ADDED Requirements\n\n$REQ_B" "$P0$REQ_A" "$P0$REQ_A\n$REQ_B"; tr_ mail/private.md base.txt >> "$R/openspec/specs/cap/spec.md"; git -C "$R" commit -q --amend -m "work without a number"; settle
assert_eq "no commit names the issue: tracked files stay" "base.txt" "$(listed)"
old7() { # a repository whose origin/main has an old commit of its own that names #7, for another issue
  repo; mkdir -p "$R/openspec/specs/cap"; printf '%b' "$P0$REQ_A" > "$R/openspec/specs/cap/spec.md"; echo o > "$R/old.txt"; commit "old work (#7)"
  [ -z "$1" ] || git -C "$R" update-ref "$1" HEAD
  echo code > "$R/a.py"; commit "$2"; mkdir -p "$R/openspec/changes/archive/2026-01-02-idd-7-x/specs/cap"
  printf '%b' "## ADDED Requirements\n\n$REQ_B" > "$R/openspec/changes/archive/2026-01-02-idd-7-x/specs/cap/spec.md"
  { printf '%b' "$P0$REQ_A\n$REQ_B"; tr_ a.py old.txt; } > "$R/openspec/specs/cap/spec.md"
}
old7 refs/remotes/origin/main "work (#7)"; settle; assert_eq "an old commit on the default branch names the same number: not this work" "a.py" "$(listed)"
old7 "" "work (o/issues#7)"; cfg '{"github_repo": "o/issues"}'; settle; assert_eq "no remote, the issue named with its repository: a bare number does not count" "a.py" "$(listed)"
arch "## ADDED Requirements\n\n$REQ_B" "$P0$REQ_A" "$P0$REQ_A\n$REQ_B"; tr_ mail/private.md | sed 's/idd-7-x/idd-6-y/' >> "$R/openspec/specs/cap/spec.md"; BEFORE="$(block_of idd-6-y)"; settle
assert_eq "the block of another change is left alone" "$BEFORE|mail/private.md" "$(block_of idd-6-y)|$(block_of idd-6-y | sed -n 's/^  - //p')"

echo "spec-stage: the trace blocks of earlier changes stay (#913)"
# spectra-scenario: spec-on-every-issue / a later change modifies a requirement that has a block / which trace blocks come back after the archive
CAP() { printf '%s' "$R/openspec/specs/cap/spec.md"; }
bl() { printf '<!-- @trace\\nsource: %s\\nupdated: 2026-01-01\\ncode:\\n  - %s\\ntests:\\n  - t.sh\\n-->' "$1" "$2"; }   # source file → a block, for %b
older() { # requirement → the changes named by its trace blocks, without the one being archived
  awk -v r="### Requirement: $1" '{sub(/\r$/, "")} $0 == r {on = 1; next} /^### Requirement: /{on = 0} on && /^source: / && $2 != "idd-7-x" {print $2}' "$(CAP)" | paste -s -d ' ' -
}
back() { # label, delta, main spec at HEAD, main spec after the archive, requirement, want: the older blocks it has then
  arch "$2" "$3" "$4"; settle; assert_eq "$1 → ${6:-none}" "ok|$6" "$(f .status)|$(older "$5")"
  cp "$(CAP)" "$W/once.md"; settle; assert_eq "… a second run writes nothing" "[]|same" "$(f '.trace_written | tostring')|$(cmp -s "$W/once.md" "$(CAP)" && echo same)"
}
OLD1="$(bl idd-1-x one.py)"; OLD2="$(bl idd-2-y two.py)"; OWN='<!-- @trace\nsource: idd-7-x\nupdated: 2026-01-02\ncode:\n  - a.py\n-->'
HA="$P0$REQ_A"; MORE='### Requirement: Alpha\n\nIt SHALL do more.\n'; MOD="## MODIFIED Requirements\n\n$MORE"; END="\n---\n$REQ_B"
MOVE="## RENAMED Requirements\n\n- FROM: ### Requirement: Alpha\n  TO: ### Requirement: Omega\n"; OMEGA='### Requirement: Omega\n\nIt SHALL.\n'
back "modified, its block is gone" "$MOD" "$HA\n\n$OLD1\n$END" "$P0$MORE$END" Alpha idd-1-x
assert_eq "… byte for byte" "$(printf '%b' "$OLD1")" "$(block_of idd-1-x)"
assert_eq "… Beta was not touched" "" "$(older Beta)"
arch "$MOD" "$HA\n\n$OLD1\n$END" "$P0$MORE$END"; settle; assert_eq "… and the answer names the requirement" "cap / Alpha" "$(f '.trace_written | join(",")')"
back "modified, only the block of this change" "$MOD" "$HA\n\n$OLD1\n$END" "$P0$MORE\n\n$OWN\n$END" Alpha idd-1-x
assert_eq "… it stands in front of that one, and nothing else changed" "$(printf '%b' "$P0$MORE\n\n$OLD1\n\n\n$OWN\n$END")" "$(cat "$(CAP)")"
arch "$MOD" "$HA\n\n$OLD1\n" "$P0$MORE\n$OWN\n"; settle; assert_eq "… with one blank line in front of it: that one stays" "$(printf '%b' "$P0$MORE\n$OLD1\n\n\n$OWN\n")" "$(cat "$(CAP)")"
back "it had two blocks" "$MOD" "$HA\n\n$OLD1\n\n\n$OLD2\n$END" "$P0$MORE$END" Alpha "idd-1-x idd-2-y"
back "the delta copied the block" "$MOD\n\n$OLD1\n" "$HA\n\n$OLD1\n$END" "$P0$MORE\n\n$OLD1\n$END" Alpha idd-1-x
back "renamed, the block is gone" "$MOVE" "$HA\n\n$OLD1\n$END" "$P0$OMEGA$END" Omega idd-1-x
assert_eq "… behind its last line, and nothing else changed" "$(printf '%b' "$P0$OMEGA\n\n$OLD1\n$END")" "$(cat "$(CAP)")"
back "renamed and modified" "$MOVE\n${MOD/Alpha/Omega}" "$HA\n\n$OLD1\n$END" "$P0${MORE/Alpha/Omega}$END" Omega idd-1-x
back "renamed, and a new Alpha added: the block goes to Omega" "$MOVE\n## ADDED Requirements\n\n$MORE" "$HA\n\n$OLD1\n$END" "$P0$OMEGA$END\n---\n$MORE" Omega idd-1-x
assert_eq "… and not to the new Alpha" "" "$(older Alpha)"
back "removed, and a new Alpha added" "## REMOVED Requirements\n\n$REQ_A\n## ADDED Requirements\n\n$MORE" "$HA\n\n$OLD1\n$END" "$P0$REQ_B\n---\n$MORE" Alpha ""
PART='\n### Part\n\nWhy it is so.\n'
back "a heading of the third level in its text" "$MOD$PART" "$HA$PART\n\n$OLD1\n$END" "$P0$MORE$PART$END" Alpha idd-1-x
assert_eq "… the blocks stand behind the whole text" "$(printf '%b' "$P0$MORE$PART\n\n$OLD1\n\n\n$OWN\n$END")" "$(cat "$(CAP)")"
back "… only the block of this change, behind that text" "$MOD$PART" "$HA$PART\n\n$OLD1\n$END" "$P0$MORE$PART\n\n$OWN\n$END" Alpha idd-1-x
assert_eq "… it is written once" "$(printf '%b' "$P0$MORE$PART\n\n$OLD1\n\n\n$OWN\n$END")" "$(cat "$(CAP)")"
back "… renamed" "$MOVE" "$HA$PART\n\n$OLD1\n$END" "$P0$OMEGA$PART$END" Omega idd-1-x
back "a block only inside a code fence" "$MOD" "$HA\n\`\`\`\n$OLD1\n\`\`\`\n$END" "$P0$MORE$END" Alpha ""
SHUT="\n\`\`\`\nx\n\`\`\`\n"; OPEN_AT_HEAD="$HA\n\`\`\`\nx\n\n$OLD1\n$END\n\n$OLD2\n"
arch "$MOD$SHUT" "$OPEN_AT_HEAD" "$P0$MORE$SHUT$END\n\n$OLD2\n"; settle
assert_eq "a code fence that never closed at HEAD: the block behind it is named, and the one that is still there is not" "ok|cap / Alpha|cap / source: idd-1-x" "$(f .status)|$(f '.trace_written | join(",")')|$(f '.trace_missing | join(",")')"
assert_grep "the contract says what trace_written names" '`trace_written`' "$S5C"
CR="$P0$MORE$END"; back "lines that end in a carriage return and a line feed" "$MOD" "${HA//\\n/\\r\\n}\r\n\r\n${OLD1//\\n/\\r\\n}\r\n${END//\\n/\\r\\n}" "${CR//\\n/\\r\\n}" Alpha idd-1-x

echo "spec-stage: a requirement of the change gets a trace block (#915)"
# spectra-scenario: spec-on-every-issue / the work was committed before the archive / which requirements get a trace block of the change
own() { # requirement → the files listed by its trace block of this change; "none" without such a block, "empty" when it lists nothing
  awk -v r="### Requirement: $1" '$0 == r {on = 1; next} /^### Requirement: /{on = 0} on && $0 == "source: idd-7-x" {n++; mine = 1} /^-->$/ {mine = 0}
    on && mine && /^  - / {l = l (l == "" ? "" : " ") substr($0, 5)} END {if (n > 1) print n " blocks"; else if (!n) print "none"; else print (l == "" ? "empty" : l)}' "$(CAP)"
}
says() { printf '%s|%s|%s|%s' "$(f .status)" "$RC" "$(f '.trace_written | join(",")')" "$(f '.trace_missing | join(",")')"; }
ADD="## ADDED Requirements\n\n$REQ_B"; BOTH="$P0$REQ_A\n---\n$REQ_B"
arch "$ADD" "$P0$REQ_A" "$BOTH"; settle; assert_eq "added: a block with the issue's file, and the answer names it" "a.py|ok|0|cap / Beta|" "$(own Beta)|$(says)"
assert_eq "… the whole spec: the day is the one of the archive directory" "$(printf '%b' "$BOTH\n\n$OWN\n")" "$(cat "$(CAP)")"
cp "$(CAP)" "$W/once.md"; settle; assert_eq "… a second run writes nothing" "ok|0|||same" "$(says)|$(cmp -s "$W/once.md" "$(CAP)" && echo same)"
arch "$MOD" "$HA$END" "$P0$MORE$END"; settle; assert_eq "modified: the same" "a.py|ok|0|cap / Alpha|" "$(own Alpha)|$(says)"
assert_eq "… a requirement that is not in the change gets none" "none" "$(own Beta)"
arch "$MOD" "$HA\n\n$OLD1\n$END" "$P0$MORE$END"; settle; assert_eq "… behind the block of an earlier change" "$(printf '%b' "$P0$MORE\n\n$OLD1\n\n\n$OWN\n$END")" "$(cat "$(CAP)")"
arch "$MOVE" "$HA$END" "$P0$OMEGA$END"; settle; assert_eq "only renamed: none" "none|ok|0||" "$(own Omega)|$(says)"
arch "$MOVE\n${MOD/Alpha/Omega}" "$HA$END" "$P0${MORE/Alpha/Omega}$END"; settle; assert_eq "renamed and modified: one" "a.py|ok|0|cap / Omega|" "$(own Omega)|$(says)"
arch "$ADD" "$P0$REQ_A" "$BOTH"; git -C "$R" commit -q --amend -m "work without a number"; cp "$(CAP)" "$W/once.md"; settle
assert_eq "no commit names the issue: no block, and the answer names the requirement" "ok|0||cap / Beta|same" "$(says)|$(cmp -s "$W/once.md" "$(CAP)" && echo same)"
git -C "$R" commit -q --amend -m "work (#7)"; settle; assert_eq "… a later run writes it once a commit does" "a.py|ok|0|cap / Beta|" "$(own Beta)|$(says)"
spec_only() { # main spec after the archive → the commits of the issue changed only specs
  arch "$ADD" "$P0$REQ_A" "$1"; git -C "$R" commit -q --amend -m "work without a number"
  mkdir -p "$R/openspec/specs/else"; echo x > "$R/openspec/specs/else/spec.md"; git -C "$R" add openspec/specs/else; git -C "$R" commit -qm "a spec (#7)"
}
spec_only "$BOTH"; settle; assert_eq "its commits changed only specs: no block" "none|ok|0||cap / Beta" "$(own Beta)|$(says)"
spec_only "$BOTH\n\n${OWN/a.py/base.txt}\n"; settle; assert_eq "… a block that is left without a file is named too" "empty|ok|0||cap / Beta" "$(own Beta)|$(says)"
add new.py "code (#7)"; settle; assert_eq "… and a later run puts the files into it" "new.py|ok|0||" "$(own Beta)|$(says)"
nofile() { settle; assert_eq "$1: no block, and the answer names the requirement" "none|ok|0||cap / Beta" "$(own Beta)|$(says)"; }
arch "$ADD" "$P0$REQ_A" "$BOTH"; git -C "$R" commit -q --amend -m "work without a number"; git -C "$R" rm -q base.txt; git -C "$R" commit -qm "less (#7)"; nofile "its commit only deleted a file"
arch "$ADD" "$P0$REQ_A" "$BOTH"; git -C "$R" update-ref refs/remotes/origin/main HEAD; nofile "its commit is on the default branch"
arch "$ADD" "$P0$REQ_A" "$BOTH"; git -C "$R" commit -q --amend -m "work without a number"; add 'x-->.py' "a name (#7)"; nofile "its commit changed only a file whose name cannot be listed"
arch "$ADD" "$P0$REQ_A" "$BOTH"; add old.py "older work"; add gone.py "older work"
git -C "$R" mv old.py new.py; git -C "$R" rm -q gone.py; git -C "$R" commit -qm "more work (#7)"; settle
assert_eq "a deleted and a renamed file: what git tracks now" "a.py new.py|ok" "$(own Beta)|$(f .status)"
arch "$ADD" "$P0$REQ_A" "$BOTH"; BLOB=$(echo x | git -C "$R" hash-object -w --stdin)
{ printf '100644 %s\tb\377d.py\0' "$BLOB"; printf '100644 %s\tx-->.py\0' "$BLOB"; printf '100644 %s\tx--!>.py\0' "$BLOB"; printf '100644 %s\tx\ny.py\0' "$BLOB"; } | git -C "$R" update-index -z --index-info; git -C "$R" commit -qm "names (#7)"
git -C "$R" ls-files -z | git -C "$R" update-index -z --skip-worktree --stdin; settle
assert_eq "names that are not UTF-8, hold -->, --!> or a line end: left out" "a.py|ok|0|cap / Beta|" "$(own Beta)|$(says)"
arch "$ADD$PART" "$P0$REQ_A" "$BOTH$PART"; settle; assert_eq "a heading of the third level in its text: the block stands behind the whole text" "$(printf '%b' "$BOTH$PART\n\n$OWN\n")" "$(cat "$(CAP)")"
INSIDE="\n\`\`\`\nx\n\n\n$OWN\n\`\`\`\n"; arch "$ADD$SHUT" "$P0$REQ_A" "$BOTH$INSIDE"; settle; assert_eq "its block stands in a code fence: one more, behind the text" "$(printf '%b' "$BOTH$INSIDE\n\n$OWN\n")|ok|0|cap / Beta|" "$(cat "$(CAP)")|$(says)"
arch "$ADD$SHUT" "$P0$REQ_A" "$BOTH$INSIDE"; git -C "$R" commit -q --amend -m "work without a number"; settle; assert_eq "… and no commit names the issue: the answer names it" "ok|0||cap / Beta" "$(says)"
assert_grep "the contract prints what trace_missing names" '`trace_missing`' "$S5C"

echo "spec-stage: a text that only begins a trace block (#912, #913)"
# spectra-scenario: spec-on-every-issue / a spec shows how a trace block begins / what is no trace block
BEGIN='<!-- @trace'; LIST='- requests\n  - without a token\n  - with an expired token\n'
begins() { # label, lines in front of the list of Alpha, which Beta's real block follows
  ed "$1, then a word and the files of the real block" "$A_\n$2\n\n$LIST$T_" "$A_\n$2\n\n${LIST/expired/old}${T_/a.py/b.py}" missing
  arch "## MODIFIED Requirements\n\n$REQ_B" "$P0$REQ_A\n$2\n\n$LIST\n---\n$REQ_B" "$P0$REQ_A\n$2\n\n$LIST\n---\n$REQ_B"; settle; cp "$(CAP)" "$W/once.md"
  assert_eq "… archive-settle leaves it alone" "a.py|ok|0|cap / Beta|" "$(own Beta)|$(says)"
  settle; assert_eq "… and writes nothing the second time" "ok|0||||same" "$(says)|$(f '.untraced | join(",")')|$(cmp -s "$W/once.md" "$(CAP)" && echo same)"
}
begins "a code fence shows the first line" "\`\`\`\n$BEGIN\n\`\`\`"
begins "a code fence shows a part, cut short" "~~~markdown\n$BEGIN\nsource: idd-7-x\n...\n~~~"
begins "its end stands behind the name of a file" "\`\`\`\n$BEGIN\nsource: idd-7-x\ncode:\n  - b.py -->\n\`\`\`"
begins "outside a code fence, a heading or the next block follows" "$BEGIN\nsource: idd-7-x"
TAIL="\n$BEGIN\nsource: idd-7-x\n\nMore text.\n"; arch "$MOD$TAIL" "$HA" "$P0$MORE$TAIL"; settle
assert_eq "it stands in the changed requirement: the block of this change goes behind the text, not in front of it" "$(printf '%b' "$P0$MORE$TAIL\n\n$OWN\n")" "$(cat "$(CAP)")"
begins "a code fence shows a whole block" "\`\`\`$T_\`\`\`"
ODD_LINES='a\rb\n--!>\n##\n##\tpart'; ed "a carriage return, --!>, ## alone and ## with a tab do not end a block" "$A_${T_/code:/$ODD_LINES one}" "$A_${T_/code:/$ODD_LINES two}" ok
PAD=$(python3 -c 'print("<!-- @trace\\n" * 40000, end="")')   # #912: each of these was read up to the end of the spec, for minutes
repo; mkdir -p "$R/openspec/specs/cap"; printf '%b' "$P0$REQ_A\n$PAD" > "$R/openspec/specs/cap/spec.md"; commit; B=$(git -C "$R" rev-parse HEAD); echo "One more." >> "$R/openspec/specs/cap/spec.md"; commit
run python3 -c 'import subprocess, sys; sys.exit(subprocess.run(sys.argv[1:], timeout=60).returncode)' python3 "$SC" links --base "$B" --cwd "$R"
assert_eq "40000 first lines: an answer within a minute" "missing|1" "$(f .status)|$RC"

# spectra-scenario: spec-on-every-issue / the name of a file breaks the block of the change / odd names in the block of the change
odd() { # label, delta, main spec at HEAD, main spec after the archive, the name of a second private file, want: ok, or the requirement that is named
  arch "$2" "$3" "$4"; python3 - "$(CAP)" "$5" <<'PY'
import sys
path, name = sys.argv[1:]
with open(path, encoding="utf-8", newline="") as file:
    text = file.read()
with open(path, "w", encoding="utf-8", newline="") as file:
    file.write(text.replace("  - a.py\n", f"  - a.py\n  - mail/{name}\n  - mail/secret.md\n"))
PY
  cp "$(CAP)" "$W/once.md"; settle
  if [ "$6" = ok ]; then assert_eq "$1: both names are out, and the answer says so" "a.py|ok|0|2" "$(listed)|$(f .status)|$RC|$(f '.untraced | length')"; return; fi
  assert_eq "$1: mismatch, and nothing is written" "mismatch|1|same" "$(f .status)|$RC|$(cmp -s "$W/once.md" "$(CAP)" && echo same)"
  assert_grep "… it names the capability and the requirement" "cap: the requirement \`$6\` holds lines of a trace block" "$(f '.mismatch | join(" ")')"
}
RENAMED="$P0$OMEGA\n\n$OWN\n"
odd "renamed, a carriage return in a name" "$MOVE" "$HA" "$RENAMED" $'a\rb.md' ok
odd "modified, the same" "$MOD" "$HA" "$P0$MORE\n\n$OWN\n" $'a\rb.md' ok
odd "added, the same" "$ADD" "$P0$REQ_A" "$BOTH\n\n$OWN\n" $'a\rb.md' ok
odd "renamed, --> in a name" "$MOVE" "$HA" "$RENAMED" 'Anna --> payroll.md' Omega
odd "renamed, a line feed and a heading in a name" "$MOVE" "$HA" "$RENAMED" $'c\n# d.md' Omega
odd "renamed, a line feed and --> in a name" "$MOVE" "$HA" "$RENAMED" $'c\n-->d.md' Omega
odd "modified, the block behind a heading of the third level" "$MOD$PART" "$HA" "$P0$MORE$PART\n\n$OWN\n" 'Anna --> payroll.md' Alpha
odd "renamed, its text shows the first lines of a block" "$MOVE" "$HA$TAIL" "$P0$OMEGA$TAIL\n\n$OWN\n" plain.md ok
assert_grep "the contract names it under mismatch" '追溯區塊' "$(printf '%s\n' "$S5C" | grep '^ *- `mismatch`')"

# spectra-scenario: spec-on-every-issue / a spec shows how a trace block begins / specs made at random
SEEDS="1 2 3"; random() { python3 "$HERE/random_specs.py" "$@"; }
for seed in $SEEDS; do
  repo; random links "$seed" before "$R"; commit; B=$(git -C "$R" rev-parse HEAD); random links "$seed" after "$R"; commit; links
  SAID=$(random links "$seed" check "$OUT"); assert_eq "seed $seed: links names the requirements that changed outside trace blocks" "0|" "$?|$SAID"
  repo; random settle "$seed" before "$R"; commit "work (#7)"; random settle "$seed" after "$R"; settle
  SAID=$(random settle "$seed" check "$R"); assert_eq "… archive-settle keeps every line outside them, and each changed requirement has one" "0|ok|" "$?|$(f .status)|$SAID"
  cp -R "$R/openspec" "$W/once-$seed"; settle
  assert_eq "… and writes nothing the second time" "ok|0||||same" "$(says)|$(f '.untraced | join(",")')|$(diff -r "$W/once-$seed" "$R/openspec" > /dev/null && echo same)"
  repo; random names "$seed" before "$R"; commit "work (#7)"; random names "$seed" after "$R"; cp -R "$R/openspec" "$W/names-$seed"; settle
  SAID=$(random names "$seed" check "$OUT"); assert_eq "… with odd names in the blocks of the change it names the capabilities with a block that is broken, and writes nothing" "0|mismatch||same" "$?|$(f .status)|$SAID|$(diff -r "$W/names-$seed" "$R/openspec" > /dev/null && echo same)"
  for cap in $(f '.mismatch[]' | sed 's/:.*//' | sort -u); do rm -r "$R/openspec/changes/archive/2026-01-02-idd-7-x/specs/$cap"; git -C "$R" checkout -q -- "openspec/specs/$cap"; done; settle
  assert_eq "… without them no private name is left" "ok|" "$(f .status)|$(grep -rl secret "$R/openspec/specs")"
done

echo "spec-stage: a main spec with a code fence that stays open (#913)"
# a row of the Example `what the main specs hold after the archive`
OPENED="$MORE\n\`\`\`\nx\n"
open_end() { # label, delta, main spec at HEAD, main spec after the archive
  arch "$2" "$3" "$4"; cp "$(CAP)" "$W/once.md"; settle; assert_eq "$1: mismatch, and nothing is written" "mismatch|1|same" "$(f .status)|$RC|$(cmp -s "$W/once.md" "$(CAP)" && echo same)"
  assert_grep "… it says why" "cap: a code fence in the main spec never closes" "$(f '.mismatch | join(" ")')"
}
open_end "the change opened it" "## MODIFIED Requirements\n\n$OPENED" "$HA" "$P0$OPENED"
open_end "an added requirement opened it" "$ADD\n\`\`\`\nx\n" "$P0$REQ_A" "$BOTH\n\`\`\`\nx\n"
open_end "it was open at HEAD" "$MOD" "$HA$END\n~~~\n" "$P0$MORE$END\n~~~\n"
assert_grep "the contract names it under mismatch" '程式碼圍欄' "$(printf '%s\n' "$S5C" | grep '^ *- `mismatch`')"

echo "spec-stage: what the archive changes outside the change (#789)"
# spec-example: spec-on-every-issue / what archive-settle does with files outside the change
DLT="## ADDED Requirements\n\n$REQ_B"; AFTER="$P0$REQ_A\n$REQ_B"
ign() { # .gitignore at HEAD, .gitignore after the archive
  arch "$DLT" "$P0$REQ_A" "$AFTER"; printf '%b' "$1" > "$R/.gitignore"; git -C "$R" add .gitignore; git -C "$R" commit -qm ig; printf '%b' "$2" > "$R/.gitignore"; settle
}
V='openspec/.vector-search.db*'
ign "a\n$V\nb\n" 'a\nb\n'; assert_eq "Spectra took its line out of .gitignore: put back and named" "ok|.gitignore||" "$(f .status)|$(f '.restored | join(",")')|$(f '.outside | join(",")')|$(git -C "$R" status --porcelain -- .gitignore)"
ign "a\n$V" 'a'; assert_eq "… also without a newline at the end" ".gitignore|" "$(f '.restored | join(",")')|$(git -C "$R" status --porcelain -- .gitignore)"
ign "a\n$V\nb\n" 'a\n'; assert_eq "another line is gone too: left alone and named" "|.gitignore" "$(f '.restored | join(",")')|$(f '.outside | join(",")')"
ign "a\n" 'a\nmine\n'; assert_eq "a change of one's own: left alone and named" "|.gitignore" "$(f '.restored | join(",")')|$(f '.outside | join(",")')"
# PR #853 review: nothing of Spectra's was taken out, so the file is somebody's work
ign "a\nb" 'a\nb\n'; assert_eq "only the newline at the end changed: left alone" "|.gitignore" "$(f '.restored | join(",")')|$(f '.outside | join(",")')"
ign "a\nopenspec/.vector-search.db\nb\n" 'a\nb\n'; assert_eq "a rule without the star was taken out: left alone" "|.gitignore" "$(f '.restored | join(",")')|$(f '.outside | join(",")')"
arch "$DLT" "$P0$REQ_A" "${AFTER%'\n'}"; settle; assert_eq "the main spec lost the newline at its end: put back" "0a" "$(tail -c 1 "$R/openspec/specs/cap/spec.md" | od -An -tx1 | tr -d ' ')"
arch "$DLT" "${P0}${REQ_A%'\n'}" "${AFTER%'\n'}"; settle; assert_eq "it had none at HEAD: none is added behind the trace block" "3e" "$(tail -c 1 "$R/openspec/specs/cap/spec.md" | od -An -tx1 | tr -d ' ')"
arch "$DLT" "$P0$REQ_A" "$AFTER"; mkdir -p "$R/openspec/changes/idd-8-other" "$R/openspec/specs/else" "$R/mail"
echo x > "$R/openspec/changes/idd-8-other/proposal.md"; echo x > "$R/openspec/specs/else/spec.md"; echo x > "$R/mail/m.md"; echo more >> "$R/a.py"; settle
assert_eq "other work in the tree is named" "a.py,mail/m.md,openspec/changes/idd-8-other/proposal.md,openspec/specs/else/spec.md" "$(f '.outside | join(",")')"
assert_eq "… and what belongs to the archive is listed for the commit" "openspec/changes/archive/2026-01-02-idd-7-x,openspec/specs/cap" "$(f '.commit | join(",")')"
mkdir -p "$R/openspec/specs/c*"; echo x > "$R/openspec/specs/c*/spec.md"   # a capability whose name is a pathspec pattern
git -C "$R" add -A -- 'openspec/specs/c*'; git -C "$R" commit -qm base-cstar
echo x > "$R/staged.txt"; git -C "$R" add staged.txt   # PR #853 review: another workflow staged a file before the archive commit
mkdir -p "$R/openspec/specs/cz"; echo y > "$R/openspec/specs/cz/spec.md"; echo z >> "$R/openspec/specs/c*/spec.md"
assert_grep "the contract adds the paths literally" 'git -C "$CWD" --literal-pathspecs add -A --' "$S5C"
assert_grep "… and commits only them, literally" 'git -C "$CWD" --literal-pathspecs commit -m … --' "$S5C"
PATHS=("openspec/specs/c*"); while IFS= read -r p; do PATHS+=("$p"); done < <(f '.commit[]')
for p in "${PATHS[@]}"; do git -C "$R" --literal-pathspecs add -A -- "$p"; done; git -C "$R" --literal-pathspecs commit -qm archive -- "${PATHS[@]}"
assert_eq "… a commit of those paths leaves the other work out" "a.py mail/m.md openspec/changes/idd-8-other/proposal.md openspec/specs/cz/spec.md openspec/specs/else/spec.md staged.txt" "$(git -C "$R" status --porcelain -uall | cut -c4- | sort | paste -s -d ' ' -)"
assert_eq "… and the staged file is still staged" "A  staged.txt" "$(git -C "$R" status --porcelain -- staged.txt)"
arch "## REMOVED Requirements\n\n$REQ_A" "$P0$REQ_A" "$P0"; mkdir -p "$R/openspec/changes/idd-7-x"; echo p > "$R/openspec/changes/idd-7-x/proposal.md"; git -C "$R" add openspec/changes/idd-7-x; git -C "$R" commit -qm open; rm -r "$R/openspec/changes/idd-7-x"; settle
assert_eq "the tracked files of the open change, a removed spec and the .gitkeep belong to the archive" "openspec/changes/archive/2026-01-02-idd-7-x,openspec/changes/idd-7-x,openspec/specs/.gitkeep,openspec/specs/cap" "$(f '.commit | join(",")')"
assert_eq "… and nothing is outside" "" "$(f '.outside | join(",")')"
assert_grep "the contract commits only those paths" '`commit`' "$S5C"; assert_grep "… and says what outside means" '`outside`' "$S5C"

echo "spec-stage: the contract's Implementation Complete carries the checklist (#551)"
# spec-example: spec-on-every-issue / the format in the contract's step 6
S6C="$(section "$REF" '## 6\. ' '## 7\. ')"
SAMPLE="$(printf '%s\n' "$S6C" | awk '/^```markdown$/{b=1; next} /^```$/{b=0} b')"
assert_grep "the sample has the checklist" "### Checklist (synced from tasks.md)" "$SAMPLE"
assert_true "… after the Spec line" "[ \"\$(printf '%s\n' \"\$SAMPLE\" | grep -n 'Spec' | head -1 | cut -d: -f1)\" -lt \"\$(printf '%s\n' \"\$SAMPLE\" | grep -n '### Checklist' | cut -d: -f1)\" ]"
printf '%s\n' "$SAMPLE" > "$W/ic.md"; run python3 "$SC" declared --file "$W/ic.md"; assert_eq "… and the sample is a valid declaration" "change|0" "$(f .form)|$RC"
for n in '`tasks.md`' 'Strategy' '- [~]' '- [-]' 'Phase 3b'; do assert_grep "the text names $n" "$n" "$S6C"; done

print_summary "spec-stage"
