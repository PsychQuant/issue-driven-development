#!/usr/bin/env bash
# test.sh — idd-close Step 1.6 warns about a file the issue added and then
# deleted (PsychQuant/issue-driven-development#324)
#
# Step 1.6 asked whether a path named by a checked item was touched by a commit
# of the issue. A file that one commit of the issue added and a later commit of
# the same issue deleted was touched twice, so the item passed while the file no
# longer existed. The three marked blocks of Step 1.6 in
# skills/idd-close/SKILL.md (`issue-commits`, `test-file-pattern`,
# `added-then-deleted`) are what the close step runs, so they are tested as
# written: extracted in order, then run in bash and `zsh -f` inside throwaway
# repositories. The suite supplies NUMBER and GITHUB_REPO (the two values that the
# first lines of the bash block carry) and CLAUDE_PLUGIN_ROOT (which the skill loader
# substitutes); everything else the blocks assign themselves.
#
# Issue numbers in the fixtures are 52 and 91: `--grep="#52"` has no word
# boundary on main (#348), so the numbers must not be prefixes of one another.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-close/SKILL.md"
HELPER="$PLUGIN/scripts/close-final-state.py"

. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup

W="$(git_fixture_mktemp)" || exit 1

block() { # marker name → the lines between `# >>> name` and `# <<< name`
  awk -v n="$1" '
    $0 ~ "^# <<< " n "[[:space:]]*$" { exit }
    inblk { print }
    $0 ~ "^# >>> " n "[[:space:]]*$" { inblk = 1 }
  ' "$SKILL"
}
B1="$(block issue-commits)"
B2="$(block test-file-pattern)"
B3="$(block added-then-deleted)"
assert_true "block issue-commits found" '[ -n "$B1" ]'
assert_true "block test-file-pattern found" '[ -n "$B2" ]'
assert_true "block added-then-deleted found" '[ -n "$B3" ]'
printf '%s\n%s\n%s\n' "$B1" "$B2" "$B3" > "$W/blocks.sh"

# The three blocks stand in this order inside Step 1.6, before the one about the items (#874: close-test-file-pattern).
S16="$(sed -n '/^### Step 1.6: /,/^### Step 2/p' "$SKILL")"
order="$(printf '%s\n' "$S16" | grep '^# >>> ' | sed 's/^# >>> //' | tr '\n' ' ')"
assert_eq "Step 1.6 holds the blocks in order" "issue-commits test-file-pattern added-then-deleted test-claims " "$order"
assert_true "the added-then-deleted block calls the helper through the braced plugin root" \
  'printf "%s\n" "$B3" | grep -qF "\"\${CLAUDE_PLUGIN_ROOT}/scripts/close-final-state.py\""'
# both read the bounded pattern the issue-commits block takes from scripts/issue-ref.py (#348)
assert_true "the block passes the same grep expression as the issue-commits block" \
  'printf "%s\n" "$B3" | grep -qF -- "--grep \"\$REF_RE\"" && printf "%s\n" "$B1" | grep -qF -- "--grep=\"\$REF_RE\"" && printf "%s\n" "$B1" | grep -qF "scripts/issue-ref.py"'

# ── fixtures ──────────────────────────────────────────────────────────────────
new_repo() { # dir
  mkdir -p "$1"
  git_fixture_init "$1" -b main
  git -C "$1" config user.email t@t.t
  git -C "$1" config user.name t
  git -C "$1" config core.ignorecase false
}
put() { # repo path [content]
  mkdir -p "$1/$(dirname "$2")"
  printf '%s\n' "${3:-one
two
three
four}" > "$1/$2"
  git -C "$1" add -- "$2"
}
ci() { git -C "$1" commit -q -m "$2"; } # repo subject
del() { git -C "$1" rm -q -- "$2"; }    # repo path
sha_of() { git -C "$1" log -1 --format=%h --grep="$2"; } # repo subject-part

