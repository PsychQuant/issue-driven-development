#!/usr/bin/env bash
# test.sh — one /idd-edit run, all four modes, the way an agent runs it (#351).
#
# Verify rounds 6 and 7 found the same defect twice: the skill was written as
# one bash script spanning the user's confirmation, but the preview and the
# write are separate tool calls, so shell variables, arrays, `continue` and the
# run's exit code did not survive. The run's state now lives in the helper
# (run-start → prepare → apply | discard → finish). Part A tests the helper
# against a fake gh; part B runs the SKILL's own step blocks — every mode
# confirmed, plus a decline, a refusal, a half-done batch and a PICK — one
# fresh shell per block, with ${CLAUDE_PLUGIN_ROOT} substituted the way Claude
# Code does, an environment holding no IDD variable, and only the documented
# values pasted in, under zsh (the agent's Bash tool) and bash.
#
# Change: openspec/changes/idd-edit-in-place-correction (tasks section 14)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
# The sandbox root goes under /tmp, whatever TMPDIR the caller has (#794). $WORK is made inside the root and holds
# the body files this suite hands to --body-file. The helper refuses a body file under /var unless it lies below the
# temporary directory of the helper's own process, and that directory is the /var/tmp one set below, not the
# caller's. With the root under the caller's TMPDIR, macOS's default (/var/folders/…/T) put every body file under
# /private/var and outside the helper's temporary directory: run-start exited 5 and 172 checks failed. Before #452
# $WORK was /tmp/idd-er-XXXXXX for the same reason.
TMPDIR=/tmp; export TMPDIR
git_fixture_setup
PLUGIN="$(cd "$HERE/../../.." && pwd)"
HELPER="$PLUGIN/scripts/idd-edit-helper.py"
SKILL="$PLUGIN/skills/idd-edit/SKILL.md"
FAKE="$HERE/../correct-flow/fake-gh.py"

WORK="$(git_fixture_mktemp)" || exit 1
TMPDIR="$(git_fixture_mktemp /var/tmp/idd-er-tmp-XXXXXX)" || exit 1
export TMPDIR
cleanup() { chmod -R u+rwx "$WORK" "$TMPDIR" 2>/dev/null; rm -rf "$WORK" "$TMPDIR"; }
trap 'cleanup; git_fixture_cleanup' EXIT

# ── This suite's own time limit (#508, #519) ──
# Most of this suite's run time is CPU time (about 65 s on an 18-core Mac), so it takes longer on a busy machine:
# run alone it took 84 s at a load near 20 and 123 s at a load of 60 to 100 (#508), and inside full runs up to
# 168 s (the run recorded on #512).
# Once, at a load near 50 and with another full run using the same working tree, the aggregator cut it off at its
# 180 s default with no failing check; that has not been reproduced. The `timeout` file next to this script raises
# the limit for this suite only. The limit has two bounds. It has to be well above the default. And it has to
# leave the aggregator time to report a hung run, with its summary, before the CI job's own limit cancels the job.
# That limit is 2400 s (40 minutes in .github/workflows/tests.yml: raised from 20 with #478, and from 30 with #529,
# when the margin below was 40 s). Of the 45 jobs of the tests workflow that passed from 2026-12-07 to 12-11 (UTC),
# the slowest took 1280 s from its start to its end, so a run that hangs here ends at about 1280 + 480 = 1760 s,
# 640 s before the job's limit (when the bound was set, on 28 runs of 2026-11-10 to 11-12, it was 654 + 480 = 1134 s
# against 1200 s, 66 s before). Measure the jobs again before raising the bound (`gh run list --workflow tests.yml`,
# then each run's job).
LIMIT_MIN=360; LIMIT_MAX=480
limit_in_bounds() { [ "${1:-0}" -ge "$LIMIT_MIN" ] 2>/dev/null && [ "$1" -le "$LIMIT_MAX" ] 2>/dev/null; }
refute  "359 s is below the lower bound" limit_in_bounds 359
require "360 s, twice the default, is the lower bound" limit_in_bounds 360
require "480 s is the upper bound" limit_in_bounds 480
refute  "481 s is above the upper bound" limit_in_bounds 481
refute  "600 s is above the upper bound" limit_in_bounds 600
LIMIT_FILE="$HERE/timeout"
assert_file_exists "this suite has a timeout file" "$LIMIT_FILE"
LIMIT_SECS="$(tr -cd '0-9' < "$LIMIT_FILE" 2>/dev/null)"
assert_eq "the file holds one number and nothing else (the aggregator keeps every digit it finds)" "${LIMIT_SECS:-no number}" "$(cat "$LIMIT_FILE" 2>/dev/null)"
require "this suite's limit is within the bounds" limit_in_bounds "${LIMIT_SECS:-0}"
# The aggregator applies the file. The stand-in suite does not carry the name of a real suite. The aggregator used
# to name each suite's log after the suite alone, so a stand-in called edit-run emptied the log of this very run;
# since #518 each run has a log directory of its own, and the distinct name is kept only to read the output easily.
STANDIN="er-limit"
[ ! -e "$HERE/../$STANDIN" ]
assert_exit "the stand-in suite's name is not the name of a real suite" 0 $?
# The nested runs work inside $WORK, below the EXIT trap set above. TERM and HUP interrupt this suite at once, and
# bash runs that trap on the way out. INT (Ctrl-C included) does not interrupt it while a nested run is going: the
# suite runs to its end and the trap runs then (measured with bash 5.3 and 3.2, #529). Either way the sandbox is
# removed with the rest of $WORK (#519). The nested aggregator's log directory is made inside the sandbox too (TMPDIR
# below, #518), so it goes with it. When the signal reaches this
# shell alone the nested aggregator is not stopped; it runs on until its stand-in suite ends, 3 s after it started.
LIMIT_SB="$WORK/limit"; mkdir -p "$LIMIT_SB"
# limit_run <sandbox name> <timeout file to copy in, or ''> → the aggregator's exit code; its output is in <sandbox>/out.
# The sandbox holds one stand-in suite that sleeps 3 s, and the global limit is 1 s.
limit_run() {
  local sb="$LIMIT_SB/$1"
  mkdir -p "$sb/tests/$STANDIN"
  printf '#!/usr/bin/env bash\nsleep 3\n' > "$sb/tests/$STANDIN/test.sh"
  [ -n "$2" ] && cp "$2" "$sb/tests/$STANDIN/timeout"
  TMPDIR="$sb" IDD_TESTS_DIR="$sb/tests" IDD_SUITE_TIMEOUT=1 bash "$PLUGIN/scripts/run-all-tests.sh" > "$sb/out" 2>&1
}
# limit_applied <check name> <sandbox name> <timeout file or ''> → passes when the aggregator exits 0. When it does
# not, the failure line carries its exit code and the end of its output, so the reason can be read off the log (#519).
limit_applied() {
  local rc; limit_run "$2" "$3"; rc=$?
  if [ "$rc" -eq 0 ]; then pass "$1"
  else fail "$1" "the aggregator exited $rc; its output ends: $(tail -n 6 "$LIMIT_SB/$2/out" 2>/dev/null | tr '\n' '|')"; fi
}
limit_applied "the aggregator applies this suite's limit, not the global one → 0" with-file "$LIMIT_FILE"
# The same run without the file has to time out, or the check above would pass whatever the file holds. It runs in
# a subshell: what is checked is the failure line it prints, and that line must not count against this suite.
CONTROL="$(limit_applied "control" without-file "")"
assert_grep "without the file the stand-in times out at the global limit" 'TIMEOUT(1s)' "$CONTROL"
assert_grep "a failing limit check shows the aggregator's exit code" 'the aggregator exited 1' "$CONTROL"
rm -rf "$LIMIT_SB"
# ── end of the time limit checks ──
export FAKE_GH_STORE="$WORK/store"; mkdir -p "$FAKE_GH_STORE"
mkdir -p "$WORK/bin"
printf '#!/bin/sh\nexec python3 "%s" "$@"\n' "$FAKE" >"$WORK/bin/gh"; chmod +x "$WORK/bin/gh"
export PATH="$WORK/bin:$PATH"
printf 'kiki830621' >"$FAKE_GH_STORE/user"
printf '{"viewerPermission": "ADMIN", "isPrivate": false}' >"$FAKE_GH_STORE/repo.json"
REPO="$WORK/repo"; mkdir -p "$REPO"; git_fixture_init "$REPO"

# mkrec <file> <login> <assoc> <body>
mkrec() {
  python3 - "$FAKE_GH_STORE/$1" "$2" "$3" "$4" <<'PY'
import json, sys
path, login, assoc, body = sys.argv[1:]
json.dump({"body": body, "user": {"login": login}, "author_association": assoc,
           "html_url": "https://github.com/o/r/issues/1"}, open(path, "w"))
PY
}
body_of() { python3 -c 'import json,sys;sys.stdout.write(json.load(open(sys.argv[1]))["body"])' "$FAKE_GH_STORE/$1"; }
val() { sed -n "s/^$1=//p" "$2" | head -1; }
vals() { sed -n "s/^$1=//p" "$2"; }
# h <label> <args...> — the helper, run in the clone
h() {
  local label="$1"; shift
  (cd "$REPO" && python3 "$HELPER" "$@") >"$WORK/$label.out" 2>"$WORK/$label.err"
  RC=$?
}
count_runs() { find "$TMPDIR" -maxdepth 1 -name 'idd-run-*' | wc -l | tr -d ' '; }
SECTION_BODY='## Notes
wrong text

## Next
- keep me'
printf 'right text\n' >"$WORK/fix.md"

# ═══ Part A — the helper ════════════════════════════════════════════════════
echo "A1. run-start"
h a1 run-start --default-repo o/r -- comment:100 --append --body-file "$WORK/fix.md" --reason "add a note"
assert_exit "run-start succeeds" 0 "$RC"
RUN="$(val RUN "$WORK/a1.out")"
require "it prints RUN=" test -d "$RUN"
assert_eq "it prints the repository" "o/r" "$(val REPO "$WORK/a1.out")"
assert_eq "it resolves the privacy tier (admin, public → warn)" "warn" "$(val SCRUB "$WORK/a1.out")"
assert_eq "it prints the target" "comment:100" "$(val TARGET "$WORK/a1.out")"
h a1b run-start --default-repo o/r -- comment:100 --replace --body-file "$WORK/fix.md"
assert_exit "R4 still refuses --replace without a scope (exit 3)" 3 "$RC"
h a1c run-start -- comment:100 --append --body-file "$WORK/fix.md"
assert_exit "no repository is a usage error" 2 "$RC"
printf '100\n101\n102\n' >"$FAKE_GH_STORE/issue-7-comment-ids"
h a1d run-start --default-repo o/r -- '#7' --last --append --body-file "$WORK/fix.md" --reason x
assert_eq "--last resolves to the newest comment" "comment:102" "$(val TARGET "$WORK/a1d.out")"
h a1e run-start --default-repo o/r -- '#7' --append --body-file "$WORK/fix.md" --reason x
assert_eq "#N without --last asks the agent to pick" "#7" "$(val PICK "$WORK/a1e.out")"
printf '{"viewerPermission": "READ", "isPrivate": false}' >"$FAKE_GH_STORE/repo.json"
h a1f run-start --default-repo o/r -- comment:100 --append --body-file "$WORK/fix.md" --reason x
assert_eq "a read-only repository is enforce" "enforce" "$(val SCRUB "$WORK/a1f.out")"
printf '{"viewerPermission": "WRITE", "isPrivate": true}' >"$FAKE_GH_STORE/repo.json"
h a1g run-start --default-repo o/r -- comment:100 --append --body-file "$WORK/fix.md" --reason x
assert_eq "a private repository you can write is light" "light" "$(val SCRUB "$WORK/a1g.out")"
printf '{"viewerPermission": "ADMIN", "isPrivate": false}' >"$FAKE_GH_STORE/repo.json"
for f in a1 a1d a1e a1f a1g; do h "x-$f" finish --run "$(val RUN "$WORK/$f.out")"; done

# start <label> <args...> — run-start, RUN and SCRUB into variables
start() { local l="$1"; shift; h "$l" run-start --default-repo o/r -- "$@"; RUN="$(val RUN "$WORK/$l.out")"; SCRUB="$(val SCRUB "$WORK/$l.out")"; }

echo "A2. --append, confirmed"
mkrec comment-200.json kiki830621 MEMBER "first line"
start a2 comment:200 --append --body-file "$WORK/fix.md" --reason "add a note"
h a2p prepare --run "$RUN" --target comment:200
assert_exit "prepare succeeds" 0 "$RC"
assert_output_grep "the preview carries the appended text" "right text" "$(val PREVIEW "$WORK/a2p.out")"
assert_output_grep "the diff shows the added lines" "+right text" "$(val DIFF "$WORK/a2p.out")"
A2B="$(val BACKUP "$WORK/a2p.out")"
assert_eq "the backup holds the old body exactly" "first line" "$(cat "$A2B")"
require "backups live in the user's temp dir, under idd-edit-backup" test "$(dirname "$A2B")" = "$(cd "$TMPDIR" && pwd -P)/idd-edit-backup"
h a2a apply --run "$RUN" --target comment:200 --scrub-attested "$SCRUB"
assert_exit "apply succeeds" 0 "$RC"
assert_eq "it reports edited" "edited" "$(val RESULT "$WORK/a2a.out")"
assert_output_grep "the comment holds the appended text" "right text" <(body_of comment-200.json)
assert_output_grep "and the edit marker" 'idd:edit mode="append"' <(body_of comment-200.json)
h a2f finish --run "$RUN"
assert_exit "finish exits 0" 0 "$RC"
assert_output_grep "the report counts one edit" "edited: 1 / refused: 0" "$WORK/a2f.out"
refute "finish removes the run directory" test -d "$RUN"

