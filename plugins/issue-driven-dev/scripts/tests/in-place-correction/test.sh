#!/usr/bin/env bash
# test.sh — /idd-edit --correct: parsing, protected regions, marker shape and
# placement, and the doc contracts of the skills that route to it (#351).
#
# Change: openspec/changes/idd-edit-in-place-correction
#   specs/in-place-correction/spec.md, specs/append-vs-modify-discipline/spec.md
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
# The sandbox root goes under /tmp, whatever TMPDIR the caller has (#794): the body files this suite hands to
# --body-file are made inside the root, and the helper refuses one under /var that is not below the temporary
# directory of its own process. macOS's default TMPDIR is in /var/folders. edit-run/test.sh has the full account.
TMPDIR=/tmp; export TMPDIR
git_fixture_setup

PLUGIN="$(cd "$HERE/../../.." && pwd)"
HELPER="$PLUGIN/scripts/idd-edit-helper.py"
RULE="$PLUGIN/rules/append-vs-modify.md"
SKILLS="$PLUGIN/skills"

WORK="$(git_fixture_mktemp)" || exit 1; trap 'rm -rf "$WORK"; git_fixture_cleanup' EXIT

# run_helper <label> <args...> — stdout/stderr land in $WORK/<label>.{out,err},
# exit code in RC. Output is asserted from files, never re-expanded (#188).
run_helper() {
  local label="$1"; shift
  python3 "$HELPER" "$@" >"$WORK/$label.out" 2>"$WORK/$label.err"
  RC=$?
}

# ── A. parse-args ──────────────────────────────────────────────────────────
echo "A. parse-args --correct"

run_helper a1 parse-args comment:1 --correct --scope whole-comment --body x --reason r
assert_exit "comment target + whole-comment scope is accepted" 0 "$RC"
assert_output_grep "MODE carries the --correct flag" "MODE=--correct" "$WORK/a1.out"

run_helper a2 parse-args issue:351 --correct --section "## Expected" --body x --reason r
assert_exit "issue target + --section is accepted" 0 "$RC"
assert_output_grep "issue:<N> target is passed through" "issue:351" "$WORK/a2.out"

run_helper a3 parse-args issue:351 --correct --scope whole-comment --body x --reason r
assert_exit "issue target + whole scope is refused with exit 3" 3 "$RC"
assert_output_grep "refusal names --section" "--section" "$WORK/a3.err"

run_helper a4 parse-args comment:1 --correct --body x --reason r
assert_exit "--correct without scope or section is refused with exit 3" 3 "$RC"

run_helper a5 parse-args comment:1 --correct --scope whole-comment --body x --reason r --override-user-content
assert_exit "--correct + --override-user-content is refused with exit 2" 2 "$RC"
assert_output_grep "refusal says --correct cannot override" "cannot override" "$WORK/a5.err"

run_helper a6 parse-args issue:351 --replace --section "## Expected" --body x --reason r
assert_exit "issue target with --replace is refused with exit 2" 2 "$RC"
assert_output_grep "refusal points to #347" "#347" "$WORK/a6.err"
run_helper a6b parse-args issue:351 --append --body x --reason r
assert_exit "issue target with --append is accepted (#347)" 0 "$RC"
run_helper a6c parse-args issue:351 --prepend-note --reason r
assert_exit "issue target with --prepend-note is refused with exit 2" 2 "$RC"

run_helper a7 parse-args issue:abc --correct --section "## Expected" --body x --reason r
assert_exit "non-numeric issue target is refused with exit 2" 2 "$RC"
assert_output_grep "refusal says the issue number must be numeric" "numeric" "$WORK/a7.err"

# ── B. check-correction ────────────────────────────────────────────────────
echo "B. check-correction"

cat >"$WORK/body.md" <<'EOF'
## Problem

> **Original text**:
> 「the quoted source」
> — Source: a conversation

Interpretation A.

## Expected
- old expectation

## Related
- #347

### Clarity Surface(idd-clarify run 2026-09-24T00:00:00Z)

| Type | Source | Question for you | Status |
|---|---|---|---|

---

## Current Status

**Phase**: diagnosed

### Key Decisions
- a decision
EOF

QUOTE='> **Original text**:
> 「the quoted source」
> — Source: a conversation'

# Spec example table, row by row.
# spec-example: in-place-correction / verbatim check outcomes
printf '\n%s\n\nInterpretation B.\n\n' "$QUOTE" >"$WORK/r1.md"
run_helper b1 check-correction "$WORK/body.md" "## Problem" "$WORK/r1.md"
assert_exit "row 1: same blockquote + new paragraph → accepted" 0 "$RC"

printf '\n%s\n\nInterpretation A.\n\n' "$(printf '%s' "$QUOTE" | sed 's/quoted/Quoted/')" >"$WORK/r2.md"
run_helper b2 check-correction "$WORK/body.md" "## Problem" "$WORK/r2.md"
assert_exit "row 2: blockquote with one character changed → exit 6" 6 "$RC"

printf '\nInterpretation B.\n\n' >"$WORK/r3.md"
run_helper b3 check-correction "$WORK/body.md" "## Problem" "$WORK/r3.md"
assert_exit "row 3: paragraph only, blockquote dropped → exit 6" 6 "$RC"
assert_output_grep "row 3: message says the verbatim block must be preserved" "Original text" "$WORK/b3.err"

cat >"$WORK/body-noquote.md" <<'EOF'
## Problem

> a side note that is not a source quotation

Interpretation A.

## Expected
- x
EOF
run_helper b4 check-correction "$WORK/body-noquote.md" "## Problem" "$WORK/r3.md"
assert_exit "row 4: blockquote without 'Original text' may be dropped → accepted" 0 "$RC"

printf -- '- new expectation\n\n' >"$WORK/r-exp.md"
run_helper b5 check-correction "$WORK/body.md" "## Expected" "$WORK/r-exp.md"
assert_exit "ordinary section is accepted" 0 "$RC"

run_helper b6 check-correction "$WORK/body.md" "## Current Status" "$WORK/r-exp.md"
assert_exit "## Current Status is refused with exit 6" 6 "$RC"
assert_output_grep "Current Status refusal names idd-update" "idd-update" "$WORK/b6.err"

run_helper b7 check-correction "$WORK/body.md" "### Key Decisions" "$WORK/r-exp.md"
assert_exit "heading nested inside Current Status is refused with exit 6" 6 "$RC"
assert_output_grep "nested refusal names idd-update" "idd-update" "$WORK/b7.err"

run_helper b8 check-correction "$WORK/body.md" "## Related" "$WORK/r-exp.md"
assert_exit "## Related above a nested ### Clarity Surface is correctable (the managed heading ends it)" 0 "$RC"
run_helper b8b section-replace "$WORK/body.md" "## Related" "$WORK/r-exp.md" --stop-at-rule
assert_output_grep "Clarity Surface block survives the correction of ## Related" "### Clarity Surface(idd-clarify run 2026-09-24T00:00:00Z)" "$WORK/b8b.out"
refute_output_grep "old ## Related content is replaced" "- #347" "$WORK/b8b.out"

run_helper b9 check-correction "$WORK/body.md" "### Clarity Surface(idd-clarify run 2026-09-24T00:00:00Z)" "$WORK/r-exp.md"
assert_exit "### Clarity Surface section is refused with exit 6" 6 "$RC"
assert_output_grep "Clarity Surface refusal names idd-clarify" "idd-clarify" "$WORK/b9.err"

run_helper b10 check-correction "$WORK/body.md" "## Nowhere" "$WORK/r-exp.md"
assert_exit "missing section → exit 1 (same as section-replace)" 1 "$RC"

printf '%s\n\nold comment text\n' "$QUOTE" >"$WORK/comment.md"
printf 'new comment text\n' >"$WORK/comment-new-bad.md"
printf '%s\n\nnew comment text\n' "$QUOTE" >"$WORK/comment-new-ok.md"
run_helper b11 check-correction "$WORK/comment.md" - "$WORK/comment-new-bad.md"
assert_exit "whole comment that drops its Original text block → exit 6" 6 "$RC"
run_helper b12 check-correction "$WORK/comment.md" - "$WORK/comment-new-ok.md"
assert_exit "whole comment that keeps its Original text block → accepted" 0 "$RC"

run_helper b13 check-correction "$WORK/missing.md" - "$WORK/comment-new-ok.md"
assert_exit "unreadable old file → exit 5" 5 "$RC"

# ── C. marker ──────────────────────────────────────────────────────────────
echo "C. correction marker"

run_helper c1 emit-audit-marker edit mode=correct backup-id=comment-5805214375-20261009T100000Z
assert_exit "marker with a valid backup-id is emitted" 0 "$RC"
MARKER="$(cat "$WORK/c1.out")"
assert_grep_re "marker has the documented shape" \
  '^<!-- idd:edit mode="correct" backup-id="(comment|issue)-[0-9]+(-body)?-[0-9]{8}T[0-9]{6}Z(-[0-9]+)?" date="[0-9]{4}-[0-9]{2}-[0-9]{2}" -->$' "$MARKER"
refute_grep "marker contains no '/'" "/" "$MARKER"

run_helper c2 emit-audit-marker edit mode=correct backup-id=../../etc/passwd
assert_exit "backup-id that is not an id is refused with exit 2" 2 "$RC"

run_helper c3 emit-audit-marker edit mode=correct backup-id=issue-351-body-20261009T100000Z-2
assert_exit "issue-body backup-id with a collision suffix is accepted" 0 "$RC"

# Placement: the marker is appended to the replacement, so it ends the section.
printf -- '- new expectation\n\n%s\n\n' "$MARKER" >"$WORK/r-marked.md"
run_helper c4 section-replace "$WORK/body.md" "## Expected" "$WORK/r-marked.md"
assert_exit "section-replace with the marked replacement succeeds" 0 "$RC"
BEFORE_NEXT="$(awk '/^## Related$/{print last; exit} NF{last=$0}' "$WORK/c4.out")"
assert_eq "marker is the last non-empty line before the next heading" "$MARKER" "$BEFORE_NEXT"
STATUS_ZONE="$(awk '/^## Current Status$/{f=1} f' "$WORK/c4.out")"
refute_grep "marker is not inside ## Current Status" "idd:edit" "$STATUS_ZONE"

# ── D. doc contracts ───────────────────────────────────────────────────────
echo "D. rule and skill contracts"

CATS="$(grep -cE '^### [0-9]+\. `' "$RULE")"
assert_eq "rule file lists exactly 8 categories" "8" "$CATS"
assert_output_grep "rule file has category 8 in-place-correction" '### 8. `in-place-correction`' "$RULE"
refute_output_grep "rule file no longer says 7-category" "7-category" "$RULE"
INPLACE="$(awk '/^### 8\. `in-place-correction`/{f=1;next} f&&/^##/{exit} f' "$RULE")"
EX_COUNT="$(printf '%s\n' "$INPLACE" | awk '/^\*\*Examples\*\*/{f=1;next} f&&/^- /{n++} END{print n+0}')"
require "in-place-correction lists at least 2 examples" test "$EX_COUNT" -ge 2
VERBATIM="$(awk '/^### 5\. `verbatim-preserve`/{f=1;next} f&&/^### /{exit} f' "$RULE")"
assert_grep "verbatim-preserve names Original text quotations" "Original text" "$VERBATIM"
refute_grep "verbatim-preserve no longer claims the whole body above ---" "Issue body above the \`---\` separator" "$VERBATIM"