# A: linear history, every case in its own path.
A="$W/a"; new_repo "$A"
put "$A" scripts/legacy.sh;  ci "$A" "add legacy (#91)"
put "$A" scripts/pre.sh;     ci "$A" "add pre (#91)"
put "$A" scripts/gone.sh;    ci "$A" "add gone (#52)"
put "$A" docs/upstream-report.md; ci "$A" "add report (#52)"
put "$A" scripts/kept.sh;    ci "$A" "add kept (#52)"
put "$A" scripts/back.sh;    ci "$A" "add back (#52)"
put "$A" scripts/old-name.sh; ci "$A" "add old-name (#52)"
put "$A" scripts/mod.sh;     ci "$A" "add mod (#52)"
put "$A" scripts/other.sh;   ci "$A" "add other (#52)"
put "$A" tests/a/test.sh;    ci "$A" "add test a (#52)"
put "$A" tests/b/test.sh;    ci "$A" "add test b (#52)"
put "$A" "docs/測 試.md";    ci "$A" "add utf (#52)"
put "$A" scripts/mod.sh "changed"; ci "$A" "edit mod (#52)"
put "$A" scripts/pre.sh "changed"; ci "$A" "edit pre (#52)"
del "$A" scripts/gone.sh;    ci "$A" "drop gone (#52)"
del "$A" docs/upstream-report.md; ci "$A" "drop report (#52)"
del "$A" scripts/legacy.sh;  ci "$A" "drop legacy (#52)"
del "$A" scripts/back.sh;    ci "$A" "drop back (#52)"
put "$A" scripts/back.sh;    ci "$A" "restore back (#52)"
git -C "$A" mv scripts/old-name.sh scripts/new-name.sh; ci "$A" "rename old-name (#52)"
del "$A" scripts/mod.sh;     ci "$A" "drop mod (#52)"
del "$A" scripts/other.sh;   ci "$A" "drop other (#91)"
del "$A" scripts/pre.sh;     ci "$A" "drop pre (#52)"
del "$A" tests/a/test.sh;    ci "$A" "drop test a (#52)"
del "$A" "docs/測 試.md";    ci "$A" "drop utf (#52)"

# B: the only test file of the issue was added and then deleted.
B="$W/b"; new_repo "$B"
put "$B" src/app.sh;         ci "$B" "add app (#52)"
put "$B" tests/x/test.sh;    ci "$B" "add test x (#52)"
del "$B" tests/x/test.sh;    ci "$B" "drop test x (#52)"

# C: the test file was renamed inside the issue; the new name remains.
C="$W/c"; new_repo "$C"
put "$C" tests/r/test_old.sh; ci "$C" "add test old (#52)"
git -C "$C" mv tests/r/test_old.sh tests/r/test_new.sh; ci "$C" "rename test (#52)"

# M: the add and the delete sit on a side branch merged with a merge commit.
M="$W/m"; new_repo "$M"
put "$M" README.md;          ci "$M" "init (#91)"
git -C "$M" checkout -q -b side
put "$M" scripts/side.sh;    ci "$M" "add side (#52)"
put "$M" scripts/stay.sh;    ci "$M" "add stay (#52)"
del "$M" scripts/side.sh;    ci "$M" "drop side (#52)"
git -C "$M" checkout -q main
put "$M" docs/main.md;       ci "$M" "main work (#91)"
git -C "$M" merge -q --no-ff -m "Merge branch side" side

# G: a merge commit that names the issue deletes (and adds) files against its first parent (#819).
G="$W/g"; new_repo "$G"
put "$G" README.md;          ci "$G" "init (#91)"
put "$G" scripts/merged-away.sh; ci "$G" "add merged-away (#52)"
put "$G" scripts/restored.sh; ci "$G" "add restored (#52)"
git -C "$G" checkout -q -b side
put "$G" scripts/foreign.sh; ci "$G" "add foreign (#91)"
put "$G" scripts/side2.sh;   ci "$G" "add side2 (#52)"
git -C "$G" checkout -q main
del "$G" scripts/restored.sh; ci "$G" "drop restored (#52)"
git -C "$G" merge -q --no-ff --no-commit side
del "$G" scripts/merged-away.sh; put "$G" scripts/restored.sh
put "$G" tests/evil.sh "only in the merge"
git -C "$G" commit -q -m "Merge side and tidy up (#52)"
del "$G" scripts/foreign.sh; ci "$G" "drop foreign (#52)"