echo "A3. --replace --section and --scope whole-comment, --prepend-note"
mkrec comment-201.json kiki830621 MEMBER "$SECTION_BODY"
start a3 comment:201 --replace --section "## Notes" --body-file "$WORK/fix.md" --reason r
h a3p prepare --run "$RUN" --target comment:201
h a3a apply --run "$RUN" --target comment:201 --scrub-attested "$SCRUB"
assert_eq "section replace is edited" "edited" "$(val RESULT "$WORK/a3a.out")"
assert_output_grep "the section holds the new text" "right text" <(body_of comment-201.json)
assert_output_grep "the next section is kept" "- keep me" <(body_of comment-201.json)
refute_output_grep "the old text is gone" "wrong text" <(body_of comment-201.json)
h a3f finish --run "$RUN"
mkrec comment-202.json kiki830621 MEMBER "old whole"
start a3w comment:202 --replace --scope whole-comment --body-file "$WORK/fix.md" --reason r
h a3wp prepare --run "$RUN" --target comment:202
h a3wa apply --run "$RUN" --target comment:202 --scrub-attested "$SCRUB"
assert_output_grep "whole-comment replace writes the new text" "right text" <(body_of comment-202.json)
refute_output_grep "and drops the old one" "old whole" <(body_of comment-202.json)
h a3wf finish --run "$RUN"
mkrec comment-203.json kiki830621 MEMBER "stale analysis"
start a3n comment:203 --prepend-note --reason "superseded by a later run"
h a3np prepare --run "$RUN" --target comment:203
h a3na apply --run "$RUN" --target comment:203 --scrub-attested "$SCRUB"
assert_eq "the note is the first line" "> ⚠️ **Edit $(date +%Y-%m-%d)**: superseded by a later run" "$(body_of comment-203.json | head -1)"
h a3nf finish --run "$RUN"

echo "A4. R5 and override"
mkrec comment-204.json collaborator MEMBER "their words"
start a4 comment:204 --append --body-file "$WORK/fix.md" --reason r
h a4p prepare --run "$RUN" --target comment:204
assert_eq "someone else's comment is refused" "R5" "$(val REASON "$WORK/a4p.out")"
h a4f finish --run "$RUN"
assert_exit "a refusal makes the run exit 4" 4 "$RC"
assert_output_grep "the report names it" "✗ REFUSED(R5) comment:204" "$WORK/a4f.out"
assert_output_grep "and gives the override hint outside --correct" "override: --override-user-content" "$WORK/a4f.out"
start a4o comment:204 --append --body-file "$WORK/fix.md" --override-user-content --reason "agreed with them"
h a4op prepare --run "$RUN" --target comment:204
h a4oa apply --run "$RUN" --target comment:204 --scrub-attested "$SCRUB"
assert_output_grep "an override writes its own marker" "override-user-content" <(body_of comment-204.json)
h a4of finish --run "$RUN"
assert_exit "the overridden run exits 0" 0 "$RC"

echo "A5n. the visible line (#424)"
TODAY="$(date +%Y-%m-%d)"
mkrec comment-290.json kiki830621 MEMBER "$SECTION_BODY"
printf 'right text\n' >"$WORK/fix-n.md"
start a5n comment:290 --correct --section "## Notes" --body-file "$WORK/fix-n.md" --note "改用方案 B"
h a5np prepare --run "$RUN" --target comment:290
assert_output_grep "the preview carries the visible line" "_更正於 ${TODAY}：改用方案 B_" "$(val PREVIEW "$WORK/a5np.out")"
h a5na apply --run "$RUN" --target comment:290 --scrub-attested warn --state "$(val STATE "$WORK/a5np.out")"
h a5nf finish --run "$RUN"
assert_exit "a noted correction exits 0" 0 "$RC"
N290="$(body_of comment-290.json)"
assert_grep "the written section has the visible line" "_更正於 ${TODAY}：改用方案 B_" "$N290"
assert_eq "the line comes after the text and before the marker" "True" "$(python3 -c '
import sys
b = sys.argv[1]
print(b.index("right text") < b.index("_更正於") < b.index("<!-- idd:edit") < b.index("## Next"))' "$N290")"
mkrec comment-291.json kiki830621 MEMBER "$SECTION_BODY"
start a5n2 comment:291 --correct --section "## Notes" --body-file "$WORK/fix-n.md"
h a5n2p prepare --run "$RUN" --target comment:291
h a5n2a apply --run "$RUN" --target comment:291 --scrub-attested warn --state "$(val STATE "$WORK/a5n2p.out")"
h a5n2f finish --run "$RUN"
assert_grep "without --note the line still marks the date" "_Corrected ${TODAY}_" "$(body_of comment-291.json)"
mkrec comment-292.json kiki830621 MEMBER "a"
h a5n3 run-start --default-repo o/r -- comment:292 --append --body-file "$WORK/fix-n.md" --reason r --note x
assert_exit "--note on another mode exits 2" 2 "$RC"
h a5n4 run-start --default-repo o/r -- comment:292 --correct --scope whole-comment --body-file "$WORK/fix-n.md" --note "$(printf 'two\nlines')"
assert_exit "a two-line --note exits 2" 2 "$RC"
h a5n5 run-start --default-repo o/r -- comment:292 --correct --scope whole-comment --body-file "$WORK/fix-n.md" --note "$(python3 -c 'print("x"*201)')"
assert_exit "a --note over 200 characters exits 2" 2 "$RC"
h a5n6 run-start --default-repo o/r -- comment:292 --correct --scope whole-comment --body-file "$WORK/fix-n.md" --note 'x --> <!-- y'
assert_exit "a --note holding an HTML comment token exits 2" 2 "$RC"
echo "A5r3. round 3: markers only, an earlier line, --note characters"
printf '<!-- idd:dashboard v=1 -->\nreal text\n' >"$WORK/dash-body.md"
mkrec comment-294.json kiki830621 MEMBER "$(cat "$WORK/dash-body.md")"
printf '<!-- idd:dashboard v=1 -->\n' >"$WORK/marker-only.md"
h a5m run-start --default-repo o/r -- comment:294 --correct --scope whole-comment --body-file "$WORK/marker-only.md"
assert_exit "a replacement of markers only is refused before prepare" 2 "$RC"
assert_eq "and the comment is unchanged" "$(cat "$WORK/dash-body.md")" "$(body_of comment-294.json)"
mkrec comment-295.json kiki830621 MEMBER "$SECTION_BODY"
printf 'right text\n\n_更正於 2026-01-01：old claim_\n' >"$WORK/fix-old.md"
start a5o comment:295 --correct --section "## Notes" --body-file "$WORK/fix-old.md" --note "new claim"
h a5op prepare --run "$RUN" --target comment:295
h a5oa apply --run "$RUN" --target comment:295 --scrub-attested warn --state "$(val STATE "$WORK/a5op.out")"
h a5of finish --run "$RUN"
N295="$(body_of comment-295.json)"
refute_grep "an earlier visible line in the replacement is dropped" "old claim" "$N295"
assert_eq "one visible line remains" "1" "$(printf '%s\n' "$N295" | grep -cE '^_(更正於|Corrected) ')"
for bad in 'a <b>' 'a > b' "$(printf 'a\033b')" "$(printf 'a\342\200\250b')" "$(printf 'a\342\200\256b')"; do
  h a5c run-start --default-repo o/r -- comment:292 --correct --scope whole-comment --body-file "$WORK/fix-n.md" --note "$bad"
  assert_exit "--note refuses a character it should not carry" 2 "$RC"
done
mkdir -p "$WORK/home/.cache/idd/corrections" "$WORK/home/.claude/jobs/x/tmp" "$WORK/home/notes"
for p in .cache/idd/corrections/fix.md .claude/jobs/x/tmp/fix.md notes/fix.md; do
  cp "$WORK/fix-n.md" "$WORK/home/$p"
  HOME="$WORK/home" h a5q run-start --default-repo o/r -- comment:292 --correct --scope whole-comment --body-file "$WORK/home/$p"
  assert_exit "--body-file still reads ~/$p" 0 "$RC"
  h a5qf finish --run "$(val RUN "$WORK/a5q.out")"
done

echo "A5r5. round 5: an earlier line anywhere in the replacement, markers only"
mkrec comment-297.json kiki830621 MEMBER "$SECTION_BODY"
printf 'right text\n\n_更正於 2026-01-01：old claim_\n<!-- idd:comment type=decision date=2026-01-01 -->\n' >"$WORK/fix-mid.md"
start a5v comment:297 --correct --section "## Notes" --body-file "$WORK/fix-mid.md" --note "new claim"
h a5vp prepare --run "$RUN" --target comment:297
h a5va apply --run "$RUN" --target comment:297 --scrub-attested warn --state "$(val STATE "$WORK/a5vp.out")"
h a5vf finish --run "$RUN"
N297="$(body_of comment-297.json)"
refute_grep "an earlier line before a marker is dropped" "old claim" "$N297"
assert_eq "one visible line remains" "1" "$(printf '%s\n' "$N297" | grep -cE '^_(更正於|Corrected) ')"
printf '<!-- idd:edit mode="append" date="2026-01-01" -->\n' >"$WORK/append-marker.md"
h a5w run-start --default-repo o/r -- comment:297 --correct --section "## Notes" --body-file "$WORK/append-marker.md"
assert_exit "a replacement of another mode's marker only is refused" 2 "$RC"

echo "A5r8. round 8: text before the trailing group is kept as it is; look-alike text is kept"
printf 'right text\n\n_更正於 2026-01-01：old claim_\n\nmore text\n' >"$WORK/fix-middle.md"
h a5x run-start --default-repo o/r -- comment:297 --correct --section "## Notes" --body-file "$WORK/fix-middle.md" --note "new"
assert_exit "an earlier visible line before the end is accepted" 0 "$RC"
h a5xf finish --run "$(val RUN "$WORK/a5x.out")"
mkrec comment-298.json kiki830621 MEMBER "$SECTION_BODY"
printf 'the format:\n\n```text\n_更正於 2026-01-01：說明_\n```\n\n_更正於 後來又改了一次，這是正文_\n' >"$WORK/fix-fence.md"
start a5y comment:298 --correct --section "## Notes" --body-file "$WORK/fix-fence.md" --note "new"
h a5yp prepare --run "$RUN" --target comment:298
h a5ya apply --run "$RUN" --target comment:298 --scrub-attested warn --state "$(val STATE "$WORK/a5yp.out")"
h a5yf finish --run "$RUN"
N298="$(body_of comment-298.json)"
assert_grep "a look-alike line inside a code fence is kept" "_更正於 2026-01-01：說明_" "$N298"
assert_grep "prose that only starts like the line is kept" "_更正於 後來又改了一次，這是正文_" "$N298"
assert_grep "the new line is written" "_更正於 ${TODAY}：new_" "$N298"
mkrec comment-289.json kiki830621 MEMBER "## Notes
old
<!-- idd:comment type=note date=2026-01-01 -->"
printf '_更正於 後來又改了一次，這是正文_\n' >"$WORK/fix-prose.md"
start a5z comment:289 --correct --scope whole-comment --body-file "$WORK/fix-prose.md" --note "new"
h a5zp prepare --run "$RUN" --target comment:289
refute_output_grep "a whole-comment replacement of look-alike prose is not empty" "REASON=empty" "$WORK/a5zp.out"
h a5zf finish --run "$RUN"

