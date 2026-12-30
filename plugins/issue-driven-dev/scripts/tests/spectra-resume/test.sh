#!/usr/bin/env bash
# spectra-resume — Phase 3b of /idd-all goes on with the change the branch of the issue already has (#350).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
W=$(git_fixture_mktemp) || exit 1
ALL="$PLUGIN/skills/idd-all/SKILL.md"
mkdir "$W/bin"; export LISTS="$W/lists"; mkdir "$LISTS"
printf '#!/bin/sh\n[ ! -e "$LISTS/no-gh" ] || exit 1\necho main\n' > "$W/bin/gh"
# `spectra list --json` and `spectra list --parked --json`: the names in $LISTS/active and $LISTS/parked
cat > "$W/bin/spectra" <<'STUB'
#!/bin/sh
[ ! -e "$LISTS/broken" ] || { echo oops; exit 0; }
case "$*" in *--parked*) key=parked ;; *) key=changes ;; esac
jq -Rn --arg k "$key" '{($k): [inputs | select(. != "") | {name: .}]}' < "$LISTS/$key"
STUB
python3 -c 'import os,sys; [os.chmod(p, 0o755) for p in sys.argv[1:]]' "$W/bin/gh" "$W/bin/spectra"; export PATH="$W/bin:$PATH"
R="$W/r"
new() { # a branch of #7 with nothing of its own
  rm -rf "$R" "$LISTS"/*; : > "$LISTS/changes"; : > "$LISTS/parked"
  git_fixture_init "$R" -b main; git -C "$R" config user.email d@example.test; git -C "$R" config user.name D
  archive 2026-01-01-idd-7-earlier; git -C "$R" update-ref refs/remotes/origin/main HEAD; git -C "$R" checkout -q -b idd/7-x; }
archive() { mkdir -p "$R/openspec/changes/archive/$1"; echo x > "$R/openspec/changes/archive/$1/tasks.md"; git -C "$R" add -A; GIT_COMMITTER_DATE="${2:-2026-12-01T08:00:00+0000}" git -C "$R" commit -qm "chore: archive $1 (#7)"; }
ask() { OUT=$(bash "$PLUGIN/scripts/spectra-resume.sh" --cwd "$R" --repo o/r --issue "${1:-7}" 2>&1); RC=$?; }
AT=$'\n→ Phase 3b: the newest of them was archived at '
want() { # name, exit code, line
  assert_eq "$1" "$2|$3" "$RC|$OUT"; }

echo "spectra-resume: what the branch has"
# spectra-scenario: idd-pr-hitl-modes / a Spectra run was broken off after its change was made / what Phase 3b does with the change of the branch
new; ask; want "no change of #7 but one that already landed" 0 "→ Phase 3b: new"
echo idd-7-login > "$LISTS/changes"; ask; want "an open change" 0 "→ Phase 3b: apply idd-7-login"
new; echo idd-7-login > "$LISTS/parked"; ask; want "a parked change" 0 "→ Phase 3b: apply idd-7-login"
new; archive 2026-12-01-idd-7-login; ask; want "archived on this branch" 0 "→ Phase 3b: archived idd-7-login${AT}2026-12-01T08:00:00Z"
git -C "$R" commit -q --allow-empty -m "fix: later (#7)"; ask; want "… a later commit does not move the time" 0 "→ Phase 3b: archived idd-7-login${AT}2026-12-01T08:00:00Z"
archive 2026-12-02-idd-7-fix1 2026-12-02T09:30:00+0800; ask; want "… and that of a repair round" 0 "→ Phase 3b: archived idd-7-login idd-7-fix1${AT}2026-12-02T01:30:00Z"
echo idd-7-fix2 > "$LISTS/changes"; ask; want "archived, and the change of a repair round is open" 0 "→ Phase 3b: apply idd-7-fix2"
new; echo idd-70-other > "$LISTS/changes"; archive 2026-12-01-idd-70-other; ask; want "changes of another issue" 0 "→ Phase 3b: new"

echo "spectra-resume: what cannot be read is no answer"
new; printf 'idd-7-a\nidd-7-b\n' > "$LISTS/changes"; ask; assert_eq "two open changes: stops" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^→ Phase 3b: stop: ')"
new; : > "$LISTS/broken"; ask; assert_eq "the list is not JSON: stops" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^→ Phase 3b: stop: ')"
new; : > "$LISTS/no-gh"; ask; want "the default branch cannot be read" 1 "→ Phase 3b: stop: the default branch of o/r could not be read"
new; git -C "$R" update-ref -d refs/remotes/origin/main; ask; want "origin's default branch is not here" 1 "→ Phase 3b: stop: what this branch adds to origin/main could not be read"
ask 07; assert_eq "a number that is none" 2 "$RC"

echo "spectra-resume: the text of idd-all"
B3="$(sed -n '/^### Phase 3b: /,/^### Phase 4: /p' "$ALL")"
at() { printf '%s\n' "$B3" | grep -nF -- "$1" | head -1 | cut -d: -f1; }
assert_true "it is asked after the preflight and before discuss" '[ "$(at "#### Step 3b.0.5")" -lt "$(at "scripts/spectra-resume.sh")" ] && [ "$(at "scripts/spectra-resume.sh")" -lt "$(at "#### Step 3b.1:")" ]'
# spectra-scenario: idd-pr-hitl-modes / the Diagnosis asks for more than the change of the branch / what Phase 3b does with what is asked for after the change
row() { printf '%s\n' "$B3" | grep -F "| \`$1" | head -1; }
for what in '這次重新診斷過' '比第二行印的封存時間新' '回答 `Needs decision` 的列也算' '沒有涵蓋的部分照契約第 7 步做成下一個 `idd-<N>-fix<k>`' 'Blocking'; do
  assert_grep "archived: $what" "$what" "$(row archived)"; done
assert_grep "apply: the change is held against the Diagnosis first" '先拿這個 change 與 Phase 2 的 Diagnosis' "$(row apply)"
assert_grep "propose is given the name that is looked for" 'Change name: idd-${N}-' "$(printf '%s\n' "$B3" | sed -n '/^#### Step 3b.3/,/^#### Step 3b.4/p')"
print_summary "spectra-resume (#350)"