# Q: names git quotes even with quotepath off (#818), and non-ASCII test directories.
Q="$W/q"; new_repo "$Q"
put "$Q" "tests/測.sh";      ci "$Q" "add utf test (#52)"
put "$Q" "docs/a${TAB:-	}b.md"; ci "$Q" "add tab name (#52)"

# S: the same work squashed into one commit: the deleted file is in no commit.
S="$W/s"; new_repo "$S"
put "$S" scripts/kept.sh;    ci "$S" "squashed work (#52)"

# Z: a repository without any commit of the issue.
Z="$W/z"; new_repo "$Z"
put "$Z" README.md;          ci "$Z" "init (#91)"

# K: names that differ only in Chinese characters. In the locale en_US.UTF-8 the `sort -u` of macOS takes them for one (#532).
K="$W/k"; new_repo "$K"
for f in 年會 議程 海報; do put "$K" "docs/$f.md"; done; ci "$K" "three documents (#52)"

# F: the issue's own repository in front of the number (#993), in two letter cases, and another repository's #52
F="$W/f"; new_repo "$F"
put "$F" scripts/full.sh;    ci "$F" "add full (owner/repo#52)"
put "$F" tests/full/test.sh; ci "$F" "add its test (Owner/Repo#52)"
put "$F" scripts/foreign.sh; ci "$F" "add foreign (other/repo#52)"
put "$F" scripts/gone.sh;    ci "$F" "add gone (owner/repo#52)"
del "$F" scripts/gone.sh;    ci "$F" "drop gone (#52)"

