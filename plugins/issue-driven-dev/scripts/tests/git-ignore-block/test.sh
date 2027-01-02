#!/usr/bin/env bash
# test.sh — fixture-dir tests for git-ignore-block.sh (PsychQuant/issue-driven-development#192)
#
# Each test spins up a throwaway git repo in a temp dir, runs the helper against
# .git/info/exclude or .gitignore, and asserts behavior via `git check-ignore`.
# Self-contained — no live GitHub / network.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../../git-ignore-block.sh"

. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup

# Every throwaway repo lives under one root, which the EXIT trap of git_fixture_setup removes
# (a list appended inside "$(mk)" was lost with the subshell). A repo that cannot
# be created stops the run: with R="" every "$R/..." below is a path at the
# filesystem root (#431 verify).
TROOT="$(git_fixture_mktemp)" || exit 1
new_repo() {
  local d
  d="$(git_fixture_mktemp "$TROOT/repo.XXXXXX")" || exit 1
  git_fixture_init "$d" -b main
  git -C "$d" config user.email t@t.t
  git -C "$d" config user.name t
  git -C "$d" rev-parse --show-toplevel
}
mk() {
  local r
  r="$(new_repo)" && [ -n "$r" ] || { echo "FATAL: could not create a test repo under $TROOT" >&2; return 1; }
  printf '%s' "$r"
}

MARKER="IDD test block (#192)"
BEGINLINE="# >>> ${MARKER} >>>"

# --- Test 1: exclude direction → .git/info/exclude ignores the path ---------
R="$(mk)" || exit 1
bash "$SCRIPT" --target "$R/.git/info/exclude" --marker "$MARKER" --direction exclude ".claude/.idd/"
assert_exit "exclude exits 0" 0 $?
require "exclude: .claude/.idd/local.json now ignored" git -C "$R" check-ignore -q .claude/.idd/local.json
refute  "exclude: unrelated path not ignored"          git -C "$R" check-ignore -q src/main.py

# --- Test 2: idempotent re-run (same marker+body) → one block ---------------
R="$(mk)" || exit 1
bash "$SCRIPT" --target "$R/.git/info/exclude" --marker "$MARKER" --direction exclude ".claude/.idd/"
bash "$SCRIPT" --target "$R/.git/info/exclude" --marker "$MARKER" --direction exclude ".claude/.idd/"
CNT=$(grep -cF "$BEGINLINE" "$R/.git/info/exclude")
assert_eq "idempotent: block begin-sentinel appears once" "1" "$CNT"

# --- Test 3: stale block replaced (same marker, different body) ---------------
R="$(mk)" || exit 1
bash "$SCRIPT" --target "$R/.git/info/exclude" --marker "$MARKER" --direction exclude ".claude/old/"
bash "$SCRIPT" --target "$R/.git/info/exclude" --marker "$MARKER" --direction exclude ".claude/.idd/"
MCNT=$(grep -cF "$BEGINLINE" "$R/.git/info/exclude")
assert_eq "stale: begin-sentinel still once after upgrade" "1" "$MCNT"
require "stale: new pattern ignored" git -C "$R" check-ignore -q .claude/.idd/x
refute  "stale: old pattern gone"    git -C "$R" check-ignore -q .claude/old/x

# --- Test 4: adjacent user content preserved --------------------------------
R="$(mk)" || exit 1
printf '# user header\n*.log\n' > "$R/.git/info/exclude"
bash "$SCRIPT" --target "$R/.git/info/exclude" --marker "$MARKER" --direction exclude ".claude/.idd/"
assert_grep "preserve: user header kept" "# user header" "$(cat "$R/.git/info/exclude")"
require "preserve: user *.log still effective" git -C "$R" check-ignore -q debug.log
require "preserve: new exclude effective"      git -C "$R" check-ignore -q .claude/.idd/y