assert_output_grep "idd-edit declares the category" "(category: in-place-correction)" "$SKILLS/idd-edit/SKILL.md"
assert_output_grep "idd-edit lists the prepare task" 'TaskCreate(name="prepare_targets"' "$SKILLS/idd-edit/SKILL.md"
assert_output_grep "idd-edit lists the apply task" 'TaskCreate(name="apply_or_discard"' "$SKILLS/idd-edit/SKILL.md"

ERRATA="$(awk '/^#### Template: `errata`/{f=1} f&&/^#### Template: /&&!/errata/{exit} f' "$SKILLS/idd-comment/SKILL.md")"
assert_grep "errata routes your own comment to idd-edit --correct" "--correct" "$ERRATA"
assert_grep "errata routing counts the OWNER as someone else when it is not you" "OWNER 不是你時，OWNER 寫的 comment 算其他作者" "$ERRATA"
refute_output_grep "errata no longer auto-prepends a warning" 'prepend-note --reason="See errata' "$SKILLS/idd-comment/SKILL.md"
# R8: the pointer only follows a failed correction of your own comment, never
# another author's (user decision 2026-10-17), and is tracked as a task
assert_grep "the errata pointer is limited to the exit-4 row" "只有上表 exit 4 那一列" "$ERRATA"
refute_grep "no pointer on an OWNER's or a bot's comment" "原 comment 若是 OWNER、你自己或 bot 寫的" "$ERRATA"
assert_output_grep "idd-comment tracks the pointer step" 'TaskCreate(name="errata_pointer"' "$SKILLS/idd-comment/SKILL.md"

for s in idd-verify idd-diagnose idd-reorganize; do
  F="$SKILLS/$s/SKILL.md"
  assert_output_grep "$s has a Proposed Corrections block" "### Proposed Corrections" "$F"
  assert_output_grep "$s proposes /idd-edit --correct" "--correct" "$F"
  assert_output_grep "$s lists only, under unattended (只列不做)" "只列不做" "$F"
  refute_output_grep "$s never calls the archive subcommand" "idd-edit-helper.py\" archive" "$F"
done
for s in idd-verify idd-diagnose idd-reorganize; do
  refute_output_grep "$s no longer says idd-edit asks a second time (#424)" "仍走自己的 preview + confirm" "$SKILLS/$s/SKILL.md"
  assert_output_grep "$s shows the replacement text and the note in the run-now question" "問句裡附上該項替換內容的全文與 \`--note\` 那一句" "$SKILLS/$s/SKILL.md"
  assert_output_grep "$s rebuilds the command with --repo" "重組的引數另帶 \`--repo" "$SKILLS/$s/SKILL.md"
  assert_output_grep "$s writes the replacement to a fresh directory" ".cache/idd/writeback/XXXXXX" "$SKILLS/$s/SKILL.md"
done

# #379: idd-implement proposes corrections too (a root cause that turns out different from the Diagnosis), in its
# Implementation Complete comment. It carries no fourth copy of the rules: it points at idd-verify Step 3.5.
# spec-example: in-place-correction / which skills propose corrections and where the rules are
IMPL_SK="$SKILLS/idd-implement/SKILL.md"
awk '/^### Step 5\.2: Proposed Corrections/{f=1; print; next} f && /^### Step /{exit} f' "$IMPL_SK" > "$WORK/impl-pc.md"
require "idd-implement has a Proposed Corrections step (#379)" test -s "$WORK/impl-pc.md"
assert_output_grep "… the block goes into the Implementation Complete comment" "Implementation Complete" "$WORK/impl-pc.md"
assert_output_grep "… it names the block's heading" "### Proposed Corrections" "$WORK/impl-pc.md"
assert_output_grep "… it proposes /idd-edit --correct" "--correct" "$WORK/impl-pc.md"
assert_output_grep "… it lists only, under unattended (只列不做)" "只列不做" "$WORK/impl-pc.md"
assert_output_grep "… the rules are those of idd-verify Step 3.5, by reference" "../idd-verify/SKILL.md" "$WORK/impl-pc.md"
assert_output_grep "… and it says so: no second copy" "不另寫一份" "$WORK/impl-pc.md"
refute_output_grep "… so the copied rule text is not in idd-implement (the writeback directory)" ".cache/idd/writeback/XXXXXX" "$IMPL_SK"
refute_output_grep "… nor the seven quote labels" "(verbatim)" "$IMPL_SK"
refute_output_grep "idd-implement never calls the archive subcommand" "idd-edit-helper.py\" archive" "$IMPL_SK"
assert_output_grep "idd-implement tracks the step" 'TaskCreate(name="propose_corrections"' "$IMPL_SK"
assert_output_grep "the rules it points at exist under that heading in idd-verify" "### Step 3.5: Proposed Corrections" "$SKILLS/idd-verify/SKILL.md"
refute_output_grep "idd-close has no Proposed Corrections step (decision on #379)" "### Proposed Corrections" "$SKILLS/idd-close/SKILL.md"

# ── E. round 2 (verify #351 round 1) ──────────────────────────────────────
echo "E. round 2"

# E1. multi-line --body-file survives eval and executes nothing
cat >"$WORK/ml.md" <<'EOF'
## Strategy
- uses `.claude` dir and $(touch PWNED_MARKER)
second line with 'quotes' and "double"
EOF
run_helper e1 parse-args comment:1 --correct --scope whole-comment --body-file "$WORK/ml.md" --reason r
assert_exit "multi-line body-file parses" 0 "$RC"
( cd "$WORK" && eval "$(cat "$WORK/e1.out")" 2>/dev/null; printf '%s' "$BODY_INPUT" >"$WORK/e1.body" )
require "BODY_INPUT after eval equals the file byte for byte" cmp -s "$WORK/ml.md" "$WORK/e1.body"
refute "eval executed nothing from the body" test -e "$WORK/PWNED_MARKER"

# E2. target and flag combinations
# start_run <label> <the /idd-edit arguments...>: run-start, the command /idd-edit runs first, in a repository of its own
# and with a gh that leaves a trace
mkdir -p "$WORK/e2repo" "$WORK/e2bin"; git_fixture_init "$WORK/e2repo"
printf '#!/bin/sh\n: >"%s/e2-gh-called"\n' "$WORK" >"$WORK/e2bin/gh"; chmod +x "$WORK/e2bin/gh"
start_run() {
  local label="$1"; shift
  (cd "$WORK/e2repo" && PATH="$WORK/e2bin:$PATH" python3 "$HELPER" run-start --default-repo o/r -- "$@") >"$WORK/$label.out" 2>"$WORK/$label.err"
  RC=$?
}
nothing_happened() { # name
  refute "$1: gh is not called, so nothing is fetched or written" test -e "$WORK/e2-gh-called"
  refute "$1: nothing is archived" test -e "$WORK/e2repo/.claude"
}
# spectra-scenario: in-place-correction / Mixed targets refused
run_helper e2a parse-args issue:351 comment:5 --correct --section "## X" --body x --reason r
assert_exit "issue + comment targets → exit 2" 2 "$RC"
start_run e2s issue:351 comment:5 --correct --section "## Expected" --body x
assert_exit "... from run-start as well" 2 "$RC"
nothing_happened "... issue + comment"
run_helper e2b parse-args issue:351 issue:352 --correct --section "## X" --body x --reason r
assert_exit "two issue targets → exit 2" 2 "$RC"
run_helper e2c parse-args comment:1 --correct --scope whole-comment --section "## X" --body x --reason r
assert_exit "--scope and --section together → exit 3" 3 "$RC"

# E3. author gate: own login passes regardless of association; outside issue author refused
export IDD_EDIT_HELPER_TEST_MODE=1 IDD_EDIT_HELPER_GH_USER=kiki830621
printf '{"login":"kiki830621","assoc":"MEMBER"}' >"$WORK/m-member.json"
printf '{"login":"outsider","assoc":"NONE"}' >"$WORK/m-out.json"
# spectra-scenario: in-place-correction / Maintainer's own comment in an organization repository
IDD_EDIT_HELPER_GH_MOCK="$WORK/m-member.json" run_helper e3a validate-target 5805214375 o/r false
assert_exit "MEMBER comment by the authenticated user passes" 0 "$RC"
IDD_EDIT_HELPER_GH_MOCK="$WORK/m-member.json" run_helper e3a2 validate-target 5805214375 o/r false --correct
assert_exit "... for --correct as well" 0 "$RC"
export IDD_EDIT_HELPER_GH_MOCK="$WORK/m-out.json"
run_helper e3b validate-target issue:42 o/r false
assert_exit "issue opened by an outside reporter → exit 4" 4 "$RC"
export IDD_EDIT_HELPER_GH_MOCK="$WORK/m-member.json"
run_helper e3c validate-target issue:42 o/r false
assert_exit "issue opened by the authenticated user passes" 0 "$RC"
unset IDD_EDIT_HELPER_GH_MOCK IDD_EDIT_HELPER_GH_USER

# E4. `---` ends a corrected section; replacement may not introduce managed headings
cat >"$WORK/sep.md" <<'EOF'
## Related
- #347

---

### Linked-Context Siblings Filed
- none

---

## Current Status

**Phase**: x
EOF
printf -- '- #348\n' >"$WORK/r-rel.md"
run_helper e4a check-correction "$WORK/sep.md" "## Related" "$WORK/r-rel.md"
assert_exit "## Related with a separator below is accepted" 0 "$RC"
# spectra-scenario: in-place-correction / Last section before the separator
run_helper e4b section-replace "$WORK/sep.md" "## Related" "$WORK/r-rel.md" --stop-at-rule
assert_exit "section-replace --stop-at-rule succeeds" 0 "$RC"
assert_output_grep "audit block below the separator survives" "### Linked-Context Siblings Filed" "$WORK/e4b.out"
assert_eq "both separators survive" "2" "$(grep -c '^---$' "$WORK/e4b.out")"
assert_eq "... and all from the first one on is as it was" "$(sed -n '/^---$/,$p' "$WORK/sep.md")" "$(sed -n '/^---$/,$p' "$WORK/e4b.out")"
printf -- '- x\n\n## Current Status\n' >"$WORK/r-mg.md"
run_helper e4c check-correction "$WORK/body.md" "## Expected" "$WORK/r-mg.md"
assert_exit "replacement that introduces ## Current Status → exit 6" 6 "$RC"

# E5. verbatim blocks compared as multisets; **Original** label also protected
printf '\n%s (paraphrased)\n\nInterpretation A.\n' "$QUOTE" >"$WORK/v1.md"
run_helper e5a check-correction "$WORK/body.md" "## Problem" "$WORK/v1.md"
assert_exit "text appended to the quote's last line → exit 6" 6 "$RC"
printf '\n%s\n> 「並且要求自動改」\n\nInterpretation A.\n' "$QUOTE" >"$WORK/v2.md"
run_helper e5b check-correction "$WORK/body.md" "## Problem" "$WORK/v2.md"
assert_exit "quote line appended to the block → exit 6" 6 "$RC"
printf '\nsee: %s\n\nInterpretation A.\n' "$QUOTE" >"$WORK/v3.md"
run_helper e5c check-correction "$WORK/body.md" "## Problem" "$WORK/v3.md"
assert_exit "quote turned into a non-blockquote → exit 6" 6 "$RC"
printf '> **Original** (2026-09-24)：\n> 「先不要做 X」\n\nnote\n' >"$WORK/dec.md"
printf '> **Original** (2026-09-24)：\n> 「直接做 X」\n\nnote\n' >"$WORK/dec-new.md"
run_helper e5d check-correction "$WORK/dec.md" - "$WORK/dec-new.md"
assert_exit "decision-template **Original** quote is protected → exit 6" 6 "$RC"