# run SHELL DIR — runs the three blocks in DIR for issue 52 of owner/repo (NUMBER_FOR_RUN and REPO_FOR_RUN replace the
# number and the repository); results land in $W/out/
run() {
  local f=""; [ "$1" = zsh ] && f=-f   # zsh -f: no ~/.zshenv, so nothing of the user's shell setup takes part
  rm -rf "$W/out"; mkdir -p "$W/out"
  ( cd "$2" && unset N && NUMBER="${NUMBER_FOR_RUN-52}" GITHUB_REPO="${REPO_FOR_RUN-owner/repo}" CLAUDE_PLUGIN_ROOT="${ROOT_FOR_RUN:-$PLUGIN}" OUT="$W/out" "$1" $f -c '
      . "$0"
      printf "%s\n" "$FINAL_STATE_RC"           > "$OUT/rc"
      printf "%s\n" "$ADDED_THEN_DELETED"       > "$OUT/atd"
      printf "%s\n" "$ADDED_THEN_DELETED_PATHS" > "$OUT/paths"
      printf "%s\n" "$TEST_FILES_CHANGED"       > "$OUT/tests"
      printf "%s\n" "$TEST_FILES_KEPT"          > "$OUT/kept"
      printf "%s\n" "$CHANGED_FILES"            > "$OUT/changed"
      printf "%s\n" "$QUOTED_NAMES"             > "$OUT/quoted"
      printf "%s\n" "$COMMIT_LOG"               > "$OUT/log"
    ' "$W/blocks.sh" ) > "$W/out.txt" 2> "$W/err.txt"
}
listed()  { grep -cxF -- "$1" "$W/out/paths"; }            # path → 1 when listed
changed() { grep -cxF -- "$1" "$W/out/changed"; }          # path → 1 when in CHANGED_FILES
row()     { awk -F'\t' -v p="$1" '$2 == p' "$W/out/atd"; } # path → its line
TAB="$(printf '\t')"

require "zsh is installed (the close step runs in the user's shell, usually zsh)" command -v zsh
SHELLS="bash zsh"
command -v zsh >/dev/null 2>&1 || SHELLS="bash"

for sh in $SHELLS; do
  # spec-example: idd-close-final-state / what the added-then-deleted block lists
  run "$sh" "$A"
  assert_eq "$sh: the check ran (rc 0)" "0" "$(cat "$W/out/rc")"

  # (a) added by the issue, deleted by the issue
  assert_eq "$sh: (a) added then deleted → listed" "1" "$(listed scripts/gone.sh)"
  assert_eq "$sh: (a) ...and it is in CHANGED_FILES, which is why the old check passed it" "1" "$(changed scripts/gone.sh)"
  assert_eq "$sh: (a) ...with the commit that deleted it" \
    "$(sha_of "$A" "drop gone")${TAB}scripts/gone.sh" "$(row scripts/gone.sh | cut -f1,2)"
  assert_eq "$sh: (a) ...and no new name" "" "$(row scripts/gone.sh | cut -f3)"
  # (b) the issue's own example: a markdown file under docs/
  assert_eq "$sh: (b) docs/*.md added then deleted → listed" "1" "$(listed docs/upstream-report.md)"
  # (c) added and still there
  assert_eq "$sh: (c) added and kept → not listed" "0" "$(listed scripts/kept.sh)"
  # (d) deleted only: the file came from another issue, removing it is the deliverable
  assert_eq "$sh: (d) deleted but not added by the issue → not listed" "0" "$(listed scripts/legacy.sh)"
  assert_eq "$sh: (d) changed, then deleted, never added by the issue → not listed" "0" "$(listed scripts/pre.sh)"
  # (e) added, deleted, added again
  assert_eq "$sh: (e) added, deleted, added again → not listed" "0" "$(listed scripts/back.sh)"
  # (f) renamed inside the issue: the old name is gone, the new one is not
  assert_eq "$sh: (f) renamed → old name listed" "1" "$(listed scripts/old-name.sh)"
  assert_eq "$sh: (f) ...with the rename commit and the new name" \
    "$(sha_of "$A" "rename old-name")${TAB}scripts/old-name.sh${TAB}scripts/new-name.sh" "$(row scripts/old-name.sh)"
  assert_eq "$sh: (f) new name not listed" "0" "$(listed scripts/new-name.sh)"
  # between the add and the delete other statuses do not matter
  assert_eq "$sh: added, changed, deleted → listed" "1" "$(listed scripts/mod.sh)"
  # the delete belongs to another issue
  assert_eq "$sh: added by the issue, deleted by another issue → not listed" "0" "$(listed scripts/other.sh)"
  # a listed path is spelled the way CHANGED_FILES spells it
  utf="docs/測 試.md"
  assert_eq "$sh: a non-ASCII path is listed as it is written (#818)" "1" "$(listed "$utf")"
  assert_eq "$sh: ...in the spelling CHANGED_FILES uses" "1" "$(changed "$utf")"
  assert_eq "$sh: ...and no name needed quotes" "" "$(cat "$W/out/quoted")"
  LC_ALL=en_US.UTF-8 run "$sh" "$K"
  assert_eq "$sh: names that differ only in Chinese characters are all in CHANGED_FILES" "1 1 1" \
    "$(changed docs/年會.md) $(changed docs/議程.md) $(changed docs/海報.md)"
  run "$sh" "$A"
  # spec-example: idd-close-final-state / test files that are kept
  # Pattern 1: one test file deleted, one kept
  assert_eq "$sh: test files of the issue" "tests/a/test.sh
tests/b/test.sh" "$(cat "$W/out/tests")"
  assert_eq "$sh: test files that were not added and then deleted" "tests/b/test.sh" "$(cat "$W/out/kept")"
  assert_eq "$sh: six paths are listed in all" "6" "$(grep -c . "$W/out/atd")"

  run "$sh" "$B"
  assert_eq "$sh: Pattern 1: the issue has a test file" "tests/x/test.sh" "$(cat "$W/out/tests")"
  assert_eq "$sh: Pattern 1: every test file added then deleted → none kept" "" "$(cat "$W/out/kept")"
  assert_eq "$sh: ...rc 0" "0" "$(cat "$W/out/rc")"

  run "$sh" "$C"
  assert_eq "$sh: Pattern 1: renamed test file → the new name is kept" "tests/r/test_new.sh" "$(cat "$W/out/kept")"

  run "$sh" "$M"
  assert_eq "$sh: merge commit history: added then deleted on the side branch → listed" "1" "$(listed scripts/side.sh)"
  assert_eq "$sh: merge commit history: kept file not listed" "0" "$(listed scripts/stay.sh)"

  # spec-example: idd-close-final-state / a merge commit of the issue
  run "$sh" "$G"
  assert_eq "$sh: added by the issue, deleted by its merge commit → listed" "$(sha_of "$G" "Merge side")${TAB}scripts/merged-away.sh" "$(row scripts/merged-away.sh | cut -f1,2)"
  assert_eq "$sh: deleted by the issue, back through its merge commit → not listed" "0" "$(listed scripts/restored.sh)"
  assert_eq "$sh: added by another issue, seen as an add in the merge, deleted by the issue → not listed" "0" "$(listed scripts/foreign.sh)"
# spec-example: idd-close-final-state / files only a merge commit changed
  assert_eq "$sh: a file only the merge commit changed is a file of the issue" "1" "$(changed tests/evil.sh)"
  assert_eq "$sh: ...and a test file of the issue" "tests/evil.sh" "$(cat "$W/out/tests")"
  assert_eq "$sh: added on the side branch and kept → not listed" "0" "$(listed scripts/side2.sh)"
  assert_eq "$sh: ...rc 0" "0" "$(cat "$W/out/rc")"

  # spec-example: idd-close-final-state / names git quotes
  run "$sh" "$Q"
  assert_eq "$sh: a non-ASCII test file in a top-level tests/ is a test file (#818)" "tests/測.sh" "$(cat "$W/out/tests")"
  assert_eq "$sh: a name with a tab is set apart" '"docs/a\tb.md"' "$(cat "$W/out/quoted")"

  # (g) squash: the path is in no commit; the list stays empty and the existing warning applies
  run "$sh" "$S"
  assert_eq "$sh: (g) squashed → nothing listed" "" "$(cat "$W/out/atd")"
  assert_eq "$sh: (g) ...and the path is not in CHANGED_FILES" "0" "$(changed scripts/gone.sh)"
  assert_eq "$sh: (g) ...rc 0" "0" "$(cat "$W/out/rc")"

  run "$sh" "$Z"
  assert_eq "$sh: no commit of the issue → nothing listed, rc 0" "0:" "$(cat "$W/out/rc"):$(cat "$W/out/atd")"

  # #993: a commit that names the issue as owner/repo#52 in owner/repo is a commit of the issue
  run "$sh" "$F"
  assert_eq "$sh: owner/repo#52 in owner/repo: its commits are in COMMIT_LOG, other/repo#52 is not" \
    "drop gone (#52)|add gone (owner/repo#52)|add its test (Owner/Repo#52)|add full (owner/repo#52)|" \
    "$(cut -d' ' -f2- "$W/out/log" | tr '\n' '|')"
  assert_eq "$sh: ...so are their files in CHANGED_FILES" "1 1 0" "$(changed scripts/full.sh) $(changed tests/full/test.sh) $(changed scripts/foreign.sh)"
  assert_eq "$sh: ...and the test file counts as one of the issue" "tests/full/test.sh" "$(cat "$W/out/kept")"
  assert_eq "$sh: ...a file added by such a commit and deleted by the issue is listed" "1" "$(listed scripts/gone.sh)"
  REPO_FOR_RUN="" run "$sh" "$F"
  assert_eq "$sh: the repository is not known: no commit is looked up, and not only those that say #52" "" "$(cat "$W/out/log")"
  assert_true "$sh: ...the check says that it did not run" '[ -n "$(cat "$W/out/rc")" ] && [ "$(cat "$W/out/rc")" != 0 ]'
  assert_grep "$sh: ...and the reason is printed" "issue-ref.py: --repo" "$(cat "$W/err.txt")"

  # spec-example: idd-close-final-state / a check that cannot run
  # The check that cannot run says so: it does not read as "nothing was deleted".
  mkdir -p "$W/nogit"
  run "$sh" "$W/nogit"
  assert_true "$sh: outside a repository → rc is set and not 0" '[ -n "$(cat "$W/out/rc")" ] && [ "$(cat "$W/out/rc")" != 0 ]'
  assert_eq "$sh: ...and nothing is listed" "" "$(cat "$W/out/atd")"
  # a plugin root that has the commit pattern (scripts/issue-ref.py, #348) but not close-final-state.py
  mkdir -p "$W/partial-plugin/scripts/lib"
  cp "$PLUGIN/scripts/issue-ref.py" "$W/partial-plugin/scripts/"; cp "$PLUGIN/scripts/lib/issuerefs.py" "$W/partial-plugin/scripts/lib/"
  ROOT_FOR_RUN="$W/partial-plugin" run "$sh" "$A"
  assert_true "$sh: helper missing → rc is set and not 0" '[ -n "$(cat "$W/out/rc")" ] && [ "$(cat "$W/out/rc")" != 0 ]'
  assert_eq "$sh: ...the test files all count as kept" "tests/a/test.sh
tests/b/test.sh" "$(cat "$W/out/kept")"

  ROOT_FOR_RUN="$W/no-such-plugin" run "$sh" "$A"
  assert_true "$sh: no commit pattern (issue-ref.py missing) → rc is set and not 0" '[ -n "$(cat "$W/out/rc")" ] && [ "$(cat "$W/out/rc")" != 0 ]'
  assert_eq "$sh: ...and no commit is read with an empty pattern" "" "$(cat "$W/out/changed")"

  # An issue number that is not a plain number selects other commits (`--grep="#"` matches every
  # commit that names any issue): the check does not run, and says so.
  for bad in "" "#52" "52 91" "52a"; do
    NUMBER_FOR_RUN="$bad" run "$sh" "$A"
    assert_true "$sh: issue number '$bad' → rc is set and not 0" '[ -n "$(cat "$W/out/rc")" ] && [ "$(cat "$W/out/rc")" != 0 ]'
    assert_eq "$sh: ...and nothing is listed" "" "$(cat "$W/out/atd")"
  done

  # The block does not end a step that runs under set -e.
  f=""; [ "$sh" = zsh ] && f=-f
  ( cd "$B" && NUMBER=52 GITHUB_REPO=owner/repo CLAUDE_PLUGIN_ROOT="$PLUGIN" "$sh" $f -c 'set -e; . "$0"; [ -z "$TEST_FILES_KEPT" ] && [ "$FINAL_STATE_RC" = 0 ]' "$W/blocks.sh" ) >/dev/null 2>&1
  assert_exit "$sh: no test file kept → exit 0 under set -e" 0 $?
done

# ── the helper on its own ─────────────────────────────────────────────────────
python3 "$HELPER" > "$W/h.out" 2> "$W/h.err"
assert_exit "helper: no --grep → exit 2" 2 $?
python3 "$HELPER" --grep "" --cwd "$A" > "$W/h.out" 2> "$W/h.err"
assert_exit "helper: empty --grep → exit 2" 2 $?
python3 "$HELPER" --grep "#52" --cwd "$A" extra > "$W/h.out" 2> "$W/h.err"
assert_exit "helper: unknown argument → exit 2" 2 $?
python3 "$HELPER" --grep "#52" --cwd "$W/nogit" > "$W/h.out" 2> "$W/h.err"
assert_exit "helper: git fails → exit 3" 3 $?
assert_eq "helper: ...and prints no line" "" "$(cat "$W/h.out")"
assert_true "helper: ...and says why on stderr" '[ -s "$W/h.err" ]'

# A git that prints a line the helper does not recognise, and one that fails
# after printing a full answer: both are "could not determine", never a list.
mkdir -p "$W/stub1" "$W/stub2"
cat > "$W/stub1/git" <<'STUB'
#!/usr/bin/env bash
printf '@abc1234\n\nD\tscripts/x.sh\n@abc1230\n\nA\tscripts/x.sh\nwhat is this\n'
STUB
cat > "$W/stub2/git" <<'STUB'
#!/usr/bin/env bash
printf '@abc1234\n\nD\tscripts/x.sh\n@abc1230\n\nA\tscripts/x.sh\n'
exit 128
STUB
chmod +x "$W/stub1/git" "$W/stub2/git"
PATH="$W/stub1:$PATH" python3 "$HELPER" --grep "#52" --cwd "$A" > "$W/h.out" 2> "$W/h.err"
assert_exit "helper: a line it does not recognise → exit 3" 3 $?
assert_eq "helper: ...and prints no line" "" "$(cat "$W/h.out")"
PATH="$W/stub2:$PATH" python3 "$HELPER" --grep "#52" --cwd "$A" > "$W/h.out" 2> "$W/h.err"
assert_exit "helper: git fails after printing → exit 3" 3 $?
assert_eq "helper: ...and prints no line" "" "$(cat "$W/h.out")"

# spec-example: idd-close-final-state / what Step 1.6 of the skill says
# ── what Step 1.6 says ────────────────────────────────────────────────────────
PSEUDO="$(printf '%s\n' "$S16" | sed -n '/^# 3\. /,/^# 4\. /p')"
ln() { printf '%s\n' "$PSEUDO" | grep -nF -- "$1" | sed -n '1s/:.*//p'; }
L_ATD="$(ln 'if path in ADDED_THEN_DELETED_PATHS')"
L_DOC="$(ln 'if is_pure_doc(path): continue')"
L_NOT="$(ln 'yield path')"
assert_true "pseudo-code: the added-then-deleted check, the doc exemption and the not-in-commits check are all there" \
  '[ -n "$L_ATD" ] && [ -n "$L_DOC" ] && [ -n "$L_NOT" ]'
L_CALL="$(ln 'if missing_paths(bullet, claim=false)')"   # the exemptions are in missing_paths (#874)
assert_true "pseudo-code: added-then-deleted comes before the pure-doc exemption is asked" '[ "${L_ATD:-9999}" -lt "${L_CALL:-0}" ]'
assert_true "pseudo-code: the exemption comes before the not-in-commits warning" '[ "${L_DOC:-0}" -lt "${L_NOT:-0}" ]'
# review of PR #809: an item that mentions a test AND names a file the issue added and then deleted took the
# test branch only, and the deleted file was never looked at. The named paths are checked on their own, first.
L_EACH="$(ln 'for path in backtick_paths(bullet):')"
L_P1="$(ln 'if matches Pattern 1 (test keyword):')"
assert_true "pseudo-code: every path an item names is checked for added-then-deleted, whatever pattern the item matches" '[ -n "$L_EACH" ] && [ -n "$L_P1" ]'
assert_true "pseudo-code: ...before the mutually exclusive patterns, not inside the Pattern 3 branch" '[ "${L_EACH:-9999}" -lt "${L_P1:-0}" ] && [ "${L_ATD:-0}" -lt "${L_P1:-0}" ]'
assert_grep "the text above the table says the three patterns are exclusive but the named paths are checked for every item" '點名的路徑另外查' "$S16"
assert_grep "pseudo-code: the existing not-in-commits warning keeps its text (g)" \
  'WARNINGS.append((bullet, f"mentions `{path}` but it'"'"'s not in #${N} commits"))' "$PSEUDO"
assert_grep "pseudo-code: Pattern 1 warns when no test file is kept" 'elif TEST_FILES_KEPT is empty' "$PSEUDO"
assert_grep "pseudo-code: a check that could not run is a warning" 'if FINAL_STATE_RC != 0' "$PSEUDO"
assert_grep "pseudo-code: a name git quotes is a warning, not a file nobody touched (#818)" 'if QUOTED_NAMES is not empty' "$PSEUDO"
assert_grep "warning text names the deleting commit and says the list may be out of date" \
  '由本 issue 新增、之後由 {sha} 刪除,清單可能已過時' "$PSEUDO"
ROW3="$(printf '%s\n' "$S16" | grep '^| 3 |')"
assert_grep "table row 3: the added-then-deleted check is there" 'ADDED_THEN_DELETED' "$ROW3"
assert_grep "table row 3: the exemption covers only the not-in-commits warning" '只免除' "$ROW3"
ROW1="$(printf '%s\n' "$S16" | grep '^| 1 |')"
assert_grep "table row 1 mentions TEST_FILES_KEPT" 'TEST_FILES_KEPT' "$ROW1"
assert_grep "option (c) says how to bring the list up to date" '補貼一則新的 `## Implementation Complete`' "$S16"
assert_grep "option (c) names the mark to use" '`- [-]`' "$S16"
# spec-example: idd-pr-hitl-modes / the Step 1.6 row of the orchestrated close table
ORCH="$(sed -n '/^## Orchestrated close/,/^## Configuration/p' "$SKILL" | grep '^| Step 1.6 ')"
assert_grep "orchestrated close: the Step 1.6 row covers a deleted artifact" '已被本 issue 刪除' "$ORCH"
assert_grep "orchestrated close: ...and a check that could not run" '最終狀態沒查成' "$ORCH"
assert_grep "orchestrated close: ...and still stops" '停下、不 close' "$ORCH"

print_summary "close-semantic-final-state"