# --- Test 4b: the whole file, byte for byte (#952) ----------------------------
# spectra-scenario: git-ignore-block-writer-helper / A block is written again / the block between the user's lines
R="$(mk)" || exit 1; EXC="$R/.git/info/exclude"
block_of() { printf '# >>> %s >>>\n%s\n# <<< %s <<<\n' "$1" "$2" "$1"; }   # marker, pattern
write() { bash "$SCRIPT" --target "$EXC" --marker "$1" --direction exclude "$2"; }
{ printf '# top\n'; block_of "$MARKER" .old/; printf '*.log\n'; } > "$EXC"
write "$MARKER" .new/
assert_eq "a changed block goes to the end, the user's lines stay" "$(printf '# top\n*.log\n'; block_of "$MARKER" .new/)" "$(cat "$EXC")"
BEFORE="$(cksum < "$EXC")"; write "$MARKER" .new/
assert_eq "the same block again changes no byte" "$BEFORE" "$(cksum < "$EXC")"
write "another block" .more/
assert_eq "another marker gets a block of its own behind it" \
  "$(printf '# top\n*.log\n'; block_of "$MARKER" .new/; block_of "another block" .more/)" "$(cat "$EXC")"
{ printf '# top\n'; block_of "$MARKER" .new/; printf '*.log'; } > "$EXC"; BEFORE="$(cksum < "$EXC")"; write "$MARKER" .new/
assert_eq "a block that is up to date stays where it is, and the last line gets no newline" "$BEFORE" "$(cksum < "$EXC")"
printf '*.log' > "$EXC"; write "$MARKER" .new/
assert_eq "a last line without its newline is not joined with the block" "$(printf '*.log\n'; block_of "$MARKER" .new/)" "$(cat "$EXC")"

# --- Test 5: re-include direction → parent-dir-excluded carve-out trackable --
# spectra-scenario: git-ignore-block-writer-helper / A path below an ignored folder is re-included / the chain of a nested path
R="$(mk)" || exit 1
printf '.claude/\n' > "$R/.gitignore"
require "re-include precheck: path ignored before carve-out" git -C "$R" check-ignore -q .claude/.idd/issue-runs/x.jsonl
bash "$SCRIPT" --target "$R/.gitignore" --marker "$MARKER" --direction re-include ".claude/.idd/issue-runs"
refute  "re-include: issue-runs now trackable"          git -C "$R" check-ignore -q .claude/.idd/issue-runs/x.jsonl
require "re-include: sibling .claude/other still ignored" git -C "$R" check-ignore -q .claude/other/y
assert_eq "re-include: the lines for every folder on the way" \
  '!.claude .claude/* !.claude/.idd .claude/.idd/* !.claude/.idd/issue-runs' "$(sed -n '/^# >>>/,/^# <<</p' "$R/.gitignore" | sed '1d;$d' | tr '\n' ' ' | sed 's/ $//')"

# --- Test 6: usage errors -----------------------------------------------------
bash "$SCRIPT" --target /tmp/x --marker m --direction bogus foo 2>/dev/null
assert_exit "bad direction exits 2" 2 $?
bash "$SCRIPT" --marker m --direction exclude foo 2>/dev/null
assert_exit "missing --target exits 2" 2 $?
bash "$SCRIPT" --target /tmp/x --direction exclude 2>/dev/null
assert_exit "missing pattern exits 2" 2 $?
bash "$SCRIPT" --target 2>/dev/null   # valueless option must not hang/loop
assert_exit "valueless --target exits 2 (no infinite loop)" 2 $?

# --- Test 7: missing-END corruption → abort, surrounding content preserved ----
R="$(mk)" || exit 1
EXC="$R/.git/info/exclude"
mkdir -p "$(dirname "$EXC")"
printf '# >>> %s >>>\n.claude/old/\n# user line AFTER a corrupted (END-less) block\nsecrets/\n' "$MARKER" > "$EXC"
bash "$SCRIPT" --target "$EXC" --marker "$MARKER" --direction exclude ".claude/.idd/" 2>/dev/null
assert_exit "missing-END corruption → exit 2 (no delete-to-EOF)" 2 $?
assert_grep "missing-END: trailing user line preserved" "user line AFTER" "$(cat "$EXC")"
assert_grep "missing-END: secrets/ line preserved" "secrets/" "$(cat "$EXC")"