# E6. marker: the date is the local date, as the write uses (round 13; #406)
TZ=Etc/GMT-14 python3 "$HELPER" emit-audit-marker edit mode=correct backup-id=comment-1-20261009T230000Z >"$WORK/e6.out" 2>"$WORK/e6.err"
assert_output_grep "marker date is the local date" "date=\"$(TZ=Etc/GMT-14 date +%Y-%m-%d)\"" "$WORK/e6.out"

# E7. doc contracts for round 2
UPD="$SKILLS/idd-update/SKILL.md"
refute_output_grep "idd-update no longer says Key Decisions are append-only" "Key Decisions 只加不刪" "$UPD"
assert_output_grep "idd-update rebuilds Key Decisions from current comments" "每次重建" "$UPD"
for s in idd-verify idd-diagnose idd-reorganize; do
  refute_output_grep "$s no longer uses the fixed corrections path" ".cache/idd/corrections" "$SKILLS/$s/SKILL.md"
done
# Round 6: the --correct flow moved into the helper; its behavior is exercised
# end to end in scripts/tests/correct-flow (re-read E3, fetch failure E7, …).
assert_output_grep "the run delegates --correct to the correct-apply flow" "_captured(_correct_apply, work, state, attested, shown)" "$HELPER"
assert_output_grep "correct-apply re-reads the target after confirmation" 'return _refused("changed-since-preview")' "$HELPER"
refute_output_grep "idd-edit has no global ISSUE_BODY_TARGET routing" "ISSUE_BODY_TARGET" "$SKILLS/idd-edit/SKILL.md"
assert_output_grep "idd-comment errata self path takes --correction-file" "--correction-file" "$SKILLS/idd-comment/SKILL.md"
refute_output_grep "idd-comment does not declare the in-place-correction category" "(category: in-place-correction)" "$SKILLS/idd-comment/SKILL.md"
assert_output_grep "MANIFESTO lists the 8th category" "in-place-correction" "$PLUGIN/MANIFESTO.md"

# ── F. round 3 (verify #351 round 2) ──────────────────────────────────────
echo "F. round 3"

# F1. a whole-comment correction may not drop a managed region either
printf '## Notes\nwrong\n\n### Clarity Surface(idd-clarify run 2026-10-01T00:00:00Z)\n\n| Type | Source |\n|---|---|\n' >"$WORK/managed-comment.md"
run_helper f1 check-correction "$WORK/managed-comment.md" - "$WORK/r-exp.md"
assert_exit "whole-comment correction that drops managed sections → exit 6" 6 "$RC"
assert_output_grep "whole-comment refusal names the managing skill" "idd-" "$WORK/f1.err"

# F4. a fenced code block does not end a section
cat >"$WORK/fenced.md" <<'EOF'
## Notes
wrong intro

```bash
# a shell comment, not a heading
---
## Current Status
```

wrong tail

## Next
- keep me
EOF
printf 'right text\n' >"$WORK/r-fix.md"
run_helper f4a section-replace "$WORK/fenced.md" "## Notes" "$WORK/r-fix.md" --stop-at-rule
assert_exit "section-replace across a fence succeeds" 0 "$RC"
refute_output_grep "text after the fence is replaced too" "wrong tail" "$WORK/f4a.out"
refute_output_grep "fenced lines are replaced with the section" "a shell comment" "$WORK/f4a.out"
assert_output_grep "the next real heading survives" "## Next" "$WORK/f4a.out"
run_helper f4b check-correction "$WORK/fenced.md" "## Notes" "$WORK/r-fix.md"
# Round 4 reversed this: idd-update finds '## Current Status' by exact line
# match, fenced or not, so the protection scan reads lines the same way.
assert_exit "a '## Current Status' line inside the target is refused even when fenced" 6 "$RC"
# spectra-scenario: in-place-correction / A comment line inside a fence
grep -v '^## Current Status$' "$WORK/fenced.md" >"$WORK/fence.md"
run_helper f4s check-correction "$WORK/fence.md" "## Notes" "$WORK/r-fix.md"
assert_exit "a fence with a comment line and a rule can be corrected" 0 "$RC"
run_helper f4r section-replace "$WORK/fence.md" "## Notes" "$WORK/r-fix.md" --stop-at-rule
assert_eq "... the whole section is replaced and the next one stays" $'## Notes\nright text\n## Next\n- keep me' "$(grep -v '^$' "$WORK/f4r.out")"

# F4 + F7 + F8. compose-correction builds the full new body for preview and write
MARK='<!-- idd:edit mode="correct" backup-id="comment-1-20261016T000000Z" date="2026-10-16" -->'
run_helper f4c compose-correction "$WORK/fenced.md" "## Notes" "$WORK/r-fix.md" "$MARK"
assert_exit "compose-correction succeeds" 0 "$RC"
assert_output_grep "composed body keeps the heading" "## Notes" "$WORK/f4c.out"
assert_output_grep "composed body carries the new text" "right text" "$WORK/f4c.out"
assert_output_grep "composed body ends the section with the marker" "comment-1-20261016T000000Z" "$WORK/f4c.out"
assert_output_grep "composed body keeps the rest of the target" "keep me" "$WORK/f4c.out"

printf '## Notes\nright text\n' >"$WORK/r-dup.md"
run_helper f7a compose-correction "$WORK/fenced.md" "## Notes" "$WORK/r-dup.md" "$MARK"
assert_eq "a replacement that repeats the heading does not duplicate it" "1" "$(grep -c '^## Notes$' "$WORK/f7a.out")"

# spectra-scenario: in-place-correction / Section flag that is not a heading
run_helper f7b parse-args comment:1 --correct --section "Expected" --body x --reason r
assert_exit "--section that is not a heading → exit 2" 2 "$RC"
start_run f7s comment:1 --correct --section "Expected" --body-file "$WORK/r-fix.md"
assert_exit "... from run-start as well" 2 "$RC"
nothing_happened "... not a heading"
start_run f7t comment:1 --correct --section "## Expected" --body-file "$WORK/r-fix.md"
assert_exit "control: the same command with a heading starts a run" 0 "$RC"
require "control: ... and calls gh" test -e "$WORK/e2-gh-called"
run_helper f7c parse-args comment:1 --correct --section "##Expected" --body x --reason r
assert_exit "--section without a space after the hashes → exit 2" 2 "$RC"
run_helper f7d parse-args comment:1 --replace --section "Expected" --body x --reason r
assert_exit "--replace --section that is not a heading → exit 2" 2 "$RC"

OLDMARK='<!-- idd:edit mode="correct" backup-id="comment-1-20261001T000000Z" date="2026-10-01" -->'
printf '## Notes\nfirst fix\n\n%s\n\n## Next\n- keep me\n' "$OLDMARK" >"$WORK/recorrected.md"
# spectra-scenario: in-place-correction / Second correction of the same section
run_helper f8 compose-correction "$WORK/recorrected.md" "## Notes" "$WORK/r-fix.md" "$MARK"
assert_output_grep "re-correcting keeps the earlier marker" "comment-1-20261001T000000Z" "$WORK/f8.out"
assert_output_grep "re-correcting adds the new marker" "comment-1-20261016T000000Z" "$WORK/f8.out"
assert_eq "the new marker is the last line of the section" "$MARK" \
  "$(awk '/^## Next/{exit} NF{last=$0} END{print last}' "$WORK/f8.out")"
assert_eq "... and the earlier one stands before it" "$OLDMARK" \
  "$(awk '/^## Next/{exit} NF{before=last; last=$0} END{print before}' "$WORK/f8.out")"
printf 'whole\n\n%s\n' "$OLDMARK" >"$WORK/whole-old.md"
run_helper f8b compose-correction "$WORK/whole-old.md" - "$WORK/r-fix.md" "$MARK"
assert_output_grep "whole-comment re-correction keeps the earlier marker" "comment-1-20261001T000000Z" "$WORK/f8b.out"

# F6. --correct refuses a bot's comment; other modes keep the bot pass
printf '%s' '{"login":"coderabbitai[bot]","assoc":"NONE"}' >"$WORK/m-bot.json"
export IDD_EDIT_HELPER_TEST_MODE=1 IDD_EDIT_HELPER_GH_USER=kiki830621 IDD_EDIT_HELPER_GH_MOCK="$WORK/m-bot.json"
run_helper f6a validate-target 900 o/r false --correct
assert_exit "--correct on a bot comment → exit 4" 4 "$RC"
assert_output_grep "bot refusal says to propose an errata comment" "errata" "$WORK/f6a.err"
run_helper f6b validate-target 900 o/r false
assert_exit "--replace on a bot comment still passes" 0 "$RC"
printf '%s' '{"login":"someone-else","assoc":"CONTRIBUTOR"}' >"$WORK/m-other.json"
IDD_EDIT_HELPER_GH_MOCK="$WORK/m-other.json" run_helper f6c validate-target 902 o/r false --correct
assert_exit "--correct on another user's comment → exit 4" 4 "$RC"
refute_output_grep "a --correct refusal does not suggest the override it rejects" "override-user-content" "$WORK/f6c.err"
assert_output_grep "a --correct refusal points to errata" "errata" "$WORK/f6c.err"
unset IDD_EDIT_HELPER_GH_MOCK IDD_EDIT_HELPER_GH_USER

# F6b. a verify report is not corrected in place, whoever wrote it (#538): close-stage.py reads only a report that was
# not edited after it was posted, so a corrected sentence would cost a whole round of verify.
# spectra-scenario: in-place-correction / A sentence of the run's own verify report is wrong / which comments --correct takes for a verify report
own_says() { # comment id, body → the exit status of the gate for the user's own comment with that text
  python3 -c 'import json,sys; json.dump({"login": "kiki830621", "assoc": "OWNER", "body": sys.argv[1]}, open(sys.argv[2], "w"))' "$2" "$WORK/m-vr.json"
  IDD_EDIT_HELPER_TEST_MODE=1 IDD_EDIT_HELPER_GH_USER=kiki830621 IDD_EDIT_HELPER_GH_MOCK="$WORK/m-vr.json" run_helper vr validate-target "$1" o/r false "${3-}"
  echo "$RC"
}
MARKER='<!-- idd:comment type=verify -->'
for b in '## Verify: #42' $'## Verify: #42\n\n### Engine\n6-AI' $'\n\n## Verify: #42 (round 2)' "$MARKER"$'\n## Verify: #42' $'## Verify: #42\r\nx'; do
  assert_eq "--correct on your own verify report → exit 4: $(printf '%q' "$b")" 4 "$(own_says 910 "$b" --correct)"
done
assert_output_grep "... the refusal points to an errata comment" "/idd-comment --type errata" "$WORK/vr.err"
assert_output_grep "... and says why" "edited after it was posted" "$WORK/vr.err"
for b in '## Diagnosis' $'## Implementation Complete\n\n## Verify: #42' '## Verify (via PR #7)' '## Verification: #42' '> ## Verify: #42' 'Verify: #42' ''; do
  assert_eq "--correct on your own other comment passes: $(printf '%q' "$b")" 0 "$(own_says 911 "$b" --correct)"