echo "A5r8b. the same section corrected twice"
mkrec comment-288.json kiki830621 MEMBER "$SECTION_BODY"
printf 'first fix\n' >"$WORK/fix-first.md"
start a5t comment:288 --correct --section "## Notes" --body-file "$WORK/fix-first.md" --note "one"
h a5tp prepare --run "$RUN" --target comment:288
h a5ta apply --run "$RUN" --target comment:288 --scrub-attested warn --state "$(val STATE "$WORK/a5tp.out")"
h a5tf finish --run "$RUN"
FIRST="$(body_of comment-288.json)"
FIRST_ID="$(printf '%s\n' "$FIRST" | sed -n 's/.*backup-id="\([^"]*\)".*/\1/p' | head -1)"
SEC="$(printf '%s\n' "$FIRST" | awk '/^## Notes/{f=1;next} f&&/^## /{exit} f')"
printf 'second fix\n\n%s\n' "$SEC" | grep -v '^first fix$' >"$WORK/fix-second.md"
start a5u comment:288 --correct --section "## Notes" --body-file "$WORK/fix-second.md" --note "two"
h a5up prepare --run "$RUN" --target comment:288
h a5ua apply --run "$RUN" --target comment:288 --scrub-attested warn --state "$(val STATE "$WORK/a5up.out")"
h a5uf finish --run "$RUN"
N288="$(body_of comment-288.json)"
assert_eq "one visible line after two corrections" "1" "$(printf '%s\n' "$N288" | grep -cE '^_(更正於|Corrected) ')"
assert_grep "the new visible line is the one kept" "_Corrected ${TODAY}: two_" "$N288"
# count_backup_id <body> <id> → the number of lines whose backup-id is exactly <id>. The closing quote is part of
# the match: a second correction of the same target in the same second gets "<id>-2", which contains <id>, and
# counting lines that merely contain <id> then gave 2 (#534; it failed in CI whenever both landed in one second).
count_backup_id() { printf '%s\n' "$1" | grep -cF -- "backup-id=\"$2\""; }
assert_eq "the first backup id stays once" "1" "$(count_backup_id "$N288" "$FIRST_ID")"
# The same count on two markers whose ids differ only by the sequence number, which is what two corrections in
# one second leave behind. This does not depend on when the two corrections above ran.
SAME_SEC_ID="comment-288-20261113T020301Z"
SAME_SEC_BODY="right text
<!-- idd:edit mode=\"correct\" backup-id=\"$SAME_SEC_ID\" date=\"2026-11-13\" -->
<!-- idd:edit mode=\"correct\" backup-id=\"$SAME_SEC_ID-2\" date=\"2026-11-13\" -->"
assert_eq "two ids from the same second: the first is counted once (#534)" "1" "$(count_backup_id "$SAME_SEC_BODY" "$SAME_SEC_ID")"
assert_eq "two ids from the same second: the second is counted once (#534)" "1" "$(count_backup_id "$SAME_SEC_BODY" "$SAME_SEC_ID-2")"
assert_eq "the old count, lines that contain the id, gave 2 for that body (#534)" "2" "$(printf '%s\n' "$SAME_SEC_BODY" | grep -c "$SAME_SEC_ID")"
assert_eq "two correct markers: the carried one and the new one" "2" "$(printf '%s\n' "$N288" | grep -c 'idd:edit mode="correct"')"

echo "A5r9. round 9: the edges of the trailing group"
mkrec comment-287.json kiki830621 MEMBER "$SECTION_BODY"
printf 'right text\r\r_更正於 2026-01-01：old claim_\r' >"$WORK/fix-cr.md"
start a5v2 comment:287 --correct --section "## Notes" --body-file "$WORK/fix-cr.md" --note "new"
h a5v2p prepare --run "$RUN" --target comment:287
h a5v2a apply --run "$RUN" --target comment:287 --scrub-attested warn --state "$(val STATE "$WORK/a5v2p.out")"
h a5v2f finish --run "$RUN"
refute_grep "an earlier line after a lone CR is replaced" "old claim" "$(body_of comment-287.json)"
mkrec comment-286.json kiki830621 MEMBER "$SECTION_BODY"
printf 'right text\n\n<!-- idd:edit mode="correct" backup-id="old" --> keep this <!-- note -->\n\n    _更正於 2026-01-01：indented example_\n' >"$WORK/fix-edge.md"
start a5w2 comment:286 --correct --section "## Notes" --body-file "$WORK/fix-edge.md" --note "new"
h a5w2p prepare --run "$RUN" --target comment:286
h a5w2a apply --run "$RUN" --target comment:286 --scrub-attested warn --state "$(val STATE "$WORK/a5w2p.out")"
h a5w2f finish --run "$RUN"
N286="$(body_of comment-286.json)"
assert_grep "text on a marker line is kept" "keep this" "$N286"
assert_grep "an indented example is kept" "indented example" "$N286"

echo "A5r4. an earlier line and marker copied from the section"
mkrec comment-296.json kiki830621 MEMBER "$SECTION_BODY"
printf 'right text\n\n_更正於 2026-01-01：old claim_\n<!-- idd:edit mode="correct" backup-id="comment-296-20260101T000000Z" date="2026-01-01" -->\n' >"$WORK/fix-copy.md"
start a5k comment:296 --correct --section "## Notes" --body-file "$WORK/fix-copy.md" --note "new claim"
h a5kp prepare --run "$RUN" --target comment:296
h a5ka apply --run "$RUN" --target comment:296 --scrub-attested warn --state "$(val STATE "$WORK/a5kp.out")"
h a5kf finish --run "$RUN"
N296="$(body_of comment-296.json)"
refute_grep "a copied earlier line is dropped" "old claim" "$N296"
refute_grep "a copied earlier marker is dropped" "20260101T000000Z" "$N296"
printf '_更正於 2026-01-01：old_\n<!-- idd:edit mode="correct" backup-id="comment-296-20260101T000000Z" date="2026-01-01" -->\n' >"$WORK/only-old.md"
h a5k2 run-start --default-repo o/r -- comment:296 --correct --section "## Notes" --body-file "$WORK/only-old.md"
assert_exit "a replacement of an old line and marker only is refused" 2 "$RC"

echo "A5. declined, mixed batch, never applied"
mkrec comment-205.json kiki830621 MEMBER "a"
mkrec comment-206.json collaborator MEMBER "b"
start a5 comment:205 comment:206 --append --body-file "$WORK/fix.md" --reason r
assert_eq "both targets are listed" "comment:205 comment:206" "$(vals TARGET "$WORK/a5.out" | tr '\n' ' ' | sed 's/ $//')"
h a5p prepare --run "$RUN" --target comment:205
h a5p2 prepare --run "$RUN" --target comment:206
h a5d discard --run "$RUN" --target comment:205
h a5f finish --run "$RUN"
assert_exit "refused beats declined (exit 4)" 4 "$RC"
assert_output_grep "the decline is reported" "DECLINED comment:205" "$WORK/a5f.out"
assert_eq "the declined comment is unchanged" "a" "$(body_of comment-205.json)"
mkrec comment-207.json kiki830621 MEMBER "c"
start a5b comment:207 --append --body-file "$WORK/fix.md" --reason r
h a5bp prepare --run "$RUN" --target comment:207
h a5bd discard --run "$RUN" --target comment:207
h a5bf finish --run "$RUN"
assert_exit "a run whose only target was declined exits 9" 9 "$RC"
mkrec comment-208.json kiki830621 MEMBER "d"
start a5c comment:208 --append --body-file "$WORK/fix.md" --reason r
h a5cp prepare --run "$RUN" --target comment:208
h a5cf finish --run "$RUN"
assert_exit "a prepared target never confirmed counts as declined: exit 9, not 4 (round 13)" 9 "$RC"
assert_output_grep "and is reported as not applied" "DECLINED comment:208" "$WORK/a5cf.out"

echo "A6. failed and unverified writes, egress, the attested tier"
mkrec comment-209.json kiki830621 MEMBER "e"
start a6 comment:209 --append --body-file "$WORK/fix.md" --reason r
h a6p prepare --run "$RUN" --target comment:209
h a6x apply --run "$RUN" --target comment:209 --scrub-attested light
assert_exit "a tier looser than the run's is a usage error" 2 "$RC"
: >"$FAKE_GH_STORE/fail-patch"
h a6a apply --run "$RUN" --target comment:209 --scrub-attested "$SCRUB"
rm -f "$FAKE_GH_STORE/fail-patch"
assert_eq "gh failing the write, target unchanged → write-failed" "write-failed" "$(val RESULT "$WORK/a6a.out")"
h a6f finish --run "$RUN"
assert_exit "a failed write exits 4" 4 "$RC"
mkrec comment-210.json kiki830621 MEMBER "f"
start a6b comment:210 --append --body-file "$WORK/fix.md" --reason r
h a6bp prepare --run "$RUN" --target comment:210
: >"$FAKE_GH_STORE/fail-after-patch"
h a6ba apply --run "$RUN" --target comment:210 --scrub-attested "$SCRUB"
rm -f "$FAKE_GH_STORE/fail-after-patch"
assert_eq "a write that landed before gh erred → unverified" "unverified" "$(val RESULT "$WORK/a6ba.out")"
h a6bf finish --run "$RUN"
assert_exit "an unverified write exits 7" 7 "$RC"
mkrec comment-211.json kiki830621 MEMBER "g"
printf 'cc @newperson\n' >"$WORK/fix-mention.md"
start a6c comment:211 --append --body-file "$WORK/fix-mention.md" --reason r
h a6cp prepare --run "$RUN" --target comment:211
assert_eq "a mention the edit adds is refused before the preview" "egress" "$(val REASON "$WORK/a6cp.out")"
h a6cf finish --run "$RUN"

echo "A6b. apply checks again what prepare checked"
mkrec comment-216.json kiki830621 MEMBER "before"
start a6d comment:216 --append --body-file "$WORK/fix.md" --reason r
h a6dp prepare --run "$RUN" --target comment:216
mkrec comment-216.json kiki830621 MEMBER "someone edited it after the preview"
h a6da apply --run "$RUN" --target comment:216 --scrub-attested "$SCRUB"
assert_eq "a comment changed after the preview is not overwritten" "changed-since-preview" "$(val REASON "$WORK/a6da.out")"
assert_eq "the newer text survives" "someone edited it after the preview" "$(body_of comment-216.json)"
h a6df finish --run "$RUN"
mkrec comment-217.json kiki830621 MEMBER "mine"
start a6e comment:217 --replace --scope whole-comment --body-file "$WORK/fix.md" --reason r
h a6ep prepare --run "$RUN" --target comment:217
printf 'someone-else' >"$FAKE_GH_STORE/user"
h a6ea apply --run "$RUN" --target comment:217 --scrub-attested "$SCRUB"
printf 'kiki830621' >"$FAKE_GH_STORE/user"
assert_eq "apply runs the author gate again" "R5" "$(val REASON "$WORK/a6ea.out")"
assert_eq "the comment is unchanged" "mine" "$(body_of comment-217.json)"
h a6ef finish --run "$RUN"

echo "A7. --correct through the run"
mkrec comment-212.json kiki830621 MEMBER "$SECTION_BODY"
start a7 comment:212 --correct --section "## Notes" --body-file "$WORK/fix.md" --reason r
h a7p prepare --run "$RUN" --target comment:212
assert_exit "correct prepare succeeds" 0 "$RC"
require "it prints STATE=" test -n "$(val STATE "$WORK/a7p.out")"
assert_output_grep "its diff shows the removed line" "-wrong text" "$(val DIFF "$WORK/a7p.out")"
h a7a apply --run "$RUN" --target comment:212 --scrub-attested "$SCRUB" --state "$(val STATE "$WORK/a7p.out")"
assert_eq "correct apply is edited" "edited" "$(val RESULT "$WORK/a7a.out")"
h a7f finish --run "$RUN"
assert_exit "a corrected run exits 0" 0 "$RC"
mkrec comment-213.json kiki830621 MEMBER "$SECTION_BODY"
start a7d comment:213 --correct --section "## Notes" --body-file "$WORK/fix.md" --reason r
h a7dp prepare --run "$RUN" --target comment:213
A7W="$(val WORK "$WORK/a7dp.out")"
h a7dd discard --run "$RUN" --target comment:213
refute "a declined correction removes its working copy" test -d "$A7W"
h a7df finish --run "$RUN"
assert_exit "a declined correction exits 9" 9 "$RC"
mkrec comment-214.json repo-owner OWNER "$SECTION_BODY"
start a7r comment:214 --correct --section "## Notes" --body-file "$WORK/fix.md" --reason r
h a7rp prepare --run "$RUN" --target comment:214
h a7rf finish --run "$RUN"
assert_exit "a refused correction exits 4" 4 "$RC"
mkrec comment-215.json kiki830621 MEMBER "$SECTION_BODY"
start a7n comment:215 --correct --section "## Notes" --body-file "$WORK/fix.md" --reason r
h a7np prepare --run "$RUN" --target comment:215
A7NW="$(val WORK "$WORK/a7np.out")"
h a7nf finish --run "$RUN"
assert_exit "a correction never applied counts as declined: exit 9 (round 13)" 9 "$RC"
refute "finish removes its working copy (it holds the wrong text)" test -d "$A7NW"
assert_eq "no run directory is left" "0" "$(count_runs)"

echo "A8. round 10 (verify #351 round 8)"
# a 0755 backup directory left by 3.4.0 is tightened, not refused
BK="$(cd "$TMPDIR" && pwd -P)/idd-edit-backup"
chmod 755 "$BK"
mkrec comment-230.json kiki830621 MEMBER "x"
start a8a comment:230 --append --body-file "$WORK/fix.md" --reason r
h a8ap prepare --run "$RUN" --target comment:230
assert_exit "an upgraded 0755 backup directory still takes the backup" 0 "$RC"
assert_eq "and is now private" "700" "$(python3 -c 'import os,sys; print(format(os.stat(sys.argv[1]).st_mode & 0o777, "o"))' "$BK")"
# a stricter tier than the run's is accepted; the write goes out at that tier
h a8aa apply --run "$RUN" --target comment:230 --scrub-attested enforce
assert_eq "a stricter attested tier is accepted" "edited" "$(val RESULT "$WORK/a8aa.out")"
h a8af finish --run "$RUN"
# a mistyped STATE can be retried
mkrec comment-231.json kiki830621 MEMBER "$SECTION_BODY"
start a8b comment:231 --correct --section "## Notes" --body-file "$WORK/fix.md" --reason r
h a8bp prepare --run "$RUN" --target comment:231
h a8bx apply --run "$RUN" --target comment:231 --scrub-attested "$SCRUB" --state "0000000000000000000000000000000000000000000000000000000000000000"
assert_exit "a wrong STATE is a usage error" 2 "$RC"
h a8ba apply --run "$RUN" --target comment:231 --scrub-attested "$SCRUB" --state "$(val STATE "$WORK/a8bp.out")"
assert_eq "and the right one still applies" "edited" "$(val RESULT "$WORK/a8ba.out")"
h a8bf finish --run "$RUN"
# #378: a later edit deletes backups older than 7 days, and nothing else in the directory
# spec-example: in-place-correction / which backups the next edit deletes
OLD8=$(python3 -c 'import time; print(int(time.time()) - 8*86400)'); OLD6=$(python3 -c 'import time; print(int(time.time()) - 6*86400)')
for f in "comment-9-$OLD8.md" "issue-9-body-$OLD8.md" "comment-9-$OLD8-2.md" "comment-9-$OLD6.md" "notes-$OLD8.md" "comment-9-$OLD8.txt"; do echo old > "$BK/$f"; done
ln -s "$WORK/fix.md" "$BK/comment-10-$OLD8.md"
mkrec comment-232.json kiki830621 MEMBER "x"
start a8p comment:232 --append --body-file "$WORK/fix.md" --reason r   # the run's start deletes them, whatever its mode
h a8pp prepare --run "$RUN" --target comment:232
assert_exit "#378: the edit goes on" 0 "$RC"
for f in "comment-9-$OLD8.md" "issue-9-body-$OLD8.md" "comment-9-$OLD8-2.md"; do assert_file_absent "#378: $f (8 days) is deleted" "$BK/$f"; done
for f in "comment-9-$OLD6.md" "notes-$OLD8.md" "comment-9-$OLD8.txt" "comment-10-$OLD8.md"; do assert_file_exists "#378: $f is kept" "$BK/$f"; done
require "#378: this edit's own backup is there" test -s "$(val BACKUP "$WORK/a8pp.out")"
h a8pd discard --run "$RUN" --target comment:232
h a8pf finish --run "$RUN"
# a mode is required; a target named twice is edited once; --last on no comments
h a8c run-start --default-repo o/r -- comment:230 --scope whole-comment --body-file "$WORK/fix.md"
assert_exit "no mode is a usage error, not a silent --replace" 2 "$RC"
start a8d comment:230 comment:230 --append --body-file "$WORK/fix.md" --reason r
assert_eq "a target named twice is listed once" "1" "$(vals TARGET "$WORK/a8d.out" | wc -l | tr -d ' ')"
h a8df finish --run "$RUN"
: >"$FAKE_GH_STORE/issue-11-comment-ids"
h a8e run-start --default-repo o/r -- '#11' --last --append --body-file "$WORK/fix.md" --reason r
assert_exit "--last on an issue with no comments is exit 2" 2 "$RC"
assert_output_grep "and says so" "has no comments" "$WORK/a8e.err"
# a --correct body that is only the target heading is refused at run-start
printf '## Notes\n' >"$WORK/only-heading.md"
h a8f run-start --default-repo o/r -- comment:231 --correct --section "## Notes" --body-file "$WORK/only-heading.md" --reason r
assert_exit "a heading-only --correct body is exit 2 at run-start" 2 "$RC"
# someone else's issue body: the refusal points to --type correction
python3 - "$FAKE_GH_STORE/issue-12.json" <<'PY'
import json, sys
json.dump({"body": "## Expected\nwrong", "user": {"login": "reporter"}, "author_association": "NONE",
           "html_url": "https://github.com/o/r/issues/12"}, open(sys.argv[1], "w"))
PY
start a8g issue:12 --correct --section "## Expected" --body-file "$WORK/fix.md" --reason r
h a8gp prepare --run "$RUN" --target issue:12
assert_output_grep "an issue body's refusal names --type correction" "--type correction" "$WORK/a8gp.err"
h a8gf finish --run "$RUN"

echo "A9. round 11 (verify #351 round 9)"
# mkrec_in <file> <login> <issue number> <body> — a comment that belongs to an issue
mkrec_in() {
  python3 - "$FAKE_GH_STORE/$1" "$2" "$3" "$4" <<'PY'
import json, sys
path, login, issue, body = sys.argv[1:]
json.dump({"body": body, "user": {"login": login}, "author_association": "MEMBER",
           "html_url": "https://github.com/o/r/issues/1", "issue_url": f"https://api.github.com/repos/o/r/issues/{issue}"},
          open(path, "w"))
PY
}
# a --correct written at the stricter tier the review attested
mkrec comment-240.json kiki830621 MEMBER "$SECTION_BODY"
start a9a comment:240 --correct --section "## Notes" --body-file "$WORK/fix.md" --reason r
h a9ap prepare --run "$RUN" --target comment:240
h a9aa apply --run "$RUN" --target comment:240 --scrub-attested enforce --state "$(val STATE "$WORK/a9ap.out")"
assert_eq "--correct writes at the stricter attested tier" "enforce" "$(val SCRUB "$WORK/a9aa.out")"
h a9af finish --run "$RUN"
# a target the run did not list is not prepared
mkrec comment-241.json kiki830621 MEMBER "listed"
mkrec comment-242.json kiki830621 MEMBER "not listed"
start a9b comment:241 --append --body-file "$WORK/fix.md" --reason r
h a9bp prepare --run "$RUN" --target comment:242
assert_exit "a target outside the run is a usage error" 2 "$RC"
h a9bf finish --run "$RUN"
# PICKs are settled one by one: the comment must belong to that issue
mkrec_in comment-243.json kiki830621 20 "from twenty"
mkrec_in comment-244.json kiki830621 21 "from twenty-one"
start a9c '#20' '#21' '#20' --append --body-file "$WORK/fix.md" --reason r
assert_eq "a PICK named twice is listed once" "2" "$(vals PICK "$WORK/a9c.out" | wc -l | tr -d ' ')"
h a9cw prepare --run "$RUN" --target comment:244 --pick 20
assert_eq "a comment from another issue does not resolve the PICK" "not-in-pick" "$(val REASON "$WORK/a9cw.out")"
h a9cp prepare --run "$RUN" --target comment:244 --pick 21
h a9ca apply --run "$RUN" --target comment:244 --scrub-attested "$SCRUB"
h a9cf finish --run "$RUN"
assert_exit "one PICK left unresolved exits 4" 4 "$RC"
assert_output_grep "the report names #20, the one that was refused" "REFUSED(not-in-pick) #20" "$WORK/a9cf.out"
refute_output_grep "and not #21, which was edited" "not-picked) #21" "$WORK/a9cf.out"
# a PICK that resolves to a target already in the run is settled, not refused
mkrec_in comment-245.json kiki830621 22 "both"
start a9d comment:245 '#22' --append --body-file "$WORK/fix.md" --reason r
h a9dp prepare --run "$RUN" --target comment:245
h a9da apply --run "$RUN" --target comment:245 --scrub-attested "$SCRUB"
h a9dk prepare --run "$RUN" --target comment:245 --pick 22
assert_exit "a PICK naming a target already in the run is accepted" 0 "$RC"
h a9df finish --run "$RUN"
assert_exit "and the run exits 0" 0 "$RC"
# a --correct run moves between temp dirs (sandboxed and unsandboxed calls)
mkrec comment-246.json kiki830621 MEMBER "$SECTION_BODY"
OTHER_TMP="$(git_fixture_mktemp /var/tmp/idd-er-other-XXXXXX)" || exit 1
start a9e comment:246 --correct --section "## Notes" --body-file "$WORK/fix.md" --reason r
(cd "$REPO" && TMPDIR="$OTHER_TMP" python3 "$HELPER" prepare --run "$RUN" --target comment:246) >"$WORK/a9ep.out" 2>"$WORK/a9ep.err"
assert_exit "prepare under another TMPDIR accepts the run's own body" 0 "$?"
(cd "$REPO" && TMPDIR="$OTHER_TMP" python3 "$HELPER" apply --run "$RUN" --target comment:246 --scrub-attested "$SCRUB" --state "$(val STATE "$WORK/a9ep.out")") >"$WORK/a9ea.out" 2>"$WORK/a9ea.err"
assert_eq "and apply there writes it" "edited" "$(val RESULT "$WORK/a9ea.out")"
h a9ef finish --run "$RUN"
rm -rf "$OTHER_TMP"
# a run directory whose run.json run-start could not have written is refused
EVIL="$WORK/elsewhere/idd-run-evil"; mkdir -p "$EVIL"; chmod 700 "$EVIL"
printf '{"mode": "--append", "override": "true", "reason": "", "scrub": "light", "repo": "o/r", "targets": ["comment:241"], "picks": []}' >"$EVIL/run.json"
ln -s /etc/hosts "$EVIL/body.md"
h a9f prepare --run "$EVIL" --target comment:241
assert_exit "a run.json with an override and no reason is not a run" 2 "$RC"
printf '{"mode": "--append", "override": "false", "reason": "r", "scrub": "warn", "repo": "o/r", "targets": ["comment:241"], "picks": []}' >"$EVIL/run.json"
h a9f2 prepare --run "$EVIL" --target comment:241
assert_exit "a symlinked body.md is not a run's body" 2 "$RC"
# the diff marks a last line without a newline
mkrec comment-247.json kiki830621 MEMBER "no newline at the end"
start a9g comment:247 --append --body-file "$WORK/fix.md" --reason r
h a9gp prepare --run "$RUN" --target comment:247
assert_output_grep "the diff says the old text had no final newline" '\ No newline at end of file' "$(val DIFF "$WORK/a9gp.out")"
refute_output_grep "and does not glue two lines together" "-no newline at the end+" "$(val DIFF "$WORK/a9gp.out")"
h a9gf finish --run "$RUN"
# $HOME//x is still under the home directory
mkdir -p "$WORK/home2"; printf 'from home\n' >"$WORK/home2/h.md"
mkrec comment-248.json kiki830621 MEMBER "h"
(cd "$REPO" && HOME="$WORK/home2" python3 "$HELPER" run-start --default-repo o/r -- comment:248 --append --body-file '$HOME//h.md' --reason r) >"$WORK/a9h.out" 2>"$WORK/a9h.err"
assert_exit "\$HOME//file is read from the home directory" 0 "$?"
h a9hf finish --run "$(val RUN "$WORK/a9h.out")"
# gh's own token store is a credential path
mkdir -p "$WORK/home3/.config/gh"; printf 'oauth_token: x\n' >"$WORK/home3/.config/gh/hosts.yml"
(HOME="$WORK/home3" python3 "$HELPER" run-start --default-repo o/r -- comment:248 --append --body-file "$WORK/home3/.config/gh/hosts.yml" --reason r) >"$WORK/a9t.out" 2>"$WORK/a9t.err"
assert_exit "gh's hosts.yml is refused as a body file" 5 "$?"
# a bot-opened issue body: the refusal names --type correction
python3 - "$FAKE_GH_STORE/issue-25.json" <<'PY'
import json, sys
json.dump({"body": "## Expected\nwrong", "user": {"login": "renovate[bot]"}, "author_association": "NONE",
           "html_url": "https://github.com/o/r/issues/25"}, open(sys.argv[1], "w"))
PY
start a9i issue:25 --correct --section "## Expected" --body-file "$WORK/fix.md" --reason r
h a9ip prepare --run "$RUN" --target issue:25
assert_output_grep "a bot's issue body points to --type correction" "--type correction" "$WORK/a9ip.err"
h a9if finish --run "$RUN"

echo "A10. round 12 (verify #351 round 10)"
# a run idle for days is not swept by its own prepare (the sweep keeps the live run)
mkrec comment-250.json kiki830621 MEMBER "$SECTION_BODY"
mkrec comment-251.json kiki830621 MEMBER "$SECTION_BODY"
# spectra-scenario: in-place-correction / A run idle for a day
start a10a comment:250 comment:251 --correct --section "## Notes" --body-file "$WORK/fix.md"
h a10ap prepare --run "$RUN" --target comment:250
h a10ad discard --run "$RUN" --target comment:250
python3 -c 'import os, sys, time; t = time.time() - 2 * 86400; os.utime(sys.argv[1], (t, t))' "$RUN"
h a10aq prepare --run "$RUN" --target comment:251
assert_exit "a run idle for two days is prepared again, not swept" 0 "$RC"
require "the run directory is still there" test -d "$RUN"
h a10ar discard --run "$RUN" --target comment:251
h a10af finish --run "$RUN"
assert_exit "and finish still reads it (both declined → 9)" 9 "$RC"
assert_output_grep "... and reports the first target" "DECLINED comment:250" "$WORK/a10af.out"
assert_output_grep "... and the second" "DECLINED comment:251" "$WORK/a10af.out"
# --scope is checked at start in every mode
h a10b run-start --default-repo o/r -- comment:100 --append --scope bogus --body-file "$WORK/fix.md" --reason r
assert_exit "--append with a --scope other than whole-comment is refused at start (exit 3)" 3 "$RC"
h a10b2 run-start --default-repo o/r -- comment:100 --prepend-note --scope section --reason r
assert_exit "--prepend-note too" 3 "$RC"
# a reply comment quoting user-pasted points, in a private repo (light): the
# #272 floor raises the check and the write to warn instead of refusing them
printf '{"viewerPermission": "WRITE", "isPrivate": true}' >"$FAKE_GH_STORE/repo.json"
REPLY_BODY='## Reply
**Point 1**: a quoted point
done in abc123
<!-- idd:comment type=reply date=2026-10-01 points-from=user-pasted calibrated=no -->'
mkrec comment-252.json kiki830621 MEMBER "$REPLY_BODY"
start a10c comment:252 --append --body-file "$WORK/fix.md" --reason r
assert_eq "the run's tier is light" "light" "$SCRUB"
h a10cp prepare --run "$RUN" --target comment:252
assert_exit "--append on a user-pasted reply is prepared at the floor" 0 "$RC"
assert_eq "prepare says the #272 floor applies, and prints no SCRUB= to copy (round 14)" "272 " "$(val FLOOR "$WORK/a10cp.out") $(val SCRUB "$WORK/a10cp.out")"
h a10cl apply --run "$RUN" --target comment:252 --scrub-attested "$SCRUB"
assert_exit "apply at light is refused until the agent attests warn (round 13)" 2 "$RC"
refute_output_grep "nothing was written" "right text" <(body_of comment-252.json)
h a10ca apply --run "$RUN" --target comment:252 --scrub-attested warn
assert_eq "and written at warn once attested" "edited warn" "$(val RESULT "$WORK/a10ca.out") $(val SCRUB "$WORK/a10ca.out")"
h a10cf finish --run "$RUN"
mkrec comment-253.json kiki830621 MEMBER "$REPLY_BODY"
printf '## Reply\n**Point 1**: a quoted point\nnot done yet\n' >"$WORK/reply-fix.md"
start a10c2 comment:253 --correct --scope whole-comment --body-file "$WORK/reply-fix.md"
h a10c2p prepare --run "$RUN" --target comment:253
assert_exit "--correct on a user-pasted reply is prepared at the floor" 0 "$RC"
h a10c2l apply --run "$RUN" --target comment:253 --scrub-attested "$SCRUB" --state "$(val STATE "$WORK/a10c2p.out")"
assert_exit "--correct at light is refused too (round 13)" 2 "$RC"
h a10c2a apply --run "$RUN" --target comment:253 --scrub-attested warn --state "$(val STATE "$WORK/a10c2p.out")"
assert_eq "and written at warn" "edited warn" "$(val RESULT "$WORK/a10c2a.out") $(val SCRUB "$WORK/a10c2a.out")"
h a10c2f finish --run "$RUN"
printf '{"viewerPermission": "ADMIN", "isPrivate": false}' >"$FAKE_GH_STORE/repo.json"
# a PICK whose comment cannot be read stays open: fetch-failed, retry allowed
mkrec_in comment-254.json kiki830621 23 "x"
start a10d '#23' --append --body-file "$WORK/fix.md" --reason r
h a10dw prepare --run "$RUN" --target comment:299 --pick 23
assert_eq "an unreadable comment is fetch-failed, not not-in-pick" "fetch-failed" "$(val REASON "$WORK/a10dw.out")"
h a10dp prepare --run "$RUN" --target comment:254 --pick 23
assert_exit "the PICK is still open for a retry" 0 "$RC"
h a10da apply --run "$RUN" --target comment:254 --scrub-attested "$SCRUB"
h a10df finish --run "$RUN"
assert_exit "and the run exits 0" 0 "$RC"
# issue numbers are numbers: #007 is #7
start a10e '#007' '#7' --append --body-file "$WORK/fix.md" --reason r
assert_eq "#007 and #7 are one PICK, #7" "#7" "$(vals PICK "$WORK/a10e.out" | tr '\n' ' ' | sed 's/ $//')"
h a10ef finish --run "$RUN"
# the diff marks only the true last line, not a line broken at \x0c
python3 - "$FAKE_GH_STORE/comment-255.json" <<'PY'
import json, sys
json.dump({"body": "line one\x0cstill one\nlast", "user": {"login": "kiki830621"}, "author_association": "MEMBER",
           "html_url": "https://github.com/o/r/issues/1"}, open(sys.argv[1], "w"))
PY
start a10f comment:255 --append --body-file "$WORK/fix.md" --reason r
h a10fp prepare --run "$RUN" --target comment:255
assert_eq "one no-newline mark, for the last line" "1" "$(grep -c '^\\ No newline at end of file$' "$(val DIFF "$WORK/a10fp.out")")"
h a10ff finish --run "$RUN"
# the --correct marker's date is the local date, like the other modes'
mkrec comment-256.json kiki830621 MEMBER "$SECTION_BODY"
export TZ=Etc/GMT-14
start a10g comment:256 --correct --section "## Notes" --body-file "$WORK/fix.md"
h a10gp prepare --run "$RUN" --target comment:256
h a10ga apply --run "$RUN" --target comment:256 --scrub-attested "$SCRUB" --state "$(val STATE "$WORK/a10gp.out")"
assert_output_grep "the marker's date is the local date" "date=\"$(date +%Y-%m-%d)\"" <(body_of comment-256.json)
h a10gf finish --run "$RUN"
unset TZ
# credential paths: case variants (APFS is case-insensitive) and gh's other
# config locations (GH_CONFIG_DIR, then XDG_CONFIG_HOME/gh) are refused too
H4="$WORK/home4"; mkdir -p "$H4/.ssh" "$H4/.config/gh" "$H4/xdg/gh" "$H4/ghc"
for f in .ssh/id .config/gh/hosts.yml xdg/gh/hosts.yml ghc/hosts.yml; do printf 'secret\n' >"$H4/$f"; done
for f in .SSH/id .CONFIG/gh/hosts.yml .config/GH/hosts.yml xdg/gh/hosts.yml ghc/hosts.yml; do
  (HOME="$H4" XDG_CONFIG_HOME="$H4/xdg" GH_CONFIG_DIR="$H4/ghc" python3 "$HELPER" run-start --default-repo o/r -- comment:100 --append --body-file "$H4/$f" --reason r) >"$WORK/a10h.out" 2>"$WORK/a10h.err"
  assert_output_grep "$f is refused as a credential path" "refuses credential path" "$WORK/a10h.err"
done

echo "A11. round 13 (verify #351 round 11)"
# a PICK whose body read fails after its issue was read still stays open
mkrec_in comment-260.json kiki830621 24 "x"
start a11a '#24' --append --body-file "$WORK/fix.md" --reason r
: >"$FAKE_GH_STORE/fail-body-read"
h a11aw prepare --run "$RUN" --target comment:260 --pick 24
rm -f "$FAKE_GH_STORE/fail-body-read"
assert_eq "a failed body read is fetch-failed" "fetch-failed" "$(val REASON "$WORK/a11aw.out")"
h a11ap prepare --run "$RUN" --target comment:260 --pick 24
assert_exit "and the PICK can still be retried" 0 "$RC"
h a11ad discard --run "$RUN" --target comment:260
h a11af finish --run "$RUN"
# issue numbers are ASCII digits: no traceback, no other scripts' digits
start a11b '#24' --append --body-file "$WORK/fix.md" --reason r
h a11bp prepare --run "$RUN" --target comment:260 --pick '²'
assert_exit "a superscript digit is a usage error, not a traceback" 2 "$RC"
h a11bf finish --run "$RUN"
h a11c run-start --default-repo o/r -- '#١٢' --append --body-file "$WORK/fix.md" --reason r
assert_exit "Arabic-Indic digits are not an issue number" 2 "$RC"
# the credential gate does not depend on HOME: the account's home counts too
PWHOME="$(python3 -c 'import os,pwd;print(pwd.getpwuid(os.getuid()).pw_dir)')"
for f in .ssh/idd-test-none .config/gh/idd-test-none; do
  (HOME="$WORK/not-home" python3 "$HELPER" run-start --default-repo o/r -- comment:100 --append --body-file "$PWHOME/$f" --reason r) >"$WORK/a11d.out" 2>"$WORK/a11d.err"
  assert_output_grep "with HOME elsewhere, the account's $f is still refused" "refuses credential path" "$WORK/a11d.err"
done
# a hosts.yml that is itself a symlink is refused by the path it was named by
H5="$WORK/home5"; mkdir -p "$H5/ghc"; printf 'x\n' >"$WORK/elsewhere.yml"; ln -s "$WORK/elsewhere.yml" "$H5/ghc/hosts.yml"
(GH_CONFIG_DIR="$H5/ghc" python3 "$HELPER" run-start --default-repo o/r -- comment:100 --append --body-file "$H5/ghc/hosts.yml" --reason r) >"$WORK/a11e.out" 2>"$WORK/a11e.err"
assert_output_grep "a symlinked hosts.yml is refused" "refuses credential path" "$WORK/a11e.err"
# system paths are matched without regard to case, like the credential ones
h a11f run-start --default-repo o/r -- comment:100 --append --body-file /PRIVATE/ETC/hosts --reason r
assert_output_grep "/PRIVATE/ETC is a system path" "refuses sensitive system path" "$WORK/a11f.err"
# the diff breaks lines at a lone \r, as GitHub does
python3 - "$FAKE_GH_STORE/comment-261.json" <<'PY'
import json, sys
json.dump({"body": "x\ry\n", "user": {"login": "kiki830621"}, "author_association": "MEMBER",
           "html_url": "https://github.com/o/r/issues/1"}, open(sys.argv[1], "w"))
PY
start a11g comment:261 --append --body-file "$WORK/fix.md" --reason r
h a11gp prepare --run "$RUN" --target comment:261
assert_eq "a lone \\r ends a diff line, shown as a line end" "True" "$(python3 -c 'import sys;print(b" x\n y\n" in open(sys.argv[1],"rb").read())' "$(val DIFF "$WORK/a11gp.out")")"
h a11gd discard --run "$RUN" --target comment:261
h a11gf finish --run "$RUN"
# the sweep keeps the run's own --correct working copies too
mkrec comment-262.json kiki830621 MEMBER "$SECTION_BODY"
mkrec comment-263.json kiki830621 MEMBER "$SECTION_BODY"
start a11h comment:262 comment:263 --correct --section "## Notes" --body-file "$WORK/fix.md"
h a11hp prepare --run "$RUN" --target comment:262
touch -t 202610010000 "$(val WORK "$WORK/a11hp.out")"
h a11hq prepare --run "$RUN" --target comment:263
require "the first target's working copy survives the second prepare" test -d "$(val WORK "$WORK/a11hp.out")"
h a11hd discard --run "$RUN" --target comment:262
h a11he discard --run "$RUN" --target comment:263
h a11hf finish --run "$RUN"
# --reason under --correct is accepted but said not to be published
h a11i run-start --default-repo o/r -- comment:100 --correct --scope whole-comment --body-file "$WORK/fix.md" --reason r
assert_output_grep "run-start says --correct does not publish --reason" "does not publish --reason" "$WORK/a11i.err"
h a11if finish --run "$(val RUN "$WORK/a11i.out")"

echo "A12. round 14 (verify #351 round 12)"
# the #272 question is asked at every tier: FLOOR=272 at warn too
REPLY_BODY2='## Reply
**Point 1**: a quoted point
done
<!-- idd:comment type=reply date=2026-10-01 points-from=user-pasted calibrated=no -->'
mkrec comment-270.json kiki830621 MEMBER "$REPLY_BODY2"
start a12a comment:270 --append --body-file "$WORK/fix.md" --reason r
assert_eq "a public repo you own is warn" "warn" "$SCRUB"
h a12ap prepare --run "$RUN" --target comment:270
assert_eq "FLOOR=272 is printed at warn too" "272" "$(val FLOOR "$WORK/a12ap.out")"
h a12ad discard --run "$RUN" --target comment:270
h a12af finish --run "$RUN"
# a PICK whose author read fails stays open too
mkrec_in comment-271.json kiki830621 25 "x"
start a12b '#25' --append --body-file "$WORK/fix.md" --reason r
: >"$FAKE_GH_STORE/fail-author-read"
h a12bw prepare --run "$RUN" --target comment:271 --pick 25
rm -f "$FAKE_GH_STORE/fail-author-read"
assert_eq "a failed author read is author-unknown" "author-unknown" "$(val REASON "$WORK/a12bw.out")"
h a12bp prepare --run "$RUN" --target comment:271 --pick 25
assert_exit "and the PICK can still be retried" 0 "$RC"
h a12bd discard --run "$RUN" --target comment:271
h a12bf finish --run "$RUN"
# an over-long issue number is a usage error, not a traceback
h a12c run-start --default-repo o/r -- "#$(printf '1%.0s' $(seq 1 30))" --append --body-file "$WORK/fix.md" --reason r
assert_exit "a 30-digit issue number is refused (exit 2)" 2 "$RC"
start a12d '#25' --append --body-file "$WORK/fix.md" --reason r
h a12dp prepare --run "$RUN" --target comment:271 --pick "$(printf '2%.0s' $(seq 1 30))"
assert_exit "a 30-digit --pick is refused (exit 2)" 2 "$RC"
h a12df finish --run "$RUN"

echo "A13. round 16 (verify #351 round 14)"
# a --replace that drops the reply marker still asks the #272 question: the
# old body carries it (otherwise the replacement removes it without asking)
printf '{"viewerPermission": "WRITE", "isPrivate": true}' >"$FAKE_GH_STORE/repo.json"
mkrec comment-280.json kiki830621 MEMBER "$REPLY_BODY2"
printf 'a plain note, no marker\n' >"$WORK/plain.md"
start a13a comment:280 --replace --scope whole-comment --body-file "$WORK/plain.md" --reason r
h a13ap prepare --run "$RUN" --target comment:280
assert_eq "FLOOR=272 comes from the old body too" "272" "$(val FLOOR "$WORK/a13ap.out")"
h a13al apply --run "$RUN" --target comment:280 --scrub-attested "$SCRUB"
assert_exit "and apply at light is refused" 2 "$RC"
h a13ad discard --run "$RUN" --target comment:280
h a13af finish --run "$RUN"
printf '{"viewerPermission": "ADMIN", "isPrivate": false}' >"$FAKE_GH_STORE/repo.json"

echo "A14. <details> left open (#409)"
mkrec comment-290.json kiki830621 MEMBER "$SECTION_BODY"
printf 'right\n\n<details><summary>more</summary>\n\ninner\n' >"$WORK/det-open.md"
start a14a comment:290 --correct --section "## Notes" --body-file "$WORK/det-open.md"
h a14ap prepare --run "$RUN" --target comment:290
assert_eq "a correction that leaves <details> open above the next section is refused as unclosed-block" "unclosed-block" "$(val REASON "$WORK/a14ap.out")"
h a14af finish --run "$RUN"
assert_exit "and the run exits 4" 4 "$RC"
assert_eq "the comment is unchanged" "$SECTION_BODY" "$(body_of comment-290.json)"

echo "A15. an inline formatting tag left open (#441)"
mkrec comment-291.json kiki830621 MEMBER "$SECTION_BODY"
printf 'right <s>text\n' >"$WORK/s-open.md"
start a15a comment:291 --correct --section "## Notes" --body-file "$WORK/s-open.md"
h a15ap prepare --run "$RUN" --target comment:291
assert_eq "a correction that leaves <s> open is refused as unclosed-block" "unclosed-block" "$(val REASON "$WORK/a15ap.out")"
assert_output_grep "and prepare says which tag" "<s>" "$WORK/a15ap.err"
h a15af finish --run "$RUN"
assert_exit "and the run exits 4" 4 "$RC"

echo "A16. --append on an issue body (#347)"
# spec-example: append-vs-modify-discipline / --append on an issue body
# mkissue <n> <login> <assoc> <body>
mkissue() {
  python3 - "$FAKE_GH_STORE/issue-$1.json" "$2" "$3" "$4" "$1" <<'PYI'
import json, sys
path, login, assoc, body, n = sys.argv[1:]
json.dump({"body": body, "user": {"login": login}, "author_association": assoc,
           "html_url": f"https://github.com/o/r/issues/{n}"}, open(path, "w"))
PYI
}
issue_body() { python3 -c 'import json,sys;sys.stdout.write(json.load(open(sys.argv[1]))["body"])' "$FAKE_GH_STORE/issue-$1.json"; }
ISSUE_BODY='## Problem

> **Original text**:
> 「what was said」

It is slow.

### Clarity Surface(idd-clarify run 2026-12-01T00:00:00Z)

| Type | Source | Question for you | Status |
|---|---|---|---|
| ambiguity | "slow" | How slow? | surfaced |

---

## Current Status

**Phase**: diagnosed

### Key Decisions
- a decision'
printf 'Measured on the staging host: 40 s for 10k rows.\n' >"$WORK/addendum.md"
mkissue 60 kiki830621 MEMBER "$ISSUE_BODY"
start a16a issue:60 --append --body-file "$WORK/addendum.md" --reason "add the measurement"
assert_eq "run-start takes issue:<N> with --append" "issue:60" "$(val TARGET "$WORK/a16a.out")"
h a16ap prepare --run "$RUN" --target issue:60
assert_exit "prepare succeeds" 0 "$RC"
A16B="$(val BACKUP "$WORK/a16ap.out")"
assert_eq "the backup holds the old body exactly" "$ISSUE_BODY" "$(cat "$A16B")"
assert_grep "the backup is named after the issue body" "idd-edit-backup/issue-60-body-" "$A16B"
h a16aa apply --run "$RUN" --target issue:60 --scrub-attested "$SCRUB"
assert_exit "apply succeeds" 0 "$RC"
assert_eq "it reports edited" "edited" "$(val RESULT "$WORK/a16aa.out")"
h a16af finish --run "$RUN"
assert_exit "the run exits 0" 0 "$RC"
issue_body 60 >"$WORK/a16-after.md"
# where the text went: after the Clarity Surface table, under a heading of its own, above the --- of Current Status
python3 - "$WORK/a16-after.md" >"$WORK/a16-shape.out" <<'PYI'
import sys
lines = open(sys.argv[1], encoding="utf-8").read().split("\n")
at = {name: next((i for i, l in enumerate(lines) if l.startswith(start)), -1) for name, start in (
    ("clarity", "### Clarity Surface"), ("row", "| ambiguity"), ("edit", "## Edit "), ("reason", "**Edit "),
    ("text", "Measured on the staging host"), ("marker", '<!-- idd:edit mode="append"'), ("status", "## Current Status"))}
order = ["clarity", "row", "edit", "reason", "text", "marker", "status"]
print("order ok" if all(at[a] != -1 and at[a] < at[b] for a, b in zip(order, order[1:])) else f"order wrong: {at}")
print("rule kept" if lines[at["status"] - 2] == "---" and lines[at["marker"] + 2] == "---" else "rule moved")
print("one status" if sum(l == "## Current Status" for l in lines) == 1 else "status repeated")
PYI
assert_output_grep "the text sits below Clarity Surface, under its own heading, above Current Status" "order ok" "$WORK/a16-shape.out"
assert_output_grep "the --- above Current Status is still right above it, after the marker" "rule kept" "$WORK/a16-shape.out"
assert_output_grep "the marker says the target is the issue body" 'target="issue-body"' "$WORK/a16-after.md"
assert_output_grep "the reason line is the one comments get" "**: add the measurement" "$WORK/a16-after.md"
# everything that was there is still there, byte for byte, on both sides of the insertion
python3 - "$A16B" "$WORK/a16-after.md" >"$WORK/a16-kept.out" <<'PYI'
import sys
old, new = (open(p, encoding="utf-8").read() for p in sys.argv[1:])
cut = old.index("\n---\n\n## Current Status")
print("kept" if new.startswith(old[:cut + 1] + "## Edit ") and new.endswith(old[cut:]) else "changed")
PYI
assert_output_grep "the text above and the Current Status block below are unchanged" "kept" "$WORK/a16-kept.out"
# idd-update's splice still replaces Current Status and leaves the appended text alone
NEW_STATUS='---

## Current Status

**Phase**: implemented'
IDD_NEW_STATUS="$NEW_STATUS" python3 "$PLUGIN/scripts/lib/current_status_splice.py" <"$WORK/a16-after.md" >"$WORK/a16-spliced.md" 2>"$WORK/a16-splice.err"
assert_exit "idd-update's splice accepts the body" 0 "$?"
assert_output_grep "the appended text survives the Current Status rebuild" "Measured on the staging host" "$WORK/a16-spliced.md"
assert_output_grep "and the status was rebuilt" "**Phase**: implemented" "$WORK/a16-spliced.md"
refute_output_grep "the old status is gone" "**Phase**: diagnosed" "$WORK/a16-spliced.md"
# idd-clarify's block (its own awk) ends before the appended heading
awk '/^### Clarity Surface/{flag=1; print; next} flag && /^(#|##|###) /{flag=0} flag' "$WORK/a16-after.md" >"$WORK/a16-clarity.md"
refute_output_grep "the appended text is outside the Clarity Surface block" "Measured on the staging host" "$WORK/a16-clarity.md"
assert_output_grep "the block still holds its row" "| ambiguity" "$WORK/a16-clarity.md"
# a second append goes below the first
printf 'Second note.\n' >"$WORK/addendum2.md"
start a16b issue:60 --append --body-file "$WORK/addendum2.md" --reason "more"
h a16bp prepare --run "$RUN" --target issue:60
h a16ba apply --run "$RUN" --target issue:60 --scrub-attested "$SCRUB"
h a16bf finish --run "$RUN"
assert_exit "a second append exits 0" 0 "$RC"
assert_eq "the second text comes after the first and before Current Status" "Measured Second Current" \
  "$(issue_body 60 | grep -oE '^(Measured|Second|## Current)' | sed 's/## //' | tr '\n' ' ' | sed 's/ $//')"

# spec-example: append-vs-modify-discipline / no line of the body is dropped
# No line of the old body is dropped (review of PR #799): blank lines above Current Status, or at the end of a
# body without one, stay where they were. The old body is the new one with the section taken out.
# kept_whole <issue> <old body file> → "whole" when the new body is the old one with the section put in right
# above the `---` of Current Status (or at the end), every old byte on either side of it
kept_whole() {
  python3 - "$FAKE_GH_STORE/issue-$1.json" "$2" <<'PYI'
import json, sys
new = json.load(open(sys.argv[1], encoding="utf-8"))["body"]
old = open(sys.argv[2], encoding="utf-8", newline="").read()
cut = old.find("---\n\n## Current Status")
cut = len(old) if cut == -1 else cut
above, below = old[:cut], old[cut:]
ok = new.startswith(above + "## Edit ") and new.endswith(below) and len(new) > len(old)
print("whole" if ok else "lines lost: the new body starts %r" % new[:len(above) + 8])
PYI
}
printf '## Problem\nx\n\n\n\n---\n\n## Current Status\n\n**Phase**: diagnosed\n' >"$WORK/blank-above.md"
mkissue 66 kiki830621 MEMBER "$(cat "$WORK/blank-above.md"; printf x)"
python3 - "$FAKE_GH_STORE/issue-66.json" "$WORK/blank-above.md" <<'PYI'
import json, sys
d = json.load(open(sys.argv[1])); d["body"] = open(sys.argv[2], newline="").read(); json.dump(d, open(sys.argv[1], "w"))
PYI
start a16m issue:66 --append --body-file "$WORK/addendum.md" --reason r
h a16mp prepare --run "$RUN" --target issue:66
h a16ma apply --run "$RUN" --target issue:66 --scrub-attested "$SCRUB"
h a16mf finish --run "$RUN"
assert_exit "a body with three blank lines above the --- of Current Status is appended to" 0 "$RC"
assert_eq "and none of its lines is dropped" "whole" "$(kept_whole 66 "$WORK/blank-above.md")"
printf '## Problem\nx\n\n\n' >"$WORK/blank-end.md"
mkissue 67 kiki830621 MEMBER x
python3 - "$FAKE_GH_STORE/issue-67.json" "$WORK/blank-end.md" <<'PYI'
import json, sys
d = json.load(open(sys.argv[1])); d["body"] = open(sys.argv[2], newline="").read(); json.dump(d, open(sys.argv[1], "w"))
PYI
start a16n issue:67 --append --body-file "$WORK/addendum.md" --reason r
h a16np prepare --run "$RUN" --target issue:67
h a16na apply --run "$RUN" --target issue:67 --scrub-attested "$SCRUB"
h a16nf finish --run "$RUN"
assert_exit "a body without Current Status that ends in blank lines is appended to" 0 "$RC"
assert_eq "and its blank lines stay" "whole" "$(kept_whole 67 "$WORK/blank-end.md")"
printf '%s' "$ISSUE_BODY" >"$WORK/issue-body.md"
mkissue 68 kiki830621 MEMBER "$ISSUE_BODY"
start a16o issue:68 --append --body-file "$WORK/addendum.md" --reason r
h a16op prepare --run "$RUN" --target issue:68
h a16oa apply --run "$RUN" --target issue:68 --scrub-attested "$SCRUB"
h a16of finish --run "$RUN"
assert_eq "the usual body is whole too" "whole" "$(kept_whole 68 "$WORK/issue-body.md")"

# a body with no Current Status: the text goes at the end
mkissue 61 kiki830621 MEMBER '## Problem
It is slow.'
start a16c issue:61 --append --body-file "$WORK/addendum.md" --reason r
h a16cp prepare --run "$RUN" --target issue:61
h a16ca apply --run "$RUN" --target issue:61 --scrub-attested "$SCRUB"
h a16cf finish --run "$RUN"
assert_exit "without ## Current Status the run exits 0" 0 "$RC"
assert_eq "and the text is appended at the end, after the old body" "## Problem" "$(issue_body 61 | sed -n 1p)"
assert_eq "the marker is the last line" '<!-- idd:edit mode="append"' "$(issue_body 61 | tail -n 1 | cut -c1-27)"

# refusals: nothing is written
refused_append() { # <label> <issue> <body file> → REASON
  start "$1" "issue:$2" --append --body-file "$3" --reason r
  h "$1p" prepare --run "$RUN" --target "issue:$2"
  h "$1f" finish --run "$RUN"
  val REASON "$WORK/$1p.out"
}
mkissue 62 kiki830621 MEMBER "$ISSUE_BODY"
printf 'text\n\n## Current Status\n\n**Phase**: closed\n' >"$WORK/ap-status.md"
assert_eq "text that brings its own ## Current Status is refused" "protected" "$(refused_append a16d 62 "$WORK/ap-status.md")"
printf 'text\n\n### Clarity Surface\n\n| a |\n' >"$WORK/ap-clarity.md"
assert_eq "text that brings a ### Clarity Surface heading is refused" "protected" "$(refused_append a16e 62 "$WORK/ap-clarity.md")"
printf 'see:\n\n```bash\necho open\n' >"$WORK/ap-fence.md"
assert_eq "text that leaves a fence open (it would swallow Current Status) is refused" "protected" "$(refused_append a16f 62 "$WORK/ap-fence.md")"
printf 'more <details><summary>x</summary>\n\nhidden\n\n</details>\n' >"$WORK/ap-html.md"
assert_eq "text with HTML is refused: idd-update does not rebuild a body that has HTML above Current Status" "protected" "$(refused_append a16g 62 "$WORK/ap-html.md")"
assert_output_grep "and the refusal says why" "idd-update" "$WORK/a16gp.err"
printf 'results:\n\n| run | time |\n|---|---|\n| 1 | <b>40 s</b> |\n' >"$WORK/ap-cell.md"
assert_eq "text with inline HTML in a table cell is refused too" "protected" "$(refused_append a16g2 62 "$WORK/ap-cell.md")"
assert_eq "none of the refused runs changed the body" "$ISSUE_BODY" "$(issue_body 62)"
mkissue 63 kiki830621 MEMBER '## Problem
x

## Current Status

a

## Current Status

b'
assert_eq "a body with two ## Current Status headings is refused" "protected" "$(refused_append a16h 63 "$WORK/addendum.md")"
mkissue 64 reporter NONE "$ISSUE_BODY"
assert_eq "someone else's issue body is refused by the author gate" "R5" "$(refused_append a16i 64 "$WORK/addendum.md")"
# the other modes still do not take an issue body
for m in "--replace --scope whole-comment" "--replace --section '## Problem'" "--prepend-note"; do
  eval "h a16j run-start --default-repo o/r -- issue:62 $m --body-file \"\$WORK/addendum.md\" --reason r"
  assert_exit "issue:<N> with $m is refused at run-start (exit 2)" 2 "$RC"
  assert_output_grep "and the message names the two modes an issue body takes" "--correct or --append" "$WORK/a16j.err"
done
# #N without issue: still means comments
printf '100\n' >"$FAKE_GH_STORE/issue-62-comment-ids"
h a16k run-start --default-repo o/r -- '#62' --last --append --body-file "$WORK/addendum.md" --reason r
assert_eq "#N --last still names a comment, not the body" "comment:100" "$(val TARGET "$WORK/a16k.out")"
h a16kf finish --run "$(val RUN "$WORK/a16k.out")"
# a CRLF body keeps its line endings around the insertion
python3 - "$FAKE_GH_STORE/issue-65.json" <<'PYI'
import json, sys
json.dump({"body": "## Problem\r\nx\r\n\r\n---\r\n\r\n## Current Status\r\n\r\n**Phase**: diagnosed\r\n", "user": {"login": "kiki830621"},
           "author_association": "MEMBER", "html_url": "https://github.com/o/r/issues/65"}, open(sys.argv[1], "w"))
PYI
start a16l issue:65 --append --body-file "$WORK/addendum.md" --reason r
h a16lp prepare --run "$RUN" --target issue:65
h a16la apply --run "$RUN" --target issue:65 --scrub-attested "$SCRUB"
h a16lf finish --run "$RUN"
assert_exit "a CRLF body is appended to" 0 "$RC"
assert_eq "the old lines keep CRLF and the status block is untouched" "True" \
  "$(python3 -c 'import json,sys;b=json.load(open(sys.argv[1]))["body"];print(b.startswith("## Problem\r\nx\r\n\r\n## Edit ") and b.endswith("\r\n---\r\n\r\n## Current Status\r\n\r\n**Phase**: diagnosed\r\n") and "\n" not in b.replace("\r\n",""))' "$FAKE_GH_STORE/issue-65.json")"
assert_output_grep "the SKILL's target table says issue:<N> takes --append" '`--correct --section` 與 `--append`' "$SKILL"

echo "A17. the visible line's label (#531)"
# spec-example: issue-write-back / the label of the visible line
mkrec comment-520.json kiki830621 MEMBER "$SECTION_BODY"
start a17a comment:520 --correct --section "## Notes" --body-file "$WORK/fix-n.md" --note "plan B is used" --note-label en
assert_exit "--note-label en is accepted" 0 "$RC"
h a17ap prepare --run "$RUN" --target comment:520
h a17aa apply --run "$RUN" --target comment:520 --scrub-attested warn --state "$(val STATE "$WORK/a17ap.out")"
h a17af finish --run "$RUN"
assert_exit "an English-labelled correction exits 0" 0 "$RC"
assert_grep "the visible line has the English label" "_Corrected ${TODAY}: plan B is used_" "$(body_of comment-520.json)"
refute_grep "and no Chinese label" "_更正於" "$(body_of comment-520.json)"
mkrec comment-521.json kiki830621 MEMBER "$SECTION_BODY"
start a17b comment:521 --correct --section "## Notes" --body-file "$WORK/fix-n.md" --note-label en
h a17bp prepare --run "$RUN" --target comment:521
h a17ba apply --run "$RUN" --target comment:521 --scrub-attested warn --state "$(val STATE "$WORK/a17bp.out")"
h a17bf finish --run "$RUN"
assert_grep "without --note the English line still marks the date" "_Corrected ${TODAY}_" "$(body_of comment-521.json)"
mkrec comment-522.json kiki830621 MEMBER "$SECTION_BODY"
start a17c comment:522 --correct --section "## Notes" --body-file "$WORK/fix-n.md" --note "改用方案 B" --note-label zh
h a17cp prepare --run "$RUN" --target comment:522
h a17ca apply --run "$RUN" --target comment:522 --scrub-attested warn --state "$(val STATE "$WORK/a17cp.out")"
h a17cf finish --run "$RUN"
assert_grep "--note-label zh writes the Chinese label" "_更正於 ${TODAY}：改用方案 B_" "$(body_of comment-522.json)"
# an earlier line of either label at the end of the replacement is replaced, whatever label is written now
k=522
for pair in "en|_更正於 2026-01-01：old claim_" "zh|_Corrected 2026-01-01: old claim_" "en|_Corrected 2026-01-01_"; do
  k=$((k + 1)); mkrec "comment-$k.json" kiki830621 MEMBER "$SECTION_BODY"
  printf 'right text\n\n%s\n' "${pair#*|}" >"$WORK/fix-old-label.md"
  start "a17d$k" "comment:$k" --correct --section "## Notes" --body-file "$WORK/fix-old-label.md" --note new --note-label "${pair%%|*}"
  h "a17d${k}p" prepare --run "$RUN" --target "comment:$k"
  h "a17d${k}a" apply --run "$RUN" --target "comment:$k" --scrub-attested warn --state "$(val STATE "$WORK/a17d${k}p.out")"
  h "a17d${k}f" finish --run "$RUN"
  assert_eq "an earlier line [${pair#*|}] is replaced when the ${pair%%|*} label is written: one visible line remains" "1" \
    "$(body_of "comment-$k.json" | grep -cE '^_(更正於|Corrected) ')"
  refute_grep "and the old claim is gone" "old claim" "$(body_of "comment-$k.json")"
done
# look-alikes are the user's text
k=$((k + 1)); mkrec "comment-$k.json" kiki830621 MEMBER "$SECTION_BODY"
printf 'the format:\n\n```text\n_Corrected 2026-01-01: an example_\n```\n\n_Corrected later in the discussion, this is prose_\n' >"$WORK/fix-en-fence.md"
start a17e "comment:$k" --correct --section "## Notes" --body-file "$WORK/fix-en-fence.md" --note new --note-label en
h a17ep prepare --run "$RUN" --target "comment:$k"
h a17ea apply --run "$RUN" --target "comment:$k" --scrub-attested warn --state "$(val STATE "$WORK/a17ep.out")"
h a17ef finish --run "$RUN"
assert_grep "an English look-alike inside a code fence is kept" "_Corrected 2026-01-01: an example_" "$(body_of "comment-$k.json")"
assert_grep "prose that only starts like the English line is kept" "_Corrected later in the discussion, this is prose_" "$(body_of "comment-$k.json")"
assert_grep "and the new line is written" "_Corrected ${TODAY}: new_" "$(body_of "comment-$k.json")"
# the flag's values are a closed list of two, and it belongs to --correct
h a17f run-start --default-repo o/r -- comment:520 --correct --section "## Notes" --body-file "$WORK/fix-n.md" --note-label fr
assert_exit "--note-label with a value outside zh and en exits 2" 2 "$RC"
assert_output_grep "and the message names the two values" "zh or en" "$WORK/a17f.err"
h a17g run-start --default-repo o/r -- comment:520 --append --body-file "$WORK/fix-n.md" --reason r --note-label en
assert_exit "--note-label on another mode exits 2" 2 "$RC"
# spec-example: issue-write-back / an empty label that was given
# an empty value is a value that was given, not the default (review of PR #799)
h a17h run-start --default-repo o/r -- comment:520 --correct --section "## Notes" --body-file "$WORK/fix-n.md" --note-label=
assert_exit "--note-label= (given, empty) exits 2" 2 "$RC"
assert_output_grep "and the message names the two values" "zh or en" "$WORK/a17h.err"
h a17i run-start --default-repo o/r -- comment:520 --correct --section "## Notes" --body-file "$WORK/fix-n.md" --note-label ""
assert_exit "--note-label '' (given, empty) exits 2" 2 "$RC"
h a17j run-start --default-repo o/r -- comment:520 --append --body-file "$WORK/fix-n.md" --reason r --note-label=
assert_exit "--note-label= on another mode exits 2" 2 "$RC"
assert_output_grep "and the message says the flag belongs to --correct" "belongs to --correct" "$WORK/a17j.err"
assert_output_grep "the SKILL documents --note-label" "--note-label" "$SKILL"

echo "A18. without --note-label the helper chooses the label from the text (#531, #804)"
# spec-example: issue-write-back / the label without the flag
# label_of <name> <body text> [run-start arguments…] → the visible line the run would write
label_of() {
  local name="$1" text="$2"; shift 2
  printf '%s' "$text" >"$WORK/$name.md"
  h "$name" run-start --default-repo o/r -- comment:520 --correct --section "## Notes" --body-file "$WORK/$name.md" "$@"
  [ "$RC" = 0 ] || { printf 'exit %s\n' "$RC"; return; }
  tail -1 "$(val RUN "$WORK/$name.out")/body.md"
  h "$name-f" finish --run "$(val RUN "$WORK/$name.out")"
}
ZH="_更正於 ${TODAY}"; EN="_Corrected ${TODAY}"
assert_eq "English text: the English label"                        "${EN}: b.py is right_" "$(label_of a18a 'The root cause is in b.py.' --note 'b.py is right')"
assert_eq "Chinese text: the Chinese label"                        "${ZH}：在 b.py_"        "$(label_of a18b '根因在 b.py。' --note '在 b.py')"
assert_eq "one Chinese character in an English sentence is enough" "${ZH}_"                "$(label_of a18c 'The label is 更 here.')"
assert_eq "text without any letters: the English label"            "${EN}_"                "$(label_of a18d '42')"
assert_eq "a Chinese --note counts, as it stands on the same line"  "${ZH}：改成 42_"       "$(label_of a18e '42' --note '改成 42')"
assert_eq "Chinese inside a fenced block does not count"           "${EN}_"                "$(label_of a18f $'The output is:\n\n~~~text\n找不到檔案\n~~~')"
assert_eq "Chinese inside inline code does not count"              "${EN}_"                "$(label_of a18g 'The prefix is `_更正於 ` in both.')"
assert_eq "escaped backticks open no code"                         "${ZH}_"                "$(label_of a18p 'Type \`更正\` here.')"
assert_eq "a backslash before the closing backtick does not keep code open" "${EN}_"       "$(label_of a18q 'The path `更\` and then `正` end.')"
assert_eq "code after an escaped backtick is still code"           "${EN}_"                "$(label_of a18r 'A \`` 更正 ` is code.')"
assert_eq "a backtick nothing closes is text"                      "${ZH}_"                "$(label_of a18s 'A ` and 更正.')"
assert_eq "Chinese after a closed fenced block counts"             "${ZH}_"                "$(label_of a18h $'```\nx\n```\n說明')"
assert_eq "an earlier Chinese line at the end does not count"      "${EN}: new_"           "$(label_of a18i $'right text\n\n_更正於 2026-01-01：舊的_' --note new)"
assert_eq "the target heading does not count"                      "${EN}_"                "$(label_of a18j $'## Notes\nright text')"
assert_eq "Chinese punctuation alone does not count"               "${EN}_"                "$(label_of a18k 'right text：42，43。')"
assert_eq "Japanese with kanji reads as Chinese"                   "${ZH}_"                "$(label_of a18l '原因は b.py です。')"
assert_eq "Japanese in kana only does not"                         "${EN}_"                "$(label_of a18m 'これは b.py です。')"
assert_eq "the flag wins over Chinese text"                        "${EN}: in b.py_"       "$(label_of a18n '根因在 b.py。' --note 'in b.py' --note-label en)"
assert_eq "and over English text"                                  "${ZH}：b.py_"          "$(label_of a18o 'The root cause is in b.py.' --note 'b.py' --note-label zh)"
# #804: the skills that compose --correct commands need not name the label
for s in idd-verify idd-diagnose idd-reorganize idd-comment; do
  refute_output_grep "$s composes no --note-label; the helper chooses" "--note-label" "$PLUGIN/skills/$s/SKILL.md"
done
for f in "$SKILL" "$PLUGIN/rules/issue-write-back.md"; do
  refute_output_grep "$(basename "$(dirname "$f")")/$(basename "$f") no longer tells the caller to pass en itself" '就帶 `--note-label en`' "$f"
  refute_output_grep "$(basename "$(dirname "$f")")/$(basename "$f") no longer tells the caller to add en itself" '就另帶 `--note-label en`' "$f"
done

# ═══ Part B — the SKILL's own blocks, one fresh shell each ═════════════════
# What an agent gets: Claude Code substitutes ${CLAUDE_PLUGIN_ROOT} when it
# loads a plugin skill (only the braced form — verify #351 round 8), and the
# Bash tool has no IDD variables at all. So the blocks are taken from the
# SKILL, ${CLAUDE_PLUGIN_ROOT} replaced by the plugin path, the placeholders
# replaced by the values earlier blocks printed, and each run in an empty
# environment under zsh (the Bash tool's shell) and bash.
python3 - "$SKILL" "$WORK/blk" "$PLUGIN" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
blocks = {}
for body in re.findall(r"```bash\n(.*?)```", text, re.S):
    m = re.match(r"# step: ([a-z-]+)", body)
    if m:
        blocks.setdefault(m.group(1), []).append(body)
for name in ("start", "prepare", "apply", "discard", "finish"):
    assert len(blocks.get(name, [])) == 1, (name, len(blocks.get(name, [])))
    open(f"{sys.argv[2]}-{name}.raw", "w", encoding="utf-8").write(blocks[name][0])
    open(f"{sys.argv[2]}-{name}.sh", "w", encoding="utf-8").write(blocks[name][0].replace("${CLAUDE_PLUGIN_ROOT}", sys.argv[3]))
PY
assert_exit "the SKILL has exactly one block per step (start, prepare, apply, discard, finish)" 0 "$?"
for s in start prepare apply discard finish; do
  refute_output_grep "step $s needs no loop" "continue" "$WORK/blk-$s.sh"
  refute_grep_re "step $s names the plugin root the way Claude Code substitutes it (braced)" '\$CLAUDE_PLUGIN_ROOT' "$(cat "$WORK/blk-$s.raw")"
  refute_grep_re "step $s reads no shell variable" '\$\{?[A-Za-z_]' "$(cat "$WORK/blk-$s.sh")"
done
# Every bash block of the SKILL, not only the five steps part B runs, reads no
# shell variable: a later edit cannot bring back a value an earlier block set
# (the round 6-7 class), and GitHub text never reaches a command through one.
python3 - "$SKILL" >"$WORK/all-blocks.txt" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
for body in re.findall(r"```bash\n(.*?)```", text, re.S):
    sys.stdout.write(body.replace("${CLAUDE_PLUGIN_ROOT}", "/plugin") + "\n")
PY
refute_grep_re "no bash block in the SKILL reads a shell variable" '\$\{?[A-Za-z_]' "$(cat "$WORK/all-blocks.txt")"
# Placeholders are single-quoted: a value pasted inside double quotes would
# run its $(...) before the helper checks it (verify #351 round 10).
refute_grep_re "no placeholder in a bash block is double-quoted" '"<[A-Z_]+>"' "$(cat "$WORK/all-blocks.txt")"
assert_output_grep "the PICK listing prints each body as JSON, so a newline cannot forge a row" '@json' "$SKILL"
assert_output_grep "the PICK listing blanks U+2028 / U+2029 / U+0085, which JSON leaves raw" '\u2028' "$SKILL"
assert_output_grep "the SKILL asks the #272 question when prepare prints FLOOR=272" 'FLOOR=272' "$SKILL"
assert_output_grep "Step 0 tracks the #272 question as its own task" 'TaskCreate(name="reply_272_gate"' "$SKILL"
assert_output_grep "the PICK listing reads a null body as empty" '(.body // "")' "$SKILL"
mkdir -p "$WORK/home"
PYUSERBASE="$(python3 -m site --user-base)"
# step <shell> <label> <name> <key=value>... — the block with its placeholders
# filled, run alone in an empty environment
step() {
  local sh="$1" label="$2" name="$3"; shift 3
  python3 - "$WORK/blk-$name.sh" "$@" >"$WORK/$label.sh" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
for kv in sys.argv[2:]:
    key, _, value = kv.partition("=")
    text = text.replace(f"<{key}>", value)
left = re.findall(r"<[A-Z][A-Za-z /-]*>", text)
assert not left, left
sys.stdout.write(text)
PY
  # zsh -f: no ~/.zshenv, which may put the real gh ahead of the fake on PATH
  local flags=""; [ "$sh" = zsh ] && flags="-f"
  # HOME is a test home (for the ~ and $HOME body-file cases); Python keeps
  # finding the user's site-packages (markdown-it-py) through PYTHONUSERBASE
  (cd "$REPO" && env -i PATH="$PATH" HOME="$WORK/home" TMPDIR="$TMPDIR" PYTHONUSERBASE="$PYUSERBASE" \
     FAKE_GH_STORE="$FAKE_GH_STORE" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
     "$sh" $flags -c "$(cat "$WORK/$label.sh")") >"$WORK/$label.out" 2>"$WORK/$label.err"
  RC=$?
}
# confirmed <shell> <label> <targets> <args> — start, prepare and apply every
# target, finish; START_RC, APPLY_RCS (one digit per target), RC = finish's
confirmed() {
  local sh="$1" l="$2" targets="$3" args="$4" tg r s
  step "$sh" "$l-s" start "REPO=o/r" "ARGS=$args"
  START_RC=$RC
  r="$(val RUN "$WORK/$l-s.out")"; s="$(val SCRUB "$WORK/$l-s.out")"
  APPLY_RCS=""
  for tg in $targets; do
    step "$sh" "$l-p-${tg#*:}" prepare "RUN=$r" "TARGET=$tg" "PICK="
    step "$sh" "$l-a-${tg#*:}" apply "RUN=$r" "TARGET=$tg" "SCRUB=$s" "STATE=$(val STATE "$WORK/$l-p-${tg#*:}.out")"
    APPLY_RCS="$APPLY_RCS$RC"
  done
  step "$sh" "$l-f" finish "RUN=$r"
}
# The text of #330: LaTeX macros whose first two characters are an escape that zsh's echo reads (\n \t \e \c \b
# \a \f \v \r), and a doubled backslash.
LATEX='$\Sigma_\nu \equiv \tau \cdot \beta$, \alpha \forall \vee \rho \chi \\ end'
# holds_latex <record> — "same" when the stored body holds $LATEX byte for byte and no control character but LF
holds_latex() {
  python3 - "$FAKE_GH_STORE/$1" "$LATEX" <<'PYL'
import json, sys
body = json.load(open(sys.argv[1], encoding="utf-8"))["body"].encode("utf-8")
want = sys.argv[2].encode("utf-8")
control = sorted({b for b in body if b < 0x20 and b != 0x0A})
if want in body and not control:
    print("same")
else:
    print("differs: text present=%s, control bytes=%s" % (want in body, control))
PYL
}
# Control: the same text sent through zsh's echo is reported as different, so the rows below can fail.
if command -v zsh >/dev/null 2>&1; then
  mkrec comment-echoed.json kiki830621 MEMBER "$(zsh -f -c 'echo "$1"' _ "$LATEX")"
  assert_grep "control: text that went through zsh's echo is not the input" "differs" "$(holds_latex comment-echoed.json)"
fi
mkrec comment-printed.json kiki830621 MEMBER "$(printf '%s' "$LATEX")"
assert_eq "control: text that went through printf %s is the input" "same" "$(holds_latex comment-printed.json)"
SHELLS="bash"; command -v zsh >/dev/null 2>&1 && SHELLS="zsh bash"
[ -n "${CI:-}" ] && ! command -v zsh >/dev/null 2>&1 && fail "zsh is installed on CI" "the agent's Bash tool runs zsh"
n=300
for SH in $SHELLS; do
  echo "B. $SH: every mode, confirmed, through the SKILL's own blocks"
  n=$((n + 1)); mkrec "comment-$n.json" kiki830621 MEMBER "$SECTION_BODY"
  printf '## Notes\nright text\n' >"$WORK/b-fix.md"
  confirmed "$SH" "b$n" "comment:$n" "comment:$n --correct --section '## Notes' --body-file '$WORK/b-fix.md' --reason fixed"
  assert_eq "$SH: --correct — start, apply and finish exit 0" "0 0 0" "$START_RC $APPLY_RCS $RC"
  assert_eq "$SH: --correct writes the new text" "right text" "$(body_of "comment-$n.json" | sed -n 2p)"
  n=$((n + 1)); mkrec "comment-$n.json" kiki830621 MEMBER "first"
  confirmed "$SH" "b$n" "comment:$n" "comment:$n --append --body-file '$WORK/fix.md' --reason 'it'\\''s a note'"
  assert_eq "$SH: --append (a reason with a quote) — start, apply and finish exit 0" "0 0 0" "$START_RC $APPLY_RCS $RC"
  assert_output_grep "$SH: --append writes the reason intact" "**: it's a note" <(body_of "comment-$n.json")
  n=$((n + 1)); mkrec "comment-$n.json" kiki830621 MEMBER "$SECTION_BODY"
  confirmed "$SH" "b$n" "comment:$n" "comment:$n --replace --section '## Notes' --body-file '$WORK/fix.md' --reason r"
  assert_eq "$SH: --replace --section — exits 0 0 0" "0 0 0" "$START_RC $APPLY_RCS $RC"
  refute_output_grep "$SH: --replace --section removes the old text" "wrong text" <(body_of "comment-$n.json")
  n=$((n + 1)); mkrec "comment-$n.json" kiki830621 MEMBER "old whole"
  printf 'whole new\n' >"$WORK/home/new-whole.md"
  confirmed "$SH" "b$n" "comment:$n" "comment:$n --replace --scope whole-comment --body-file '\$HOME/new-whole.md' --reason r"
  assert_eq "$SH: --replace whole, body file as \$HOME/… in single quotes — exits 0 0 0" "0 0 0" "$START_RC $APPLY_RCS $RC"
  assert_output_grep "$SH: the \$HOME path was read" "whole new" <(body_of "comment-$n.json")
  refute_output_grep "$SH: the marker names no local path" "$TMPDIR" <(body_of "comment-$n.json")
  n=$((n + 1)); mkrec "comment-$n.json" kiki830621 MEMBER "stale"
  confirmed "$SH" "b$n" "comment:$n" "comment:$n --prepend-note --reason superseded"
  assert_eq "$SH: --prepend-note — exits 0 0 0" "0 0 0" "$START_RC $APPLY_RCS $RC"
  n=$((n + 1)); a=$n; mkrec "comment-$n.json" kiki830621 MEMBER "one"
  n=$((n + 1)); b=$n; mkrec "comment-$n.json" kiki830621 MEMBER "two"
  printf 'more\n' >"$WORK/home/more.md"
  confirmed "$SH" "b$n" "comment:$a comment:$b" "comment:$a comment:$b --append --body-file '~/more.md' --reason r"
  assert_eq "$SH: a batch of two, body file as ~/… — exits 0 00 0" "0 00 0" "$START_RC $APPLY_RCS $RC"
  assert_output_grep "$SH: the batch report counts two edits" "edited: 2 / refused: 0" "$WORK/b$n-f.out"

  n=$((n + 1)); mkissue "$n" kiki830621 MEMBER "$ISSUE_BODY"
  confirmed "$SH" "b$n" "issue:$n" "issue:$n --append --body-file '$WORK/addendum.md' --reason 'add the measurement'"
  assert_eq "$SH: --append on an issue body — start, apply and finish exit 0" "0 0 0" "$START_RC $APPLY_RCS $RC"
  assert_eq "$SH: the text is in the body, above Current Status" "Measured Current" \
    "$(issue_body "$n" | grep -oE '^(Measured|## Current)' | sed 's/## //' | tr '\n' ' ' | sed 's/ $//')"

  echo "B. $SH: backslash sequences reach GitHub byte for byte (#330)"
  # zsh's echo reads \n, \t, \e and \c in its argument: `echo "$BODY" > file` once turned \nu into a line feed
  # and u, \tau into a tab, \equiv into ESC, and dropped everything after \cdot. The blocks hand the text to the
  # helper as an argument or a file and never through echo; these rows fail if a step does again. The comparison
  # is made in Python on the stored bytes, not through a shell.
  printf '%s\n' "$LATEX" >"$WORK/latex.md"
  for how in body file; do
    if [ "$how" = body ]; then src="--body '$LATEX'"; else src="--body-file '$WORK/latex.md'"; fi
    n=$((n + 1)); mkrec "comment-$n.json" kiki830621 MEMBER "first"
    confirmed "$SH" "b$n" "comment:$n" "comment:$n --append $src --reason r"
    assert_eq "$SH: --append, text given as $how — start, apply and finish exit 0" "0 0 0" "$START_RC $APPLY_RCS $RC"
    assert_eq "$SH: --append, $how — the stored text is the input, byte for byte" "same" "$(holds_latex "comment-$n.json")"
    n=$((n + 1)); mkrec "comment-$n.json" kiki830621 MEMBER "$SECTION_BODY"
    confirmed "$SH" "b$n" "comment:$n" "comment:$n --correct --section '## Notes' $src"
    assert_eq "$SH: --correct, text given as $how — start, apply and finish exit 0" "0 0 0" "$START_RC $APPLY_RCS $RC"
    assert_eq "$SH: --correct, $how — the stored text is the input, byte for byte" "same" "$(holds_latex "comment-$n.json")"
    n=$((n + 1)); mkrec "comment-$n.json" kiki830621 MEMBER "$SECTION_BODY"
    confirmed "$SH" "b$n" "comment:$n" "comment:$n --replace --section '## Notes' $src --reason r"
    assert_eq "$SH: --replace --section, text given as $how — exits 0 0 0" "0 0 0" "$START_RC $APPLY_RCS $RC"
    assert_eq "$SH: --replace --section, $how — the stored text is the input, byte for byte" "same" "$(holds_latex "comment-$n.json")"
    n=$((n + 1)); mkrec "comment-$n.json" kiki830621 MEMBER "old whole"
    confirmed "$SH" "b$n" "comment:$n" "comment:$n --replace --scope whole-comment $src --reason r"
    assert_eq "$SH: --replace whole, text given as $how — exits 0 0 0" "0 0 0" "$START_RC $APPLY_RCS $RC"
    assert_eq "$SH: --replace whole, $how — the stored text is the input, byte for byte" "same" "$(holds_latex "comment-$n.json")"
  done

  echo "B. $SH: declined, refused, half a batch, PICK"
  n=$((n + 1)); mkrec "comment-$n.json" kiki830621 MEMBER "$SECTION_BODY"
  step "$SH" "b$n-s" start "REPO=o/r" "ARGS=comment:$n --replace --section '## Notes' --body-file '$WORK/fix.md' --reason r"
  R="$(val RUN "$WORK/b$n-s.out")"
  step "$SH" "b$n-p" prepare "RUN=$R" "TARGET=comment:$n" "PICK="
  step "$SH" "b$n-d" discard "RUN=$R" "TARGET=comment:$n"
  step "$SH" "b$n-f" finish "RUN=$R"
  assert_exit "$SH: a declined run exits 9 — what idd-comment routes on" 9 "$RC"
  assert_eq "$SH: the declined comment is unchanged" "$SECTION_BODY" "$(body_of "comment-$n.json")"
  n=$((n + 1)); mkrec "comment-$n.json" collaborator MEMBER "theirs"
  step "$SH" "b$n-s" start "REPO=o/r" "ARGS=comment:$n --append --body-file '$WORK/fix.md' --reason r"
  R="$(val RUN "$WORK/b$n-s.out")"
  step "$SH" "b$n-p" prepare "RUN=$R" "TARGET=comment:$n" "PICK="
  step "$SH" "b$n-f" finish "RUN=$R"
  assert_exit "$SH: a refused run exits 4, not 0" 4 "$RC"
  n=$((n + 1)); a=$n; mkrec "comment-$n.json" kiki830621 MEMBER "one"
  n=$((n + 1)); b=$n; mkrec "comment-$n.json" kiki830621 MEMBER "two"
  step "$SH" "b$n-s" start "REPO=o/r" "ARGS=comment:$a comment:$b --append --body-file '$WORK/fix.md' --reason r"
  R="$(val RUN "$WORK/b$n-s.out")"; S="$(val SCRUB "$WORK/b$n-s.out")"
  step "$SH" "b$n-p" prepare "RUN=$R" "TARGET=comment:$a" "PICK="
  step "$SH" "b$n-a" apply "RUN=$R" "TARGET=comment:$a" "SCRUB=$S" "STATE="
  step "$SH" "b$n-f" finish "RUN=$R"
  assert_exit "$SH: a batch whose second target was never prepared exits 4" 4 "$RC"
  assert_output_grep "$SH: and names it" "REFUSED(not-prepared) comment:$b" "$WORK/b$n-f.out"
  n=$((n + 1)); mkrec_in "comment-$n.json" kiki830621 9 "picked"
  printf '%s\n' 5 "$n" >"$FAKE_GH_STORE/issue-9-comment-ids"
  step "$SH" "b$n-s" start "REPO=o/r" "ARGS='#9' --append --body-file '$WORK/fix.md' --reason r"
  assert_eq "$SH: #N without --last asks to pick" "#9" "$(val PICK "$WORK/b$n-s.out")"
  R="$(val RUN "$WORK/b$n-s.out")"; S="$(val SCRUB "$WORK/b$n-s.out")"
  step "$SH" "b$n-p" prepare "RUN=$R" "TARGET=comment:$n" "PICK=9"
  step "$SH" "b$n-a" apply "RUN=$R" "TARGET=comment:$n" "SCRUB=$S" "STATE="
  step "$SH" "b$n-f" finish "RUN=$R"
  assert_exit "$SH: the picked comment is edited and the run exits 0" 0 "$RC"
  n=$((n + 1))
  step "$SH" "b$n-s" start "REPO=o/r" "ARGS='#9' --append --body-file '$WORK/fix.md' --reason r"
  step "$SH" "b$n-f" finish "RUN=$(val RUN "$WORK/b$n-s.out")"
  assert_exit "$SH: a PICK nobody resolved exits 4" 4 "$RC"
  n=$((n + 1)); mkrec "comment-$n.json" kiki830621 MEMBER "x"
  step "$SH" "b$n-s" start "REPO=o/r" "ARGS=comment:$n --append --body-file '$WORK/fix.md' --reason r"
  R="$(val RUN "$WORK/b$n-s.out")"
  step "$SH" "b$n-x" prepare "RUN=$R" "TARGET=comment:$n\$(touch $WORK/PWNED-$SH)" "PICK="
  refute "$SH: a forged TARGET pasted into the prepare block runs nothing" test -e "$WORK/PWNED-$SH"
  step "$SH" "b$n-d" finish "RUN=$R"
done
assert_eq "no run directory is left after part B" "0" "$(count_runs)"

print_summary "edit-run"