# --- Test 8: re-include idempotency (run twice → one block) -------------------
R="$(mk)" || exit 1
printf '.claude/\n' > "$R/.gitignore"
bash "$SCRIPT" --target "$R/.gitignore" --marker "$MARKER" --direction re-include ".claude/.idd/issue-runs"
bash "$SCRIPT" --target "$R/.gitignore" --marker "$MARKER" --direction re-include ".claude/.idd/issue-runs"
RCNT=$(grep -cF "$BEGINLINE" "$R/.gitignore")
assert_eq "re-include idempotent: begin-sentinel once" "1" "$RCNT"
refute "re-include idempotent: still trackable" git -C "$R" check-ignore -q .claude/.idd/issue-runs/x.jsonl

# --- Test 9: target allowlist (#194) — reject non-ignore-file targets ---------
bash "$SCRIPT" --target /tmp/idd-hax/.git/hooks/pre-commit --marker m --direction exclude ".x" 2>/dev/null
assert_exit "#194: .git/hooks/pre-commit target rejected → exit 2" 2 $?
bash "$SCRIPT" --target /tmp/idd-hax/random.txt --marker m --direction exclude ".x" 2>/dev/null
assert_exit "#194: arbitrary basename rejected → exit 2" 2 $?
# allowed basenames still work
RA="$(mk)" || exit 1
bash "$SCRIPT" --target "$RA/.gitignore" --marker "$MARKER" --direction exclude ".claude/.idd/"
assert_exit "#194: .gitignore basename allowed → exit 0" 0 $?
bash "$SCRIPT" --target "$RA/.git/info/exclude" --marker "$MARKER" --direction exclude ".claude/.idd/"
assert_exit "#194: exclude basename allowed → exit 0" 0 $?

# --- Test 10: an `exclude` target must be <git-dir>/info/exclude of a real repo (#431)
# Outside a work tree `git rev-parse --git-dir` prints nothing, so the callers'
# "$(git rev-parse --git-dir)/info/exclude" becomes /info/exclude. That case runs
# only where /info does not exist; a helper that still writes it fails here and
# leaves /info/exclude for the person running the tests to remove. If the file
# there holds exactly this test's own block (an earlier run of a broken helper
# wrote it), the case still runs — it cannot touch anything else — and the file
# must come out unchanged. Any other /info is reported, not silently dropped.
if [ ! -e /info ]; then
  bash "$SCRIPT" --target "/info/exclude" --marker m --direction exclude ".x" 2>/dev/null
  assert_exit "#431: empty git-dir (/info/exclude) rejected → exit 2" 2 $?
  assert_file_absent "#431: /info/exclude not created" /info/exclude
elif [ "$(cat /info/exclude 2>/dev/null)" = "$(printf '# >>> m >>>\n.x\n# <<< m <<<')" ]; then
  BEFORE="$(cksum < /info/exclude)"
  bash "$SCRIPT" --target "/info/exclude" --marker m --direction exclude ".x" 2>/dev/null
  assert_exit "#431: empty git-dir (/info/exclude) rejected → exit 2" 2 $?
  assert_eq "#431: leftover /info/exclude unchanged" "$BEFORE" "$(cksum < /info/exclude)"
else
  echo "  SKIP #431: empty git-dir (/info/exclude) — /info exists on this host"