done
assert_eq "the other modes are as before" 0 "$(own_says 912 '## Verify: #42' '')"
assert_eq "an issue body is no report" 0 "$(own_says issue:42 '## Verify: #42' --correct)"
for f in "$SKILLS/idd-comment/SKILL.md" "$SKILLS/idd-edit/SKILL.md" "$SKILLS/idd-all/SKILL.md" "$PLUGIN/rules/append-vs-modify.md" "$PLUGIN/rules/issue-write-back.md"; do
  assert_output_grep "${f#"$PLUGIN"/} says that a verify report is not corrected in place" "#538" "$f"
done
for f in idd-verify idd-diagnose idd-reorganize; do   # the skills that write the Proposed Corrections offer the errata there too
  assert_output_grep "$f proposes an errata, not --correct, for a verify report" \
    '或目標是 verify 報告（第一行是 `## Verify: #N`，自己貼的也算，#538）→' "$SKILLS/$f/SKILL.md"
done

# F13. test mode never calls the real gh for the current user
FAKEBIN="$WORK/fakebin"; mkdir -p "$FAKEBIN"
printf '#!/bin/sh\necho called >"%s/gh-called"\necho kiki830621\n' "$WORK" >"$FAKEBIN/gh"; chmod +x "$FAKEBIN/gh"
printf '%s' '{"login":"kiki830621","assoc":"MEMBER"}' >"$WORK/m-me.json"
IDD_EDIT_HELPER_GH_MOCK="$WORK/m-me.json" PATH="$FAKEBIN:$PATH" run_helper f13 validate-target 901 o/r false
refute "test mode without IDD_EDIT_HELPER_GH_USER does not run gh" test -e "$WORK/gh-called"
assert_exit "unknown current user in test mode → not treated as own content" 4 "$RC"
unset IDD_EDIT_HELPER_TEST_MODE

# F14. a value starting with '=' survives eval under zsh
run_helper f14 parse-args comment:1 --correct --scope whole-comment --body x --reason "=echo"
assert_output_grep "a leading '=' is escaped" 'REASON=\=echo' "$WORK/f14.out"
if command -v zsh >/dev/null 2>&1; then
  assert_eq "zsh eval keeps the literal value" "=echo" \
    "$(zsh -c 'eval "$(cat "$1")"; print -r -- "$REASON"' _ "$WORK/f14.out" 2>/dev/null)"
fi

# F2 + F11. skill contract: fetch failures and declines have their own buckets
EDIT_SKILL="$SKILLS/idd-edit/SKILL.md"
assert_output_grep "prepare checks the fetch" '_edit_refused(real, target, "fetch-failed")' "$HELPER"
require "both --correct fetches refuse as fetch-failed (prepare and apply)" \
  test "$(grep -c '_refused("fetch-failed"' "$HELPER")" -ge 2
assert_output_grep "a missing section has its own refusal reason" "section-not-found" "$EDIT_SKILL"
assert_output_grep "a declined preview cleans up and is reported" "declined" "$EDIT_SKILL"
assert_output_grep "the preview shows the composed full text" '用 Read 工具讀 `PREVIEW=` 那一行的路徑：`--correct` **完整**顯示' "$EDIT_SKILL"
assert_output_grep "the preview shows the diff" '用 Read 工具讀 `DIFF=` 那一行的路徑並完整顯示' "$EDIT_SKILL"
assert_output_grep "validate-target receives the mode" 'repo, meta["override"], meta["mode"]])' "$HELPER"

# F5 / F9 / F10 / F12. doc contracts
assert_output_grep "idd-comment errata routing asks with --correct, so a bot goes to errata" \
  "validate-target '<TARGET_COMMENT>' '<REPO>' false --correct" "$SKILLS/idd-comment/SKILL.md"
refute_output_grep "no skill still says OWNER, a bot, or you are correctable" "OWNER、bot" "$SKILLS/idd-comment/SKILL.md"
assert_output_grep "idd-edit says the archive lives in one clone" "那份 clone" "$EDIT_SKILL"
assert_output_grep "idd-edit says to chmod the archive back" "chmod 000" "$EDIT_SKILL"
assert_output_grep "idd-issue multi-finding routes wrong body content to --correct" "--correct --section" "$SKILLS/idd-issue/SKILL.md"
assert_output_grep "README lists the archive read guard hook" "archive-read-guard" "$PLUGIN/README.md"
assert_output_grep "idd-update leaves out decisions an errata overturned" "type=errata" "$SKILLS/idd-update/SKILL.md"
assert_output_grep "idd-reorganize separates superseded judgments from wrong statements" "判斷被後來的資訊推翻" "$SKILLS/idd-reorganize/SKILL.md"

# ── G. round 4 (verify #351 round 3) ──────────────────────────────────────
echo "G. round 4"

# G1. an unclosed fence: in the original target, or opened by the replacement
cat >"$WORK/unclosed.md" <<'EOF'
## Expected
wrong text
```bash
echo oops

---

## Current Status

**Phase**: diagnosed
EOF
run_helper g1a check-correction "$WORK/unclosed.md" "## Expected" "$WORK/r-fix.md"
assert_exit "an unclosed fence that swallows ## Current Status → exit 6" 6 "$RC"

printf '## Expected\nwrong\n\n## Actual\nx\n\n---\n\n## Current Status\n\n**Phase**: diagnosed\n' >"$WORK/plain.md"
printf 'fixed:\n```bash\necho hi\n' >"$WORK/r-open.md"
run_helper g1b compose-correction "$WORK/plain.md" "## Expected" "$WORK/r-open.md" "$MARK"
assert_exit "a replacement that leaves a fence open → exit 6" 6 "$RC"
assert_output_grep "the refusal says the block is left open" "open" "$WORK/g1b.err"

printf '## Notes\nwrong\n<!--\n## hidden\n-->\nmore wrong\n\n## Next\n- keep me\n' >"$WORK/htmlc.md"
# spectra-scenario: in-place-correction / A heading inside an HTML comment
run_helper g1c section-replace "$WORK/htmlc.md" "## Notes" "$WORK/r-fix.md" --stop-at-rule
refute_output_grep "a heading inside an HTML comment does not end the section" "more wrong" "$WORK/g1c.out"
assert_output_grep "the real next heading survives" "## Next" "$WORK/g1c.out"
refute_output_grep "no orphan comment terminator is left" "-->" "$WORK/g1c.out"

# Round 6: sections are delimited by ATX headings and thematic breaks only;
# --replace replaces through a setext heading as it always did, and
# check-correction refuses a range that holds one (verify #351 round 5).
printf '## Notes\nwrong\n\nSub title\n---\nkeep sub\n\n## Next\n' >"$WORK/setext.md"
run_helper g1d section-replace "$WORK/setext.md" "## Notes" "$WORK/r-fix.md"
refute_output_grep "--replace replaces through a setext heading" "Sub title" "$WORK/g1d.out"
assert_output_grep "the next ATX heading stays" "## Next" "$WORK/g1d.out"
run_helper g1e check-correction "$WORK/setext.md" "## Notes" "$WORK/r-fix.md"
assert_exit "--correct refuses a range with a setext heading" 6 "$RC"
printf '## A\nfirst\n\n## A\nsecond\n' >"$WORK/dup.md"
run_helper g1f section-replace "$WORK/dup.md" "## A" "$WORK/r-fix.md"
assert_exit "section-replace refuses a repeated heading" 9 "$RC"

# G2. NUL and control characters never reach eval unquoted
printf 'x\000;touch %s/PWNED' "$WORK" >"$WORK/nul.md"
# spectra-scenario: in-place-correction / NUL byte in a body file
run_helper g2a parse-args comment:1 --correct --scope whole-comment --body-file "$WORK/nul.md" --reason r
assert_exit "a body file with a NUL byte → exit 5" 5 "$RC"
( cd "$WORK" && eval "$(cat "$WORK/g2a.out")" ) 2>/dev/null
refute "... and a caller that evaluates the output runs nothing from the file" test -e "$WORK/PWNED"
run_helper g2b parse-args comment:1 --correct --scope whole-comment --body "$(printf 'a\001b')" --reason r
assert_output_grep "a control character goes through ANSI-C quoting" "BODY_INPUT=\$'a\\x01b'" "$WORK/g2b.out"

# G3. every '=' is escaped (zsh expands '=cmd' after ':' too)
run_helper g3 parse-args comment:1 --correct --scope whole-comment --body 'a:=ls' --reason r
assert_output_grep "an '=' after ':' is escaped" 'BODY_INPUT=a:\=ls' "$WORK/g3.out"
if command -v zsh >/dev/null 2>&1; then
  assert_eq "zsh eval keeps 'a:=ls'" "a:=ls" \
    "$(zsh -c 'eval "$(cat "$1")"; print -r -- "$BODY_INPUT"' _ "$WORK/g3.out" 2>/dev/null)"
fi

# G4. a subsection of Clarity Surface is managed too
printf '## Related\n- #1\n\n### Clarity Surface(idd-clarify run 2026-10-01T00:00:00Z)\n\n#### Pending\n- a question\n' >"$WORK/nested-cs.md"
run_helper g4 check-correction "$WORK/nested-cs.md" "#### Pending" "$WORK/r-fix.md"
assert_exit "a heading nested under Clarity Surface → exit 6" 6 "$RC"
assert_output_grep "the refusal names idd-clarify" "idd-clarify" "$WORK/g4.err"

# G5. a line right after the Original text quotation would join it (lazy continuation)
printf '%s\nnew interpretation\n' "$QUOTE" >"$WORK/r-lazy.md"
run_helper g5 check-correction "$WORK/body.md" "## Problem" "$WORK/r-lazy.md"
assert_exit "text glued to the quotation → exit 6" 6 "$RC"

# G6. --correct needs replacement text
run_helper g6 parse-args comment:1 --correct --scope whole-comment --reason r
assert_exit "--correct without --body or --body-file → exit 2" 2 "$RC"

# G7. identity markers other skills look for survive a whole-comment correction
printf '## Diagnosis\n### Root Cause\nwrong\n\n<!-- idd:comment type=errata date=2026-10-01 target-comment=99 -->\n' >"$WORK/diag.md"
run_helper g7a check-correction "$WORK/diag.md" - "$WORK/r-fix.md"
assert_exit "dropping the comment's ## Diagnosis heading → exit 6" 6 "$RC"
printf '## Diagnosis\n### Root Cause\nright\n' >"$WORK/r-diag.md"
run_helper g7b check-correction "$WORK/diag.md" - "$WORK/r-diag.md"
assert_exit "keeping the heading passes" 0 "$RC"
run_helper g7c compose-correction "$WORK/diag.md" - "$WORK/r-diag.md" "$MARK"
assert_output_grep "the idd:comment marker is carried forward" "target-comment=99" "$WORK/g7c.out"

# G8. markers are not duplicated, and every idd:edit marker is kept
printf 'fixed\n\n%s\n' "$OLDMARK" >"$WORK/r-withmark.md"
run_helper g8 compose-correction "$WORK/recorrected.md" "## Notes" "$WORK/r-withmark.md" "$MARK"
assert_eq "an earlier marker copied into the replacement appears once" "1" "$(grep -c 'comment-1-20261001T000000Z' "$WORK/g8.out")"
printf '## Notes\nold\n\n<!-- idd:edit mode="replace" section="## Notes" date="2026-09-01" -->\n\n## Next\n' >"$WORK/replaced.md"
run_helper g8b compose-correction "$WORK/replaced.md" "## Notes" "$WORK/r-fix.md" "$MARK"
assert_output_grep "an earlier replace marker is kept" 'mode="replace"' "$WORK/g8b.out"

# G9. a missing or different Markdown parser has its own exit code
mkdir -p "$WORK/fakemd/markdown_it"
printf '__version__ = "0.0.1"\nclass MarkdownIt:\n    pass\n' >"$WORK/fakemd/markdown_it/__init__.py"
PYTHONPATH="$WORK/fakemd" run_helper g9 section-replace "$WORK/body.md" "## Expected" "$WORK/r-fix.md"
assert_exit "a different markdown-it-py version → exit 8" 8 "$RC"

# G10. validate-target: --correct ignores override; an unknown gh user is not a verdict
printf '%s' '{"login":"someone-else","assoc":"CONTRIBUTOR"}' >"$WORK/m-other2.json"
export IDD_EDIT_HELPER_TEST_MODE=1 IDD_EDIT_HELPER_GH_MOCK="$WORK/m-other2.json" IDD_EDIT_HELPER_GH_USER=kiki830621
run_helper g10a validate-target 903 o/r true --correct
assert_exit "--correct with override true still refuses another user's comment" 4 "$RC"
unset IDD_EDIT_HELPER_GH_USER
run_helper g10b validate-target 903 o/r false --correct
assert_exit "--correct when the gh user cannot be determined → exit 1" 1 "$RC"
assert_output_grep "the error says the gh user is unknown" "gh user" "$WORK/g10b.err"
unset IDD_EDIT_HELPER_TEST_MODE IDD_EDIT_HELPER_GH_MOCK

# G11. existing-mentions lists the logins the target already mentions
printf 'Thanks @alice and `@bob`, mail user@host.\n' >"$WORK/mentions.md"
run_helper g11 existing-mentions "$WORK/mentions.md"
assert_eq "only the live mention is listed" "alice" "$(cat "$WORK/g11.out")"
PYTHONPATH="$WORK/fakemd" run_helper g11b existing-mentions "$WORK/mentions.md"
assert_eq "the python3 that runs it has another version of the parser: the one on PATH that has the pinned one lists them (#580)" "0|alice" "$RC|$(cat "$WORK/g11b.out")"

# G12. skill contracts
assert_output_grep "correct-prepare runs the egress check before anything is archived" '_egress(["check", "--body-file", preview' "$HELPER"
assert_output_grep "existing mentions are attested at the write" '+ _mention_args(st["mentions"])' "$HELPER"
assert_output_grep "--replace checks section-replace's exit code" '"section-ambiguous"}.get(src, "section-not-found")' "$HELPER"
assert_output_grep "a staging failure is recorded, not fatal" '_edit_refused(real, target, "stage-failed", pick)' "$HELPER"
assert_output_grep "working copies live in a private per-run directory" 'tempfile.mkdtemp(prefix=RUN_PREFIX)' "$HELPER"
assert_output_grep "the written body is compared with the preview" '_edit_refused(real, target, "differs-from-preview")' "$HELPER"
assert_output_grep "a run where something was declined exits 9" 'if count["declined"]:' "$HELPER"
refute_output_grep "the SKILL evals nothing any more" 'eval "' "$EDIT_SKILL"
assert_output_grep "idd-comment falls back to an errata comment when idd-edit refuses" "改貼 errata" "$SKILLS/idd-comment/SKILL.md"

# ── H. round 5 (verify #351 round 4) ──────────────────────────────────────
echo "H. round 5"

# H1. the SKILL's working directory is one archive --from-file accepts, even
#     where TMPDIR is under /var (macOS) — executed, not just grepped
#     (round 9: the SKILL no longer makes its own directory; the helper's
#     run directory sits in the same place, so the idiom is tested directly)
H1REPO="$WORK/h1repo"; mkdir -p "$H1REPO"; git_fixture_init "$H1REPO"
TMPDIR_SAVE="${TMPDIR-}"; export TMPDIR=/var/tmp; WORK_DIR="$(git_fixture_mktemp "${TMPDIR:-/tmp}/idd-edit-XXXXXX")" || exit 1
printf 'old text\n' >"$WORK_DIR/comment-1-abc"
(cd "$H1REPO" && IDD_EDIT_HELPER_TEST_MODE=1 IDD_EDIT_HELPER_NOW=2026-10-16T00:00:00Z python3 "$HELPER" archive comment 1 --from-file "$WORK_DIR/comment-1-abc" --repo o/r) >"$WORK/h1.out" 2>"$WORK/h1.err"
assert_exit "archive accepts a working copy from the SKILL's own working directory" 0 "$?"
chmod -R u+rwx "$H1REPO" 2>/dev/null; rm -rf "$WORK_DIR"
# the gate still refuses real system files while it accepts the user's temp dir
printf 'x\n' >"/var/tmp/idd-edit-gate-$$"
run_helper h1b parse-args comment:1 --correct --scope whole-comment --body-file "/var/tmp/idd-edit-gate-$$" --reason r
assert_exit "a body file under the user's temp directory is accepted" 0 "$RC"
rm -f "/var/tmp/idd-edit-gate-$$"
run_helper h1c parse-args comment:1 --correct --scope whole-comment --body-file /etc/hosts --reason r
assert_exit "/etc/hosts is still refused" 5 "$RC"
if [ -n "$TMPDIR_SAVE" ]; then export TMPDIR="$TMPDIR_SAVE"; else unset TMPDIR; fi

# H2/H3. skill contracts: a failed write is a refusal; exit codes do not overlap
assert_output_grep "a failed PATCH is recorded in its own bucket" '_record(real, target, "write-failed"' "$HELPER"
assert_output_grep "a failed write makes the run exit 4" 'if refused or count["write-failed"]:' "$HELPER"
assert_output_grep "unverified writes exit 7" 'if count["unverified"]:' "$HELPER"
assert_output_grep "idd-comment reads exit 9 as declined" "| 9 |" "$SKILLS/idd-comment/SKILL.md"
assert_output_grep "idd-comment reads exit 7 as written but unconfirmed" "| 7 |" "$SKILLS/idd-comment/SKILL.md"
assert_output_grep "--last reads every page of comments" '"--paginate", "--jq", ".[-1].id"' "$HELPER"

# H5. a marker inside a fenced example is not a live marker
printf '## Notes\nwrong\n\n```md\n<!-- idd:comment type=errata date=2026-01-01 target-comment=5 -->\n```\n\n<!-- idd:comment type=errata date=2026-10-01 target-comment=7 -->\n\n## Next\n' >"$WORK/fenced-marker.md"
run_helper h5a compose-correction "$WORK/fenced-marker.md" "## Notes" "$WORK/r-fix.md" "$MARK"
refute_output_grep "a fenced example marker is not carried out of its fence" "target-comment=5" "$WORK/h5a.out"
assert_output_grep "the live marker is carried" "target-comment=7" "$WORK/h5a.out"
printf 'fixed\n\n```md\n<!-- idd:comment type=errata date=2026-10-01 target-comment=7 -->\n```\n' >"$WORK/r-fencedcopy.md"
run_helper h5b compose-correction "$WORK/fenced-marker.md" "## Notes" "$WORK/r-fencedcopy.md" "$MARK"
assert_eq "a fenced copy in the replacement does not swallow the live marker" "2" "$(grep -c 'target-comment=7' "$WORK/h5b.out")"

# H7. a comment whose first line is a marker (dashboard)
printf '<!-- idd:dashboard -->\n## For Reviewer\nwrong\n' >"$WORK/dash.md"
run_helper h7a check-correction "$WORK/dash.md" - "$WORK/r-fix.md"
assert_exit "dropping the heading under a leading marker → exit 6" 6 "$RC"
printf '## For Reviewer\nright\n' >"$WORK/r-dash.md"
run_helper h7b compose-correction "$WORK/dash.md" - "$WORK/r-dash.md" "$MARK"
assert_eq "the leading marker stays on line 1" "<!-- idd:dashboard -->" "$(head -1 "$WORK/h7b.out")"

# H8. GFM tables are parsed as tables
printf '### Root cause\n| a | b |\n|---|---|\n| 1 | 2 |\n---\n\n### Strategy\nkeep\n' >"$WORK/table.md"
run_helper h8 section-replace "$WORK/table.md" "### Root cause" "$WORK/r-fix.md"
refute_output_grep "the table under the heading is replaced" "| 1 | 2 |" "$WORK/h8.out"
assert_output_grep "the next section survives" "### Strategy" "$WORK/h8.out"

# H10. an Original text quotation may not be hidden in an HTML comment or a fence
printf '<!--\n\n%s\n\n-->\n\nnew interpretation\n' "$QUOTE" >"$WORK/r-hidden.md"
run_helper h10a check-correction "$WORK/body.md" "## Problem" "$WORK/r-hidden.md"
assert_exit "a quotation moved into an HTML comment → exit 6" 6 "$RC"
printf '```\n\n%s\n\n```\n\nnew interpretation\n' "$QUOTE" >"$WORK/r-fencedq.md"
run_helper h10b check-correction "$WORK/body.md" "## Problem" "$WORK/r-fencedq.md"
assert_exit "a quotation moved into a fence → exit 6" 6 "$RC"

# H11. non-ASCII bytes are emitted as escapes (no locale-dependent trail bytes)
run_helper h11 parse-args comment:1 --correct --scope whole-comment --body '許;x' --reason r
assert_output_grep "non-ASCII goes through ANSI-C byte escapes" "BODY_INPUT=\$'\\xe8\\xa8\\xb1;x'" "$WORK/h11.out"
if command -v zsh >/dev/null 2>&1; then
  assert_eq "zsh eval restores the text" "許;x" "$(zsh -c 'eval "$(cat "$1")"; print -r -- "$BODY_INPUT"' _ "$WORK/h11.out" 2>/dev/null)"
fi

# H12. ## Current Status owns the rest of the body
printf '## Problem\nx\n\n## Current Status\n\n**Phase**: diagnosed\n\n# Notes\nwrong\n' >"$WORK/cs-tail.md"
run_helper h12 check-correction "$WORK/cs-tail.md" "# Notes" "$WORK/r-fix.md"
assert_exit "a heading after ## Current Status is still idd-update's" 6 "$RC"

# H16. smaller gaps
run_helper h16a parse-args comment:1 --correct --scope whole-comment --body '   ' --reason r
assert_exit "--correct with whitespace-only text → exit 2" 2 "$RC"
run_helper h16b parse-args --correct --scope whole-comment --body x --reason r
assert_exit "no target → exit 2" 2 "$RC"
printf 'fixed\n\n## Other\nmore\n' >"$WORK/r-split.md"
run_helper h16c check-correction "$WORK/body.md" "## Expected" "$WORK/r-split.md"
assert_exit "a replacement that adds a same-level heading → exit 6" 6 "$RC"
printf 'fixed\n\n---\n\nmore\n' >"$WORK/r-hr.md"
run_helper h16d check-correction "$WORK/body.md" "## Expected" "$WORK/r-hr.md"
assert_exit "a replacement that adds a thematic break → exit 6" 6 "$RC"
printf 'fixed\n## Current Status (old)\n' >"$WORK/r-csprefix.md"
run_helper h16e check-correction "$WORK/body.md" "## Expected" "$WORK/r-csprefix.md"
assert_exit "a replacement that adds a Current Status variant → exit 6" 6 "$RC"