fi
# A trailing newline in a path component is stripped by $(dirname …), so the
# probe would check a real git dir while the write lands next to it.
RN="$(mk)" || exit 1
bash "$SCRIPT" --target "$RN/.git"$'\n'"/info/exclude" --marker m --direction exclude ".x" 2>/dev/null
assert_exit "#431: newline in the git-dir component rejected → exit 2" 2 $?
assert_file_absent "#431: no '.git<newline>' dir created" "$RN/.git"$'\n'
bash "$SCRIPT" --target "$RN/.git/info/exclude"$'\n' --marker m --direction exclude ".x" 2>/dev/null
assert_exit "#431: trailing newline on the target rejected → exit 2" 2 $?
assert_file_absent "#431: no 'exclude<newline>' file created" "$RN/.git/info/exclude"$'\n'
# A .git FILE (linked worktree, submodule) passes `git --git-dir`, which follows
# its gitdir: line, but it is not a directory the helper can write under.
RW="$(mk)" || exit 1
git -C "$RW" commit -q --allow-empty -m init
git -C "$RW" worktree add -q "$TROOT/wt-gitfile" 2>/dev/null
bash "$SCRIPT" --target "$TROOT/wt-gitfile/.git/info/exclude" --marker m --direction exclude ".x" 2>/dev/null
assert_exit "#431: a .git file (gitfile) as the git dir rejected → exit 2" 2 $?
NG="$(git_fixture_mktemp "$TROOT/nongit.XXXXXX")" || exit 1
bash "$SCRIPT" --target "$NG/info/exclude" --marker m --direction exclude ".x" 2>/dev/null
assert_exit "#431: info/exclude under a non-git dir rejected → exit 2" 2 $?
assert_file_absent "#431: non-git info/ not created" "$NG/info"
RB="$(mk)" || exit 1
bash "$SCRIPT" --target "$RB/.git/hooks/exclude" --marker m --direction exclude ".x" 2>/dev/null
assert_exit "#431: <git-dir>/hooks/exclude (not info/) rejected → exit 2" 2 $?
assert_file_absent "#431: hooks/exclude not created" "$RB/.git/hooks/exclude"
bash "$SCRIPT" --target "$NG/some/where/exclude" --marker m --direction exclude ".x" 2>/dev/null
assert_exit "#431: arbitrary <dir>/exclude rejected → exit 2" 2 $?
assert_file_absent "#431: arbitrary parent dir not created" "$NG/some"
# the form the callers pass from a repo's top level is relative: .git/info/exclude
RR="$(mk)" || exit 1
( cd "$RR" && bash "$SCRIPT" --target "$(git rev-parse --git-dir)/info/exclude" --marker "$MARKER" --direction exclude ".claude/.idd/" )
assert_exit "#431: relative .git/info/exclude from the top level → exit 0" 0 $?
require "#431: relative target is effective" git -C "$RR" check-ignore -q .claude/.idd/local.json