# H17. author-unknown only for --correct; idd-comment fallbacks
assert_output_grep "--correct goes straight to correct-prepare (it gates the author after reading)" 'rc, out = _captured(_correct_prepare_text, target, kind, num' "$HELPER"
run_helper h17t parse-args 'comment:1' '#許' --append --body x --reason r
refute_output_grep "TARGETS never carry raw non-ASCII" "許" "$WORK/h17t.out"
assert_output_grep "idd-comment posts errata when the author cannot be determined" "| 無法判定 | 把 stderr 的原因告訴使用者，改貼 errata" "$SKILLS/idd-comment/SKILL.md"

# R8 (verify #351 round 6): a refused correction file is never summarised in public
assert_output_grep "idd-comment does not read a correction file idd-edit refused" '**不貼、也不讀那個檔案**' "$SKILLS/idd-comment/SKILL.md"
refute_output_grep "exit 5 no longer routes to a summary of the file" '| 4、2、3、5（或其他非 0） |' "$SKILLS/idd-comment/SKILL.md"

# R10 (verify #351 round 10, Codex)
# R10.1 a quotation inside the replaced region keeps its own bytes: the check
# compares quotations with line endings normalised, so a CRLF quotation copied
# into an LF replacement passes it, and compose must write the original back
python3 - "$WORK" <<'PYX'
import sys
w = sys.argv[1]
open(w + "/crlf-quote.md", "wb").write(b"## Notes\r\n> **Original text**: keep me\r\n> second\r\n\r\nwrong\r\n\r\n## Next\r\nx\r\n")
open(w + "/r-crlf-quote.md", "wb").write(b"> **Original text**: keep me\n> second\n\nright\n")
open(w + "/crlf-whole.md", "wb").write(b"> **Original text**: q\r\n\r\nwrong\r\n")
open(w + "/r-crlf-whole.md", "wb").write(b"> **Original text**: q\n\nright\n")
PYX
bytes_in() { python3 -c 'import sys,ast;print(ast.literal_eval(sys.argv[2]) in open(sys.argv[1],"rb").read())' "$1" "$2"; }
run_helper r101a check-correction "$WORK/crlf-quote.md" "## Notes" "$WORK/r-crlf-quote.md"
assert_exit "an LF copy of a CRLF quotation passes the check" 0 "$RC"
run_helper r101b compose-correction "$WORK/crlf-quote.md" "## Notes" "$WORK/r-crlf-quote.md" "$MARK"
assert_exit "and composes" 0 "$RC"
assert_eq "the quotation is written with its own CRLF bytes" "True" "$(bytes_in "$WORK/r101b.out" 'b"\r\n> **Original text**: keep me\r\n> second\r\n\nright\n"')"
run_helper r101c compose-correction "$WORK/crlf-whole.md" - "$WORK/r-crlf-whole.md" "$MARK"
assert_exit "a whole-comment correction composes" 0 "$RC"
assert_eq "and keeps the quotation's CRLF too" "True" "$(bytes_in "$WORK/r101c.out" 'b"> **Original text**: q\r\n\nright\n"')"

# R10.2 a kept marker moved into an HTML block no longer stands as a marker, so
# it does not stand in for the live one: the live one is carried
printf '## Notes\nwrong\n\n<!-- idd:comment type=errata date=2026-10-01 target-comment=7 -->\n\n## Next\nx\n' >"$WORK/html-marker.md"
printf 'fixed\n\n<script>\n<!-- idd:comment type=errata date=2026-10-01 target-comment=7 -->\n</script>\n' >"$WORK/r-script.md"
run_helper r102a compose-correction "$WORK/html-marker.md" "## Notes" "$WORK/r-script.md" "$MARK"
assert_exit "a marker moved into a script block composes" 0 "$RC"
assert_eq "the live marker is carried as its own block" "True" "$(bytes_in "$WORK/r102a.out" 'b"</script>\n\n<!-- idd:comment type=errata date=2026-10-01 target-comment=7 -->\n<!-- idd:edit"')"
printf 'fixed\n<div>\n<!-- idd:comment type=errata date=2026-10-01 target-comment=7 -->\n</div>\n' >"$WORK/r-div.md"
run_helper r102b compose-correction "$WORK/html-marker.md" "## Notes" "$WORK/r-div.md" "$MARK"
assert_eq "inside a div block too" "True" "$(bytes_in "$WORK/r102b.out" 'b"</div>\n\n<!-- idd:comment type=errata date=2026-10-01 target-comment=7 -->\n<!-- idd:edit"')"
printf 'fixed\n\n<!-- idd:comment type=errata date=2026-10-01 target-comment=7 -->\n' >"$WORK/r-own.md"
run_helper r102c compose-correction "$WORK/html-marker.md" "## Notes" "$WORK/r-own.md" "$MARK"
assert_eq "a marker kept as its own block is not written twice" "1" "$(grep -c 'target-comment=7' "$WORK/r102c.out")"

# R11 (verify #351 round 11): a CR-only quotation falls back to LF, so the blank
# line after it survives and the new text does not join the quotation
python3 - "$WORK" <<'PYX'
import sys
open(sys.argv[1] + "/cr-quote.md", "wb").write(b"## Notes\r> **Original text**: keep me\r\rwrong\r\r## Next\rx")
open(sys.argv[1] + "/r-cr-quote.md", "wb").write(b"> **Original text**: keep me\n\nright\n")
PYX
run_helper r111 compose-correction "$WORK/cr-quote.md" "## Notes" "$WORK/r-cr-quote.md" "$MARK"
assert_eq "the blank line after a CR-only quotation survives" "True" "$(bytes_in "$WORK/r111.out" 'b"keep me\n\nright\n"')"

assert_output_grep "idd-comment errata passes --note" "--note" "$(awk '/^#### Template: `errata`/{f=1} f&&/^#### Template: /&&!/errata/{exit} f' "$SKILLS/idd-comment/SKILL.md" > "$WORK/errata-tpl.md"; echo "$WORK/errata-tpl.md")"

refute_output_grep "idd-comment no longer promises a confirmation for --correct" "預覽與確認後就地取代" "$SKILLS/idd-comment/SKILL.md"
refute_output_grep "idd-edit archives at apply, not after a confirmation" "--correct\` 確認後歸檔" "$SKILLS/idd-edit/SKILL.md"
refute_output_grep "the catalog no longer promises a confirmation" "\`--correct\` 確認後就地取代" "$SKILLS/../CLAUDE.md"

# ── I. <details> (#409) ────────────────────────────────────────────────────
# A <details> element does not change how the lines after it parse, so the
# parse-based checks did not see it; rendered, one left open folds everything
# after it, ## Current Status included, into a collapsed region, and a pair
# around an Original text quotation hides the quotation.
# spec-example: in-place-correction / <details> in a correction
echo "I. <details> (#409)"
cat >"$WORK/fold.md" <<'EOF'
## Problem

> **Original text**:
> 「the quoted source」
> — Source: a conversation

Interpretation A.

## Expected
- old expectation

---

## Current Status

**Phase**: diagnosed
EOF
printf 'new expected\n\n<details><summary>more</summary>\n\ninner\n' >"$WORK/r-det-open.md"
run_helper i1 compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-det-open.md" "$MARK"
assert_exit "a replacement that leaves <details> open before ## Current Status → exit 6" 6 "$RC"
assert_output_grep "the refusal names <details>" "<details>" "$WORK/i1.err"
run_helper i1c check-correction "$WORK/fold.md" "## Expected" "$WORK/r-det-open.md"
assert_exit "check-correction alone still accepts it (no quotation is involved)" 0 "$RC"
printf 'new expected\n\n<details><summary>more</summary>\n\ninner\n\n</details>\n' >"$WORK/r-det-pair.md"
run_helper i2 compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-det-pair.md" "$MARK"
assert_exit "a closed <details> pair around new text is accepted" 0 "$RC"
assert_output_grep "and the pair is written" "</details>" "$WORK/i2.out"

printf '<details><summary>q</summary>\n\n%s\n\n</details>\n\nInterpretation B.\n' "$QUOTE" >"$WORK/r-det-quote.md"
run_helper i3 check-correction "$WORK/fold.md" "## Problem" "$WORK/r-det-quote.md"
assert_exit "a closed <details> pair around the unchanged quotation → exit 6" 6 "$RC"
assert_output_grep "the refusal says the quotation no longer shows" "<details>" "$WORK/i3.err"
printf 'Interpretation B.\n\n<details><summary>q</summary>\n\n%s\n' "$QUOTE" >"$WORK/r-det-quote-open.md"
run_helper i3b check-correction "$WORK/fold.md" "## Problem" "$WORK/r-det-quote-open.md"
assert_exit "an open <details> before the unchanged quotation → exit 6" 6 "$RC"
printf '%s\n\n<details><summary>q</summary>\n\nInterpretation B.\n\n</details>\n' "$QUOTE" >"$WORK/r-det-after.md"
run_helper i3c check-correction "$WORK/fold.md" "## Problem" "$WORK/r-det-after.md"
assert_exit "a closed pair after the quotation, around new text, is accepted" 0 "$RC"

# the original already kept the quotation folded: keeping it so is no change
printf '## Problem\n\n<details><summary>q</summary>\n\n%s\n\n</details>\n\nInterpretation A.\n\n## Expected\nx\n' "$QUOTE" >"$WORK/fold-orig.md"
printf '<details><summary>q</summary>\n\n%s\n\n</details>\n\nInterpretation B.\n' "$QUOTE" >"$WORK/r-fold-keep.md"
run_helper i4 check-correction "$WORK/fold-orig.md" "## Problem" "$WORK/r-fold-keep.md"
assert_exit "a quotation the original kept in <details> may stay there" 0 "$RC"
run_helper i4c compose-correction "$WORK/fold-orig.md" "## Problem" "$WORK/r-fold-keep.md" "$MARK"
assert_exit "and it composes" 0 "$RC"

# a </details> in the region closes an element opened above it
printf '## Intro\n\n<details><summary>long</summary>\n\n## Notes\nwrong\n\n</details>\n\n## Next\nkeep\n' >"$WORK/fold-outer.md"
printf 'right\n' >"$WORK/r-drop-close.md"
run_helper i5 compose-correction "$WORK/fold-outer.md" "## Notes" "$WORK/r-drop-close.md" "$MARK"
assert_exit "a replacement that drops the </details> of an element opened above the section → exit 6" 6 "$RC"
printf 'right\n\n</details>\n' >"$WORK/r-keep-close.md"
run_helper i5b compose-correction "$WORK/fold-outer.md" "## Notes" "$WORK/r-keep-close.md" "$MARK"
assert_exit "one that keeps it is accepted" 0 "$RC"

# forms of the tag
printf 'new\n\n<DETAILS open>\n\ninner\n' >"$WORK/r-det-upper.md"
run_helper i6a compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-det-upper.md" "$MARK"
assert_exit "<DETAILS open>, left open → exit 6" 6 "$RC"
printf 'new text <details> and more\n' >"$WORK/r-det-inline.md"
run_helper i6b compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-det-inline.md" "$MARK"
assert_exit "<details> inside a paragraph, left open → exit 6" 6 "$RC"
printf 'new text <details\nopen> and more\n' >"$WORK/r-det-split.md"
run_helper i6c compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-det-split.md" "$MARK"
assert_exit "a <details> tag split over two lines, left open → exit 6" 6 "$RC"
printf 'new <details>a</details > b\n' >"$WORK/r-det-space.md"
run_helper i6d compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-det-space.md" "$MARK"
assert_exit "</details > closes it" 0 "$RC"
# what is not a <details> tag
printf 'write `<details>` to fold\n\n```html\n<details>\n```\n\n<!-- <details> -->\n\n<detailsx>y</detailsx>\n' >"$WORK/r-det-text.md"
run_helper i7 compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-det-text.md" "$MARK"
assert_exit "<details> in a code span, a fence or an HTML comment, and <detailsx>, are not tags" 0 "$RC"
# the section is the last thing in the body: what a later skill adds below would be folded
printf '## Problem\nx\n\n## Expected\nold\n' >"$WORK/fold-last.md"
run_helper i8 compose-correction "$WORK/fold-last.md" "## Expected" "$WORK/r-det-open.md" "$MARK"
assert_exit "left open in the last section of the body → exit 6" 6 "$RC"
# a whole comment has nothing after it
printf 'wrong\n' >"$WORK/fold-whole.md"
run_helper i9 compose-correction "$WORK/fold-whole.md" - "$WORK/r-det-open.md" "$MARK"
assert_exit "a whole-comment correction is not checked for this: nothing follows it" 0 "$RC"
assert_output_grep "the rule names REASON=unclosed-block for it" "unclosed-block" "$SKILLS/idd-edit/SKILL.md"
assert_output_grep "idd-edit's gate table names <details>" '`<details>`' "$SKILLS/idd-edit/SKILL.md"

# ── J. inline formatting tags (#441) ───────────────────────────────────────
# An inline formatting element left open is opened again in every block after
# it (HTML's active formatting elements): `foo <s>bar` strikes through every
# section below. compose-correction refuses a replacement whose tags of the
# closed list do not pair.
# spec-example: in-place-correction / inline formatting tags in a replacement
echo "J. inline formatting tags (#441)"
printf 'foo <s>bar\n' >"$WORK/r-s-open.md"
run_helper j1 compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-s-open.md" "$MARK"
assert_exit "a replacement that leaves <s> open → exit 6" 6 "$RC"
assert_output_grep "the refusal names <s>" "<s>" "$WORK/j1.err"
for tag in s strike b i u em strong code tt small big font nobr a; do
  printf 'new <%s>text\n' "$tag" >"$WORK/r-fmt-open.md"
  run_helper "j2-$tag" compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-fmt-open.md" "$MARK"
  assert_exit "<$tag> left open → exit 6" 6 "$RC"
  printf 'new <%s>text</%s> more\n' "$tag" "$tag" >"$WORK/r-fmt-pair.md"
  run_helper "j3-$tag" compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-fmt-pair.md" "$MARK"
  assert_exit "<$tag>…</$tag> is accepted" 0 "$RC"
done
printf 'new </b>text<b> more\n' >"$WORK/r-fmt-rev.md"
run_helper j4 compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-fmt-rev.md" "$MARK"
assert_exit "a closing tag before its opening tag → exit 6" 6 "$RC"
printf 'new <S>text <A HREF="https://example.invalid/x">link\n' >"$WORK/r-fmt-upper.md"
run_helper j5 compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-fmt-upper.md" "$MARK"
assert_exit "upper-case tags, one with an attribute, left open → exit 6" 6 "$RC"
assert_output_grep "the refusal lists each tag left unpaired" "<a>, <s>" "$WORK/j5.err"
# names that only start like a listed one, and tags that are text
printf 'line<br>two <span>x <img src="x.png"> <abbr>y <summary>z <strike>k</strike> <sub>2\n\nwrite `<b>` for bold\n\n```html\n<i>\n```\n\n<!-- <u> -->\n\n<https://example.invalid/a>\n' >"$WORK/r-fmt-other.md"
run_helper j6 compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-fmt-other.md" "$MARK"
assert_exit "<br>, <span>, <img>, <abbr>, <summary>, <sub>, and listed tags in code, a comment or an autolink, are not counted" 0 "$RC"
printf 'one <b>bold\n\nstill </b> two\n' >"$WORK/r-fmt-across.md"
run_helper j7 compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-fmt-across.md" "$MARK"
assert_exit "a pair that spans two paragraphs of the replacement is accepted" 0 "$RC"
run_helper j8 compose-correction "$WORK/fold-whole.md" - "$WORK/r-s-open.md" "$MARK"
assert_exit "a whole-comment correction is checked too" 6 "$RC"
# what the original holds outside the replacement is not judged
printf '## Intro\nold <b>bold\n\n## Notes\nwrong\n\n## Next\nkeep\n' >"$WORK/fmt-orig.md"
run_helper j9 compose-correction "$WORK/fmt-orig.md" "## Notes" "$WORK/r-fix.md" "$MARK"
assert_exit "an unpaired tag elsewhere in the original does not refuse a clean replacement" 0 "$RC"
assert_output_grep "idd-edit's gate table names the inline formatting tags" '`<s>`、`<strike>`、`<b>`、`<i>`、`<u>`、`<em>`、`<strong>`、`<code>`、`<tt>`、`<small>`、`<big>`、`<font>`、`<nobr>`、`<a>`' "$SKILLS/idd-edit/SKILL.md"

# J10. inline HTML in a table cell (review of PR #799). With the pinned parser a cell's inline token carries the
# line of its row, and the rows below are refused as any other line is. A token without a line was skipped whole,
# with its children: the second block takes the line away, the way a parser that gives cells none would, and the
# tags must still be found, at the line of the row.
# spec-example: in-place-correction / inline HTML in a table cell
printf 'new\n\n| a | b |\n|---|---|\n| 1 <s>k | 2 |\n' >"$WORK/r-cell-s.md"
run_helper j10a compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-cell-s.md" "$MARK"
assert_exit "<s> left open in a table cell → exit 6" 6 "$RC"
printf 'new\n\n| a | b |\n|---|---|\n| 1 | <details>2 |\n' >"$WORK/r-cell-det.md"
run_helper j10b compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-cell-det.md" "$MARK"
assert_exit "<details> left open in a table cell → exit 6" 6 "$RC"
printf 'new\n\n| a | b |\n|---|---|\n| 1 <s>k</s> | <b>2</b> |\n' >"$WORK/r-cell-pair.md"
run_helper j10c compose-correction "$WORK/fold.md" "## Expected" "$WORK/r-cell-pair.md" "$MARK"
assert_exit "paired tags in table cells are accepted" 0 "$RC"
python3 - "$HELPER" >"$WORK/j10.out" 2>"$WORK/j10.err" <<'PYJ'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("idd_edit_helper", sys.argv[1])
helper = importlib.util.module_from_spec(spec)
spec.loader.exec_module(helper)
import markdown_it
real = markdown_it.MarkdownIt.parse
def without_cell_lines(self, src, env=None):
    tokens = real(self, src, env)
    for prev, tok in zip(tokens, tokens[1:]):
        if tok.type == "inline" and prev.type in ("td_open", "th_open"):
            tok.map = None
    return tokens
markdown_it.MarkdownIt.parse = without_cell_lines
lines = ["text", "", "| a | b |", "|---|---|", "| 1 <s>k | <details>2 |"]
blocks = helper._Blocks(lines)
print("tags", sorted((line, name) for line, name, closing in blocks.tags))
print("inline", blocks.html_inline)
PYJ
assert_exit "the tags of a block are read with the lines taken off the cells" 0 "$?"
assert_output_grep "tags in a cell whose token has no line are found, at the line of the row" "tags [(4, 'details'), (4, 's')]" "$WORK/j10.out"
assert_output_grep "and the cell counts as holding inline HTML" "inline True" "$WORK/j10.out"

# ── K. verbatim labels (#410) ──────────────────────────────────────────────
# The list is closed: seven labels, matched as text inside a line of the quote.
# spec-example: in-place-correction / verbatim labels
# spec-example: append-vs-modify-discipline / the seven verbatim labels
echo "K. verbatim labels (#410)"
# vb <label line> — a section whose quote carries that label
vb() { printf '## Notes\n> %s\n> 「what was said」\n\nwrong\n\n## Next\nx\n' "$1" >"$WORK/vb.md"; }
k=0
for label in '**Original text**:' '**Original**:' '**Point 1**（review）：' \
             '**Original observation**:' '**Original request (a user, a session)**:' '**Original reviewer finding:**' \
             '**原始需求（逐字）**：' '**原文（使用者回饋）**：' '**User clarification (verbatim)**:' '使用者的話（逐字）：'; do
  k=$((k + 1)); vb "$label"
  printf '> %s\n> 「what was said」\n\nright\n' "$label" >"$WORK/vb-keep.md"
  run_helper "k1-$k" check-correction "$WORK/vb.md" "## Notes" "$WORK/vb-keep.md"
  assert_exit "label [$label]: the quote kept as it is → accepted" 0 "$RC"
  printf '> %s\n> 「what was SAID」\n\nright\n' "$label" >"$WORK/vb-change.md"
  run_helper "k2-$k" check-correction "$WORK/vb.md" "## Notes" "$WORK/vb-change.md"
  assert_exit "label [$label]: one word of the quote changed → exit 6" 6 "$RC"
  printf 'right\n' >"$WORK/vb-drop.md"
  run_helper "k3-$k" check-correction "$WORK/vb.md" "## Notes" "$WORK/vb-drop.md"
  assert_exit "label [$label]: the quote dropped → exit 6" 6 "$RC"
done
# not labels: an AI quoting its own diagnosis, a bare word, a label on the line before the quote
for label in '**Quoted residue**:' '**Incident verbatim**:' 'copied verbatim from the log:' '原文如下：' '**Note**:' '**Source**: a discussion'; do
  k=$((k + 1)); vb "$label"
  run_helper "k4-$k" check-correction "$WORK/vb.md" "## Notes" "$WORK/vb-drop.md"
  assert_exit "not a label [$label]: the quote may be dropped" 0 "$RC"
done
printf '## Notes\n使用者原話（逐字）：\n\n> 「what was said」\n\nwrong\n\n## Next\nx\n' >"$WORK/vb-before.md"
run_helper k5 check-correction "$WORK/vb-before.md" "## Notes" "$WORK/vb-drop.md"
assert_exit "a label on the line before the quote does not protect it" 0 "$RC"
# the frozen corpus of this repository's own issues
CORPUS="$HERE/verbatim-corpus.tsv"
assert_file_exists "the frozen corpus is there" "$CORPUS"
python3 - "$HELPER" "$CORPUS" >"$WORK/corpus.out" 2>"$WORK/corpus.err" <<'PYK'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("idd_edit_helper", sys.argv[1])
helper = importlib.util.module_from_spec(spec)
spec.loader.exec_module(helper)
quotes = covered = others = wrongly = rows = 0
for raw in open(sys.argv[2], encoding="utf-8"):
    if raw.startswith("#") or not raw.strip():
        continue
    count, cls, shape = raw.rstrip("\n").split("\t")
    assert cls in ("quote", "other"), cls
    rows += 1
    run = ["> " + line for line in shape.split(" ¦ ")] if shape else ["> …"]
    protected = bool(helper._verbatim_spans(run))
    if cls == "quote":
        quotes += int(count); covered += int(count) * protected
    else:
        others += int(count); wrongly += int(count) * protected