# --- Test 11: the callers' target is the exclude file git reads (#446) --------
# In a linked worktree `git rev-parse --git-dir` is <repo>/.git/worktrees/<name>;
# git never reads info/exclude under it. `--git-path info/exclude` names the one
# every worktree shares. Both skills that call the helper for the third-party
# clone setup must pass that form, and the block they carry must work when run
# from a linked worktree, from the main checkout and from a subdirectory.
SKILLS_DIR="$HERE/../../../skills"
PLUGIN_ROOT_446="$(cd "$HERE/../../.." && pwd)"
# Print the fenced bash block of a skill file that calls the helper with the
# third-party clone marker.
third_party_block() {
  awk '
    /^[[:space:]]*```bash[[:space:]]*$/ { inb = 1; buf = ""; next }
    inb && /^[[:space:]]*```[[:space:]]*$/ {
      if (buf ~ /git-ignore-block\.sh/ && buf ~ /IDD third-party clone config/) { printf "%s", buf; found = 1; exit }
      inb = 0; next
    }
    inb { buf = buf $0 "\n" }
    END { exit found ? 0 : 1 }
  ' "$1"
}
RM="$(mk)" || exit 1
git -C "$RM" commit -q --allow-empty -m init
WT446="$TROOT/wt-446"
git -C "$RM" worktree add -q "$WT446" 2>/dev/null
require "#446: fixture — the linked worktree exists" test -f "$WT446/.git"
for skill in idd-issue idd-config; do
  f="$SKILLS_DIR/$skill/SKILL.md"
  BLOCK="$TROOT/block-$skill.sh"
  third_party_block "$f" > "$BLOCK"
  assert_exit "#446: $skill has a third-party clone helper call" 0 $?
  assert_output_grep "#446: $skill passes --git-path info/exclude" 'rev-parse --git-path info/exclude' "$BLOCK"
  refute_output_grep "#446: $skill block no longer builds the target from --git-dir" 'rev-parse --git-dir' "$BLOCK"
  # run the skill's own block from a fresh linked worktree
  R446="$(mk)" || exit 1
  git -C "$R446" commit -q --allow-empty -m init
  W446="$TROOT/wt-446-$skill"
  git -C "$R446" worktree add -q "$W446" 2>/dev/null
  ( cd "$W446" && CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT_446" bash "$BLOCK" ) >/dev/null 2>&1
  assert_exit "#446: $skill block run in a linked worktree → exit 0" 0 $?
  require "#446: $skill block — IDD config ignored in the linked worktree" git -C "$W446" check-ignore -q .claude/.idd/local.json
  require "#446: $skill block — the old config path is ignored there too" git -C "$W446" check-ignore -q .claude/issue-driven-dev.local.json
  require "#446: $skill block — ignored in the main checkout as well" git -C "$R446" check-ignore -q .claude/.idd/local.json
  assert_file_absent "#446: $skill block — nothing written under .git/worktrees/<name>/info" "$R446/.git/worktrees/wt-446-$skill/info/exclude"
  # … from the main checkout's top level and from a subdirectory of it
  R446B="$(mk)" || exit 1
  mkdir -p "$R446B/sub/dir"
  ( cd "$R446B/sub/dir" && CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT_446" bash "$BLOCK" ) >/dev/null 2>&1
  assert_exit "#446: $skill block run in a subdirectory → exit 0" 0 $?
  require "#446: $skill block — effective from a subdirectory" git -C "$R446B" check-ignore -q .claude/.idd/local.json
  assert_file_absent "#446: $skill block — no stray .git under the subdirectory" "$R446B/sub/dir/.git"
  ( cd "$R446B" && CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT_446" bash "$BLOCK" ) >/dev/null 2>&1
  assert_exit "#446: $skill block re-run at the top level → exit 0" 0 $?
  assert_eq "#446: $skill block — one block after two runs" 1 "$(grep -cF '# >>> IDD third-party clone config (#192) >>>' "$R446B/.git/info/exclude")"
done
# The helper itself: the --git-path form from a linked worktree is effective …
( cd "$WT446" && bash "$SCRIPT" --target "$(git rev-parse --git-path info/exclude)" --marker "$MARKER" --direction exclude ".claude/.idd/" ) 2>/dev/null
assert_exit "#446: --git-path target from a linked worktree → exit 0" 0 $?
require "#446: --git-path target is effective in the linked worktree" git -C "$WT446" check-ignore -q .claude/.idd/local.json
# … and the --git-dir form is the one git does not read (whatever the helper
# answers for it, the pattern must not be claimed effective).
RD="$(mk)" || exit 1
git -C "$RD" commit -q --allow-empty -m init
git -C "$RD" worktree add -q "$TROOT/wt-446-gitdir" 2>/dev/null
( cd "$TROOT/wt-446-gitdir" && bash "$SCRIPT" --target "$(git rev-parse --git-dir)/info/exclude" --marker "$MARKER" --direction exclude ".claude/.idd/" ) >/dev/null 2>&1
refute "#446: a block under .git/worktrees/<name>/info is not read by git" git -C "$TROOT/wt-446-gitdir" check-ignore -q .claude/.idd/local.json
# Outside any repository --git-path prints nothing, so the target is empty and
# the helper stops on its usage check instead of writing /info/exclude.
NG446="$(git_fixture_mktemp "$TROOT/nongit446.XXXXXX")" || exit 1
( cd "$NG446" && GIT_CEILING_DIRECTORIES="$TROOT" bash "$SCRIPT" --target "$(GIT_CEILING_DIRECTORIES="$TROOT" git rev-parse --git-path info/exclude 2>/dev/null)" --marker m --direction exclude ".x" ) 2>/dev/null
assert_exit "#446: outside a repository the --git-path target is empty → exit 2" 2 $?
assert_file_absent "#446: nothing created outside a repository" "$NG446/info"

# --- Test 12: no write through a symlink, .gitignore only inside a work tree,
#     and a failed write is not reported as success (#447) -------------------
# Every symlink points at a file under $TROOT; each refusal is checked by its
# exit code and by the pointed-to file staying byte-for-byte the same.
sum() { cksum < "$1"; }
new_hook() { # repo → path of an executable pre-commit hook under it
  printf '#!/bin/sh\nexit 0\n' > "$1/.git/hooks/pre-commit"
  /bin/chmod 755 "$1/.git/hooks/pre-commit"
  printf '%s' "$1/.git/hooks/pre-commit"
}
# (1) exclude: the target itself is a symlink to an executable hook
RS="$(mk)" || exit 1
HOOK="$(new_hook "$RS")"
BEFORE="$(sum "$HOOK")"
rm -f "$RS/.git/info/exclude"
ln -s ../hooks/pre-commit "$RS/.git/info/exclude"
bash "$SCRIPT" --target "$RS/.git/info/exclude" --marker m --direction exclude '.claude/*' 2>/dev/null
assert_exit "#447: exclude target that is a symlink → exit 2" 2 $?
assert_eq "#447: the hook behind the exclude symlink is unchanged" "$BEFORE" "$(sum "$HOOK")"
# (2) exclude: info/ is a symlink to hooks/
RS="$(mk)" || exit 1
rm -rf "$RS/.git/info"
ln -s hooks "$RS/.git/info"
bash "$SCRIPT" --target "$RS/.git/info/exclude" --marker m --direction exclude '.claude/*' 2>/dev/null
assert_exit "#447: <git-dir>/info that is a symlink → exit 2" 2 $?
assert_file_absent "#447: hooks/exclude not written through the info symlink" "$RS/.git/hooks/exclude"
# (3) .gitignore that is a symlink to an executable hook, both directions
# spec-example: git-ignore-block-writer-helper / the Stage 4.5 carve-out call on a .gitignore linked to a hook
RS="$(mk)" || exit 1
HOOK="$(new_hook "$RS")"
BEFORE="$(sum "$HOOK")"
ln -s .git/hooks/pre-commit "$RS/.gitignore"
bash "$SCRIPT" --target "$RS/.gitignore" --marker m --direction re-include ".claude/.idd/issue-runs" 2>/dev/null
assert_exit "#447: .gitignore symlink, re-include (Stage 4.5 call) → exit 2" 2 $?
bash "$SCRIPT" --target "$RS/.gitignore" --marker m --direction exclude '.claude/*' 2>/dev/null
assert_exit "#447: .gitignore symlink, exclude → exit 2" 2 $?
assert_eq "#447: the hook behind the .gitignore symlink is unchanged" "$BEFORE" "$(sum "$HOOK")"
# … the same call from the repo's top level with the relative target
( cd "$RS" && bash "$SCRIPT" --target .gitignore --marker m --direction re-include ".claude/.idd/issue-runs" ) 2>/dev/null
assert_exit "#447: relative .gitignore symlink from the top level → exit 2" 2 $?
assert_eq "#447: the hook is still unchanged" "$BEFORE" "$(sum "$HOOK")"
# … and under `bash -e`, the way runtime-ignore.sh runs the helper
bash -e "$SCRIPT" --target "$RS/.gitignore" --marker m --direction exclude '.claude/*' 2>/dev/null
assert_exit "#447: .gitignore symlink under bash -e → exit 2" 2 $?
# … while a fresh write, a no-op re-run and a replacement all succeed under bash -e
RE="$(mk)" || exit 1
bash -e "$SCRIPT" --target "$RE/.git/info/exclude" --marker m --direction exclude '.old'
assert_exit "#447: first write under bash -e → exit 0" 0 $?
bash -e "$SCRIPT" --target "$RE/.git/info/exclude" --marker m --direction exclude '.old'
assert_exit "#447: no-op re-run under bash -e → exit 0" 0 $?
bash -e "$SCRIPT" --target "$RE/.git/info/exclude" --marker m --direction exclude '.new'
assert_exit "#447: block replacement under bash -e → exit 0" 0 $?
assert_eq "#447: one block after the replacement" 1 "$(grep -cF '# >>> m >>>' "$RE/.git/info/exclude")"
# (4) a dangling .gitignore symlink: the file it names is not created
RS="$(mk)" || exit 1
ln -s .git/hooks/post-checkout "$RS/.gitignore"
bash "$SCRIPT" --target "$RS/.gitignore" --marker m --direction exclude '.claude/*' 2>/dev/null
assert_exit "#447: dangling .gitignore symlink → exit 2" 2 $?
assert_file_absent "#447: the dangling symlink's target is not created" "$RS/.git/hooks/post-checkout"
# (5) a .gitignore whose parent directory is a symlink into the git dir
RS="$(mk)" || exit 1
ln -s .git/hooks "$RS/hk"
bash "$SCRIPT" --target "$RS/hk/.gitignore" --marker m --direction exclude '.claude/*' 2>/dev/null
assert_exit "#447: .gitignore under a symlink into .git/hooks → exit 2" 2 $?
assert_file_absent "#447: nothing written into .git/hooks" "$RS/.git/hooks/.gitignore"
# (6) .gitignore outside every work tree, inside the git dir, or under a
#     missing directory is refused, and no directory is created
# spec-example: git-ignore-block-writer-helper / refused and accepted .gitignore targets
NG447="$(git_fixture_mktemp "$TROOT/nongit447.XXXXXX")" || exit 1
bash "$SCRIPT" --target "$NG447/.gitignore" --marker m --direction exclude '.claude/*' 2>/dev/null
assert_exit "#447: .gitignore outside any work tree → exit 2" 2 $?
assert_file_absent "#447: no .gitignore created outside a work tree" "$NG447/.gitignore"
bash "$SCRIPT" --target "$NG447/a/b/.gitignore" --marker m --direction exclude '.claude/*' 2>/dev/null
assert_exit "#447: .gitignore under a missing directory → exit 2" 2 $?
assert_file_absent "#447: the missing parent directories are not created" "$NG447/a"
RS="$(mk)" || exit 1
bash "$SCRIPT" --target "$RS/.git/.gitignore" --marker m --direction exclude '.claude/*' 2>/dev/null
assert_exit "#447: .gitignore inside the git dir → exit 2" 2 $?
assert_file_absent "#447: no .gitignore written in the git dir" "$RS/.git/.gitignore"
bash "$SCRIPT" --target "$RS/sub/.gitignore" --marker m --direction exclude '.claude/*' 2>/dev/null
assert_exit "#447: .gitignore under a missing subdirectory of a work tree → exit 2" 2 $?
assert_file_absent "#447: the missing subdirectory is not created" "$RS/sub"
mkdir "$RS/sub"
bash "$SCRIPT" --target "$RS/sub/.gitignore" --marker m --direction exclude '.claude/*'
assert_exit "#447: .gitignore in an existing subdirectory of a work tree → exit 0" 0 $?
require "#447: nested .gitignore is effective" git -C "$RS" check-ignore -q sub/.claude/x
# (7) GIT_DIR / GIT_COMMON_DIR / GIT_WORK_TREE in the caller's environment do
#     not make a non-repository pass either check
RS="$(mk)" || exit 1
mkdir -p "$NG447/fake/info"
printf 'ref: refs/heads/main\n' > "$NG447/fake/HEAD"
GIT_COMMON_DIR="$RS/.git" bash "$SCRIPT" --target "$NG447/fake/info/exclude" --marker m --direction exclude '.x' 2>/dev/null
assert_exit "#447: GIT_COMMON_DIR does not make a dir with a HEAD file a git dir → exit 2" 2 $?
assert_file_absent "#447: no exclude written in the fake git dir" "$NG447/fake/info/exclude"
GIT_DIR="$RS/.git" bash "$SCRIPT" --target "$NG447/.gitignore" --marker m --direction exclude '.x' 2>/dev/null
assert_exit "#447: GIT_DIR does not put an outside directory in a work tree → exit 2" 2 $?
GIT_DIR="$RS/.git" GIT_WORK_TREE="$NG447" bash "$SCRIPT" --target "$NG447/.gitignore" --marker m --direction exclude '.x' 2>/dev/null
assert_exit "#447: GIT_WORK_TREE does not either → exit 2" 2 $?
assert_file_absent "#447: no .gitignore written outside the work tree" "$NG447/.gitignore"
# (8) target forms that are not a plain file path
RS="$(mk)" || exit 1
bash "$SCRIPT" --target "$RS/.gitignore/" --marker m --direction exclude '.x' 2>/dev/null
assert_exit "#447: target with a trailing slash → exit 2" 2 $?
assert_file_absent "#447: trailing slash — nothing created" "$RS/.gitignore"
mkdir "$RS/-d"
( cd "$RS" && bash "$SCRIPT" --target "-d/.gitignore" --marker m --direction exclude '.x' ) 2>/dev/null
assert_exit "#447: target starting with '-' → exit 2" 2 $?
assert_file_absent "#447: '-' target — nothing created" "$RS/-d/.gitignore"
mkdir "$RS/.gitignore"
bash "$SCRIPT" --target "$RS/.gitignore" --marker m --direction exclude '.x' 2>/dev/null
assert_exit "#447: target that is a directory → exit 2" 2 $?
# (9) a write that fails is reported with a non-zero exit code (1), not 0
# spec-example: git-ignore-block-writer-helper / a file stands where info/ would be created
RS="$(mk)" || exit 1
rm -rf "$RS/.git/info"
printf 'not a directory\n' > "$RS/.git/info"
bash "$SCRIPT" --target "$RS/.git/info/exclude" --marker m --direction exclude '.x' 2>/dev/null
assert_exit "#447: <git-dir>/info cannot be created (a file is there) → exit 1" 1 $?
assert_eq "#447: the file in its place is unchanged" "not a directory" "$(cat "$RS/.git/info")"
RS="$(mk)" || exit 1
rm -rf "$RS/.git/info"
bash "$SCRIPT" --target "$RS/.git/info/exclude" --marker "$MARKER" --direction exclude ".claude/.idd/"
assert_exit "#447: a missing <git-dir>/info is created → exit 0" 0 $?
require "#447: the exclude written into the new info/ is effective" git -C "$RS" check-ignore -q .claude/.idd/local.json
if [ "$(id -u)" != 0 ]; then
  RS="$(mk)" || exit 1
  printf '*.log\n' > "$RS/.gitignore"
  /bin/chmod 444 "$RS/.gitignore"
  bash "$SCRIPT" --target "$RS/.gitignore" --marker m --direction exclude '.x' 2>/dev/null
  assert_exit "#447: append to a read-only .gitignore fails → exit 1" 1 $?
  assert_eq "#447: the read-only .gitignore is unchanged" '*.log' "$(cat "$RS/.gitignore")"
  mkdir "$RS/ro"
  /bin/chmod 555 "$RS/ro"
  bash "$SCRIPT" --target "$RS/ro/.gitignore" --marker m --direction exclude '.x' 2>/dev/null
  assert_exit "#447: .gitignore cannot be created in a read-only directory → exit 1" 1 $?
  /bin/chmod 755 "$RS/ro"
  # the replace path: a stale block in a file whose directory refuses the temp file
  RS="$(mk)" || exit 1
  bash "$SCRIPT" --target "$RS/.git/info/exclude" --marker m --direction exclude '.old'
  /bin/chmod 555 "$RS/.git/info"
  bash "$SCRIPT" --target "$RS/.git/info/exclude" --marker m --direction exclude '.new' 2>/dev/null
  RC=$?
  /bin/chmod 755 "$RS/.git/info"
  assert_exit "#447: replacing a block where the temp file cannot be made → exit 1" 1 "$RC"
  assert_grep "#447: the old block is left in place" ".old" "$(cat "$RS/.git/info/exclude")"
else
  echo "  SKIP #447: read-only write failures — running as root"
fi

print_summary "git-ignore-block"