print(f"rows={rows} quotes={quotes} covered={covered} others={others} wrongly={wrongly}")
print("enough" if covered * 100 >= quotes * 97 else "too few")
PYK
assert_exit "the corpus is read" 0 "$?"
assert_output_grep "the corpus holds 213 quotes and 609 other runs" "quotes=213 covered=211 others=609 wrongly=0" "$WORK/corpus.out"
assert_output_grep "at least 97 of 100 quotes are protected" "enough" "$WORK/corpus.out"
refute_output_grep "the corpus keeps no local path" "/Users/" "$CORPUS"
# every restatement of the list names the same seven labels
for f in "$RULE" "$SKILLS/idd-edit/SKILL.md" "$SKILLS/idd-verify/SKILL.md" "$SKILLS/idd-diagnose/SKILL.md" "$SKILLS/idd-reorganize/SKILL.md"; do
  for label in 'Original text' '**Original' '**Point ' '**原始' '**原文' '(verbatim)' '（逐字）'; do
    assert_output_grep "${f#"$PLUGIN/"} names the label $label" "$label" "$f"
  done
  refute_output_grep "${f#"$PLUGIN/"} no longer says three labels" "three labels" "$f"
done
# spec-example: discussions-intake / the Provenance label line
refute_output_grep "the template no longer writes the label on the line before the quote" '原文（opening post，verbatim blockquote）：' "$PLUGIN/references/discussions-intake.md"
assert_output_grep "the discussion Provenance template puts its label inside the quote" '> **原文（opening post，逐字）**：' "$PLUGIN/references/discussions-intake.md"
assert_output_grep "idd-issue writes that label line" '> **原文（opening post，逐字）**：' "$SKILLS/idd-issue/SKILL.md"
refute_output_grep "the label is no longer written on the line before the quote" '原文（opening post，verbatim blockquote）：' "$SKILLS/idd-issue/SKILL.md"

# ── L. the refusal names what happened (#788) ──────────────────────────────
# spec-example: in-place-correction / a quotation the replacement adds
echo "L. a quotation the replacement adds (#788)"
NEWQ='> **Original text**（the author, today）:
> 「a new sentence」'
printf '%s\n\nInterpretation B.\n\n%s\n' "$QUOTE" "$NEWQ" >"$WORK/r-add.md"
run_helper l1 check-correction "$WORK/fold.md" "## Problem" "$WORK/r-add.md"
assert_exit "every quotation kept and one added → exit 6" 6 "$RC"
assert_output_grep "the message says one is added" "adds an Original text quotation" "$WORK/l1.err"
assert_output_grep "...names the added one" "（the author, today）" "$WORK/l1.err"
assert_output_grep "...and where the words go instead" "--type decision --quote" "$WORK/l1.err"
refute_output_grep "...and does not say a quotation was not preserved" "does not preserve" "$WORK/l1.err"
printf '%s\n\nInterpretation B.\n' "$NEWQ" >"$WORK/r-swap.md"
run_helper l2 check-correction "$WORK/fold.md" "## Problem" "$WORK/r-swap.md"
assert_exit "one dropped and another added → exit 6" 6 "$RC"
assert_output_grep "the message is about the dropped one" "does not preserve" "$WORK/l2.err"
assert_output_grep "...and names it" "block starting '> **Original text**:'" "$WORK/l2.err"
run_helper l3 check-correction "$WORK/fold.md" "## Expected" "$WORK/r-add.md"
assert_output_grep "a section without a quotation: the message says one is added" "adds an Original text quotation" "$WORK/l3.err"

# ── M. <details> and quoted attributes (#800) ──────────────────────────────
# spec-example: in-place-correction / what stays folded and what is a tag
echo "M. <details> and quoted attributes (#800)"
m=0
compose_m() { # label, exit code, original, heading, replacement
  m=$((m + 1)); printf '%s\n' "$3" >"$WORK/m-o.md"; printf '%s\n' "$5" >"$WORK/m-r.md"
  run_helper "m$m" compose-correction "$WORK/m-o.md" "$4" "$WORK/m-r.md" "$MARK"
  assert_exit "$1 → exit $2" "$2" "$RC"
}
# the element opened in the section is closed below it
spread() { printf '## A\n\n%s\n\nwrong\n\n## B\nkeep\n\n</details>\n\n## C\nx' "$1"; }
repl() { printf '%s\n\nright' "$1"; }
compose_m "<details open> closed below the section, kept" 0 "$(spread '<details open>')" '## A' "$(repl '<details open>')"
compose_m "<details open> turned into <details>" 6 "$(spread '<details open>')" '## A' "$(repl '<details>')"
assert_output_grep "the refusal says why" "start expanded" "$WORK/m$m.err"
compose_m "<details> turned into <details open>" 6 "$(spread '<details>')" '## A' "$(repl '<details open>')"
compose_m 'open="" and OPEN are the same attribute' 0 "$(spread '<details open="">')" '## A' "$(repl '<details class="x" OPEN>')"
compose_m 'the word open in a value is not the attribute' 6 "$(spread '<details open>')" '## A' "$(repl '<details title="open">')"
compose_m "a pair inside the section may change" 0 "$(printf '## A\n\n<details open>\n\nwrong\n\n</details>\n\n## B\nx')" '## A' "$(printf '<details>\n\nright\n\n</details>')"
BODY_M="$(printf '## A\nwrong\n\n## B\nx')"
compose_m '<details title="a < b">, left open' 6 "$BODY_M" '## A' 'new <details title="a < b"> text'
compose_m '... with its closing tag' 0 "$BODY_M" '## A' 'new <details title="a < b"> text</details>'
compose_m '<span title="<s>"> holds no <s>' 0 "$BODY_M" '## A' 'new <span title="<s>">x</span>'
compose_m "a single-quoted value" 0 "$BODY_M" '## A' "new <span title='</b> > <i>'>x</span>"
compose_m '<a title="x > y">, left open' 6 "$BODY_M" '## A' 'new <a title="x > y">link'
compose_m 'an HTML block: the same two rules' 6 "$BODY_M" '## A' "$(printf '<div title="</s>">\n<s>x\n</div>')"
compose_m 'an apostrophe in the text of an HTML block opens no value' 0 "$BODY_M" '## A' "$(printf "<div>\nit's <s>x</s> = 'y\n</div>")"
compose_m 'a tag of the list whose quotes do not pair still counts' 6 "$BODY_M" '## A' "$(printf '<div>\n<details title="a>\nx\n</div>')"
# spec-example: in-place-correction / comments and quoted values
compose_m 'a "<!--" in a quoted value opens no comment: <details …> is found, left open' 6 "$BODY_M" '## A' "$(printf '<div>\n<details title="a <!-- b" open>\nx\n</div>\n\n<!-- c -->')"
compose_m '... in one block with a later comment' 6 "$BODY_M" '## A' "$(printf '<div>\n<details title="a <!-- b" open>\n<!-- c -->\n</div>')"
compose_m 'a tag inside a comment over two lines is still none' 0 "$BODY_M" '## A' "$(printf '<div>\n<!-- <details>\n<s> -->\n</div>')"
# #352: the summary of an issue body holds the two lines that open the fold, the last section in the fold the one that closes it
# spectra-scenario: plain-summary / A section next to the fold is corrected / which replacement is written
FOLD_M="$(printf '## 摘要\n\n- **問題**：wrong\n\n<details>\n<summary>原文與細節</summary>\n\n## Problem\nkeep\n\n## Impact\nwrong\n\n</details>')"
TOP_M="$(printf -- '- **問題**：right\n\n<details>\n<summary>原文與細節</summary>')"
compose_m 'the summary, its two lines of the fold kept' 0 "$FOLD_M" '## 摘要' "$TOP_M"
assert_output_grep "... they stand in the new body" '<summary>原文與細節</summary>' "$WORK/m$m.out"
compose_m 'the summary without them' 6 "$FOLD_M" '## 摘要' '- **問題**：right'
compose_m 'the summary with its <details> only: the <summary> line is not checked' 0 "$FOLD_M" '## 摘要' "$(printf -- '- **問題**：right\n\n<details>')"
IDD_NEW_STATUS=$'---\n\n## Current Status\n\nx' python3 "$PLUGIN/scripts/lib/current_status_splice.py" < "$WORK/m$m.out" >/dev/null 2>&1
assert_eq '... and idd-update does not write into that body until the line is back' 3 $?
compose_m 'the last section in the fold, its </details> kept' 0 "$FOLD_M" '## Impact' "$(printf 'right\n\n</details>')"
compose_m 'the last section in the fold without it' 6 "$FOLD_M" '## Impact' 'right'
compose_m 'another section in the fold' 0 "$FOLD_M" '## Problem' 'right'
# two quotations with the same text, one of them folded
TWO="$(printf '## A\n\n<details>\n\n%s\n\n</details>\n\nwrong\n\n%s\n\n## B\nx' "$QUOTE" "$QUOTE")"
printf '%s\n' "$TWO" >"$WORK/m-two.md"
printf '<details>\n\n%s\n\n</details>\n\nright\n\n%s\n' "$QUOTE" "$QUOTE" >"$WORK/m-two-ok.md"
printf '<details>\n\n%s\n\nright\n\n%s\n\n</details>\n' "$QUOTE" "$QUOTE" >"$WORK/m-two-both.md"
run_helper m-two1 check-correction "$WORK/m-two.md" "## A" "$WORK/m-two-ok.md"
assert_exit "the folded one stays folded, the other stays visible → accepted" 0 "$RC"
run_helper m-two2 check-correction "$WORK/m-two.md" "## A" "$WORK/m-two-both.md"
assert_exit "both folded → exit 6" 6 "$RC"

# ── N. the body file and TMPDIR (#801) ─────────────────────────────────────
# spec-example: in-place-correction / where a body file may be
echo "N. the body file and TMPDIR (#801)"
OWN_TMP="$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null)" || OWN_TMP=""
read_body() { run_helper n1 parse-args comment:1 --correct --scope whole-comment --body-file "$1" --reason r; }
if [ -n "$OWN_TMP" ] && [ -d "$OWN_TMP" ]; then
  OWN_FILE="$(mktemp "${OWN_TMP%/}/idd-edit-own-XXXXXX")" || exit 1; printf 'x\n' >"$OWN_FILE"
  TMPDIR=/tmp read_body "$OWN_FILE"
  assert_exit "a body file in the user's temporary directory is read while TMPDIR is elsewhere" 0 "$RC"
  rm -f "$OWN_FILE"
  OTHER="$(dirname "${OWN_TMP%/}")/C/idd-no-such-file"
  TMPDIR=/tmp read_body "$OTHER"
  assert_exit "a path beside it, under the same /var/folders, is refused" 5 "$RC"
  assert_output_grep "...as a system path" "refuses sensitive system path" "$WORK/n1.err"
  assert_output_grep "...and the message names the directory to use" "$(cd "$OWN_TMP" && pwd -P)" "$WORK/n1.err"
else
  echo "SKIP: this system gives the account no temporary directory of its own" >&2
fi
TMPDIR=/tmp read_body /etc/hosts
assert_exit "/etc is refused" 5 "$RC"
TMPDIR=/tmp read_body /var/log/idd-no-such-file
assert_exit "another path under /var is refused" 5 "$RC"
assert_output_grep "...and the message says a temporary directory is accepted" "your own temporary directory is accepted" "$WORK/n1.err"

print_summary "in-place-correction"
