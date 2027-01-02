#!/usr/bin/env bash
# verify-gate suite (#392) — scripts/verify-gate.py reads one verify master
# comment AS GITHUB RENDERS IT and decides whether /idd-all may merge and close.
#
# Inputs: fixtures/*.md are the comments as written; fixtures/*.html are
# GitHub's rendering of them (render-fixtures.sh, committed). The gate reads
# only the .html, the way close-stage.py hands it a comment's body_html.
#
# Contract (design.md of change idd-all-merge-and-close, Implementation Contract):
#   stdout  one JSON line {status, verdict, blocking, in_scope, follow_up, rejected, reason}
#   exit    clean 0 · not_clean 1 · unparseable 2 (also: file unreadable) · usage 64
# The gate fails closed: anything it cannot read, or that contradicts itself,
# is `unparseable`, never `clean`.
#
# Expected values below are literals written from the fixtures, not computed by
# the helper.

set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
GATE="$HERE/../../verify-gate.py"
FX="$HERE/fixtures"

json_field() { # field — read one field from the JSON on stdin; prints "<missing>" when absent
  python3 -c 'import json,sys
try:
    d=json.loads(sys.stdin.read())
except Exception:
    print("<not-json>"); sys.exit(0)
v=d.get(sys.argv[1],"<missing>")
print("null" if v is None else v)' "$1"
}

run_gate() { # name fixture expected_status expected_exit [blocking in_scope follow_up]
  local name="$1" fixture="$2" want_status="$3" want_exit="$4"
  local out rc
  out=$(python3 "$GATE" --html-file "$FX/${fixture%.md}.html" 2>/dev/null); rc=$?
  assert_eq "$name: status" "$want_status" "$(printf '%s' "$out" | json_field status)"
  assert_exit "$name: exit" "$want_exit" "$rc"
  if [ $# -ge 7 ]; then
    assert_eq "$name: blocking" "$5" "$(printf '%s' "$out" | json_field blocking)"
    assert_eq "$name: in_scope" "$6" "$(printf '%s' "$out" | json_field in_scope)"
    assert_eq "$name: follow_up" "$7" "$(printf '%s' "$out" | json_field follow_up)"
  fi
  LAST_OUT="$out"
}

reason_has() { # name needle — the last run's reason mentions needle
  assert_grep "$1" "$2" "$(printf '%s' "$LAST_OUT" | json_field reason)"
}

echo "verify-gate:"
[ -f "$GATE" ] || echo "  (helper missing: $GATE — every case below fails)"

# clean
run_gate "PASS, empty findings table" clean-empty.md clean 0 0 0 0
run_gate "PASS, only Follow-up remains" followup-only.md clean 0 0 0 2
run_gate "bold Follow-up is still Follow-up" bold-value.md clean 0 0 0 1
run_gate "a table without an Action column is not a findings table" extra-table.md clean 0 0 0 1
run_gate "bold labels that are not verdicts are ignored" bold-labels.md clean 0 0 0 1

# not_clean
run_gate "Blocking finding" blocking.md not_clean 1 1 0 1
run_gate "In-scope fix findings" inscope.md not_clean 1 0 2 0
# #392 verify r1 (logic #40): FAIL with only Follow-up rows contradicts itself, like PASS with a Blocking row
run_gate "FAIL verdict with only Follow-up rows" fail-verdict.md unparseable 2
run_gate "a template inside a code fence is ignored" fenced-template.md not_clean 1 1 0 0

# unparseable
run_gate "no findings table" no-table.md unparseable 2
reason_has "no findings table: reason" "table"
# spectra-scenario: idd-pr-hitl-modes / Classification table is missing / a report without a finding
# #906: a round without a finding is where people meet this message, so it says what such a report looks like
reason_has "no findings table: the reason says what a report without a finding has" "with no findings, keep the table with its header row only"
STEP4="$(sed -n '/^### Step 4: /,/^### Step 4\.5: /p' "$HERE/../../../skills/idd-verify/SKILL.md")"
assert_eq "Step 4 of idd-verify: both templates say that the table stays without a finding" 2 "$(printf '%s\n' "$STEP4" | grep -c '^<!-- .*沒有 finding 時.*只有表頭與分隔列.*-->$')"
assert_grep "… and so does the list of rules below them" '- 沒有任何 finding 時 Findings 表照留' "$STEP4"
run_gate "no verdict line" no-verdict.md unparseable 2
reason_has "no verdict line: reason" "verdict"
run_gate "Action value outside the three classes" fourth-value.md unparseable 2
reason_has "fourth value: reason names it" "No action"
run_gate "annotated Action value" annotated-value.md unparseable 2
run_gate "empty Action cell" empty-action.md unparseable 2
run_gate "PASS verdict with a Blocking row" pass-with-blocking.md unparseable 2
reason_has "PASS with Blocking: reason" "blocking"
run_gate "PASS whose own line admits a Blocking row" pass-with-blocking-stated.md unparseable 2
reason_has "PASS admitting Blocking: reason" "contradict"
run_gate "two verdict lines" two-verdicts.md unparseable 2
run_gate "unfilled PASS / FAIL template" template-verdict.md unparseable 2
run_gate "CONDITIONAL verdict" conditional.md unparseable 2

# round 1 of #392's verify: layouts that used to read as clean
run_gate "a findings row after a blank line is outside the table" interrupted-table.md unparseable 2
reason_has "interrupted table: reason" "outside"
run_gate "a GFM row without a leading pipe still counts" no-leading-pipe.md not_clean 1 0 1 1
run_gate "a four-backtick fence is not closed by three backticks (GitHub draws the Blocking table after it)" fence-length.md unparseable 2
run_gate "a tilde line inside a backtick fence does not close it" fence-tilde-inside.md not_clean 1 0 1 0
# An unclosed fence runs to the end of the comment: GitHub shows the rest as code, and so does the gate.
run_gate "an unclosed fence after an empty findings table" unclosed-fence.md clean 0 0 0 0
run_gate "an Action header with decoration" action-header-variant.md unparseable 2
run_gate "a one-dash GFM divider" short-divider.md not_clean 1 0 1 0
run_gate "FAIL with no Blocking and no In-scope fix row" fail-no-findings.md unparseable 2
reason_has "FAIL without findings: reason" "contradict"

# #481: what still read as clean
run_gate "a pipe row with the class in lower case, outside a table (r7 #20)" raw-row-lowercase.md unparseable 2
run_gate "a coverage line of 0 / 0 (r7 #29)" coverage-zero.md unparseable 2
reason_has "0 / 0: reason" "coverage"
run_gate "a second verdict after a line break inside emphasis (r7 #30)" br-in-emphasis.md unparseable 2

# #676: a finding only a maintainer can settle
# spec-example: idd-pr-hitl-modes / a Needs decision row in the verify gate
run_gate "FAIL with a Needs decision row and no Blocking row" needs-decision.md not_clean 1 0 0 1
assert_eq "Needs decision: counted" 1 "$(printf '%s' "$LAST_OUT" | json_field needs_decision)"
assert_eq "Needs decision: the row is named" "[{'row': '2', 'finding': 'the fix widens what the Decision accepts'}]" "$(printf '%s' "$LAST_OUT" | json_field needs_decision_rows)"
assert_eq "… and it is no In-scope fix row" "[]" "$(printf '%s' "$LAST_OUT" | json_field in_scope_rows)"
run_gate "PASS with a Needs decision row" needs-decision-pass.md unparseable 2
reason_has "PASS with Needs decision: reason" "Needs decision"
run_gate "a Needs decision row the verdict line does not state" needs-decision-unstated.md unparseable 2
run_gate "Needs decision outside a findings table" needs-decision-prose.md unparseable 2

# --expect-sha: the report must name the commit it reviewed
SHA=78e32898e75243a3b6895568adff8b1ae7949824
run_gate_x() { # name fixture status exit args...
  local name="$1" fixture="$2" want_status="$3" want_exit="$4"; shift 4
  local out rc
  out=$(python3 "$GATE" --html-file "$FX/${fixture%.md}.html" "$@" 2>/dev/null); rc=$?
  assert_eq "$name: status" "$want_status" "$(printf '%s' "$out" | json_field status)"
  assert_exit "$name: exit" "$want_exit" "$rc"
  LAST_OUT="$out"
}
run_gate_x "Reviewed line equals the expected commit" reviewed-ok.md clean 0 --expect-sha "$SHA"
# #392 verify r2 (security #58): the contract asks for the full commit, so a prefix no longer passes
run_gate_x "a 7-character Reviewed prefix is not enough" reviewed-short.md unparseable 2 --expect-sha "$SHA"
run_gate_x "Reviewed names another commit" reviewed-other.md unparseable 2 --expect-sha "$SHA"
reason_has "another commit: reason" "Reviewed"
run_gate_x "two Reviewed lines" reviewed-twice.md unparseable 2 --expect-sha "$SHA"
run_gate_x "no Reviewed line while a commit is expected" clean-empty.md unparseable 2 --expect-sha "$SHA"
run_gate_x "without --expect-sha the Reviewed line is not required" clean-empty.md clean 0
# #392 verify r2: the verdict line's own count, tables where Action is not last, the reviewed range
run_gate "the verdict line says 1 blocking but the table has none" verdict-count-mismatch.md unparseable 2
reason_has "verdict count: reason" "blocking"
run_gate "a verdict line without a blocking count" verdict-no-count.md unparseable 2
run_gate "a table whose Action column is not last" action-not-last.md unparseable 2
run_gate "a table with a column after Action" action-then-owner.md unparseable 2
BASE=4fbc947aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
run_gate_x "a Reviewed range whose head and base match" reviewed-range.md clean 0 --expect-sha "$SHA" --expect-base "$BASE"
run_gate_x "a Reviewed range is accepted without --expect-base" reviewed-range.md clean 0 --expect-sha "$SHA"
run_gate_x "a Reviewed range with another base" reviewed-range-otherbase.md unparseable 2 --expect-sha "$SHA" --expect-base "$BASE"
reason_has "another base: reason" "range"
run_gate_x "a single Reviewed commit when a base is expected" reviewed-ok.md unparseable 2 --expect-sha "$SHA" --expect-base "$BASE"
python3 "$GATE" --html-file "$FX/reviewed-ok.html" --expect-base "$BASE" >/dev/null 2>&1; rc=$?
assert_exit "--expect-base without --expect-sha: exit" 64 "$rc"
# #392 verify r3/r4: what GitHub draws is what counts — HTML blocks, fences, comments
run_gate "a Blocking table GitHub draws after an HTML block" html-details.md unparseable 2
reason_has "HTML block: reason" "blocking"
run_gate "a multi-line HTML comment is hidden by GitHub" html-comment-multiline.md clean 0 0 0 0
run_gate "a one-line HTML comment is fine" html-comment-oneline.md clean 0 0 0 0
run_gate "the verdict line states the blocking count twice" verdict-duplicate-count.md unparseable 2
run_gate "the three-bucket verdict line" verdict-three-buckets.md not_clean 1 0 2 1
python3 "$GATE" --html-file "$FX/reviewed-ok.html" --expect-sha not-a-sha >/dev/null 2>&1; rc=$?
assert_exit "--expect-sha that is not hex: exit" 64 "$rc"

# #392 verify r4: layouts GitHub draws as a Blocking table that a markdown parser missed
run_gate "a CommonMark type-4 HTML block toggles no fence (r4 #11)" html-type4.md unparseable 2
reason_has "type-4 HTML block: reason" "blocking"
run_gate "a fence inside a list item ends with the item (r4 #12)" list-fence.md unparseable 2
run_gate "a raw table on a one-line comment line (r4 #14)" oneline-comment-table.md unparseable 2
run_gate "a continuation row and an annotated Blocking row (r4 #21)" continuation-row.md unparseable 2
run_gate "a Blocking table inside a collapsed details block" details-blocking.md unparseable 2
run_gate "the verdict line inside a quote" verdict-in-quote.md unparseable 2
reason_has "quoted verdict: reason" "quote"
# Proposed Corrections keep their <details> replacement text (r4 #17)
run_gate "Proposed Corrections with a details block" corrections-details.md clean 0 0 0 1
# Rejected findings stay in the table and are counted (r4 #7)
run_gate "a Rejected row, stated in the verdict line" rejected.md clean 0 0 0 1
assert_eq "Rejected row: rejected count" "1" "$(printf '%s' "$LAST_OUT" | json_field rejected)"
run_gate "a Rejected row the verdict line does not state" rejected-unstated.md unparseable 2
reason_has "unstated rejected: reason" "rejected"
# The coverage line
run_gate "PASS with 3 / 5 requirements addressed" coverage-short.md unparseable 2
run_gate "PASS with 5 / 5 requirements addressed" coverage-full.md clean 0 0 0 0

# #392 verify r5: rows and verdicts GitHub shows outside a paragraph; signals the close stage stops on
run_gate "a findings row in a tight list item (r5 #3)" list-orphan-row.md unparseable 2
reason_has "list row: reason" "outside a findings table"
run_gate "a findings row as raw text in a details block (r5 #3)" details-raw-row.md unparseable 2
run_gate "a second verdict in a list item (r5 #10)" verdict-in-list.md unparseable 2
run_gate "a HIGH finding filed as Follow-up is reported (r5 #4)" high-followup.md clean 0 0 0 2
assert_eq "HIGH Follow-up: high_follow_up count" "1" "$(printf '%s' "$LAST_OUT" | json_field high_follow_up)"
run_gate "a Process Gaps section is reported (r5 #22)" process-gaps.md clean 0 0 0 0
assert_eq "Process Gaps: flag" "True" "$(printf '%s' "$LAST_OUT" | json_field process_gaps)"
run_gate "a clean report without a coverage line (r5 #41)" coverage-missing.md unparseable 2
reason_has "missing coverage: reason" "coverage"

run_gate "a Blocking heading outside a table (r6 #17)" heading-blocking.md unparseable 2
run_gate "a findings table without Severity (r6 #11)" no-severity.md unparseable 2

# 2026-11-10 (decisions on #392, comment 6761657951): the merge threshold. A PASS report with no Blocking row is clean
# when every In-scope fix row is LOW, INFO or P3; the rows that did not hold the merge are counted in low_in_scope.
# Table: spec idd-pr-hitl-modes, Example "status by the In-scope fix rows".
# spec-example: idd-pr-hitl-modes / status by the In-scope fix rows
low() { assert_eq "$1: low_in_scope" "$2" "$(printf '%s' "$LAST_OUT" | json_field low_in_scope)"; }
run_gate "no In-scope fix row" clean-empty.md clean 0 0 0 0; low "no In-scope fix row" 0
run_gate "one LOW In-scope fix row" inscope-low.md clean 0 0 1 0; low "one LOW row" 1
reason_has "LOW In-scope fix: the reason says what did not hold the merge" "above LOW"
run_gate "INFO, LOW and P3 In-scope fix rows" inscope-low-three.md clean 0 0 3 0; low "INFO, LOW, P3" 3
run_gate "a MEDIUM In-scope fix row under a PASS verdict" inscope-medium.md not_clean 1 0 1 0; low "MEDIUM" 0
run_gate "LOW and HIGH In-scope fix rows" inscope-low-high.md not_clean 1 0 2 0; low "LOW and HIGH" 1
run_gate "a Severity cell naming two severities reads as the most severe" inscope-mixed-cell.md not_clean 1 0 1 0; low "mixed cell" 0
run_gate "a P2 In-scope fix row" inscope-p2.md not_clean 1 0 1 0
run_gate "an In-scope fix row whose Severity has no severity word" inscope-unreadable.md unparseable 2
run_gate "MEDIUM and LOW In-scope fix rows (the earlier fixture)" inscope.md not_clean 1 0 2 0; low "MEDIUM and LOW" 1
run_gate "Follow-up rows whose Severity cell names HIGH second (r7 #9)" followup-mixed-high.md clean 0 0 0 2
assert_eq "mixed Follow-up severities: both count as serious" "2" "$(printf '%s' "$LAST_OUT" | json_field high_follow_up)"

# spec-example: idd-pr-hitl-modes / the added block and the status
# r7 #3, #12: a second verdict, or a finding class, that a person reads outside the verdict line and the findings table.
# Start-anchored: the words in the middle of a sentence are not read (named limit).
run_gate "a second verdict after an emoji" second-verdict-emoji.md unparseable 2
reason_has "emoji verdict: reason" "verdict lines"
run_gate "a second verdict in bold italics" second-verdict-bolditalic.md unparseable 2
run_gate "a second verdict as plain text with a label" second-verdict-plain.md unparseable 2
run_gate "a second verdict as a plain line starting with FAIL" second-verdict-plainword.md unparseable 2
run_gate "a verdict word in the report's heading" heading-verdict.md unparseable 2
run_gate "a heading starting with a class word, plural and counted" heading-blocking-findings.md unparseable 2
reason_has "class heading: reason" "outside a findings table"
run_gate "a class heading after an emoji" heading-emoji-blocking.md unparseable 2
run_gate "a list item starting with a class word" list-blocking-label.md unparseable 2
run_gate "a bold label starting with a class word" bold-blocking-finding.md unparseable 2
run_gate "a Follow-ups heading" followups-heading.md unparseable 2
run_gate "a table with a Severity column and no Action column" severity-table-no-action.md unparseable 2
reason_has "severity table: reason" "Severity column"
run_gate "the same words in the middle of a sentence" prose-mentions.md clean 0 0 0 0

# spec-example: idd-pr-hitl-modes / reviewers line, markers and the result
# r7 #11, #14: a degraded verify. The marker is read in any case anywhere in the visible text, and a PASS report
# must state how many reviewers completed.
gaps() { assert_eq "$1: process_gaps" "$2" "$(printf '%s' "$LAST_OUT" | json_field process_gaps)"; }
run_gate "Process gaps in lower case" process-gaps-lower.md clean 0 0 0 0; gaps "lower case" True
run_gate "Process Gaps after an emoji" process-gaps-emoji.md clean 0 0 0 0; gaps "emoji" True
run_gate "Process Gaps as a bold label" process-gaps-bold.md clean 0 0 0 0; gaps "bold label" True
run_gate "5 / 6 reviewers completed" reviewers-short.md clean 0 0 0 0; gaps "5 / 6" True
run_gate "6 / 6 reviewers completed" clean-empty.md clean 0 0 0 0; gaps "6 / 6" False
run_gate "a PASS report without a reviewers line" reviewers-missing.md unparseable 2
reason_has "missing reviewers line: reason" "reviewers"
run_gate "0 / 0 reviewers completed" reviewers-zero.md unparseable 2
run_gate "two reviewers lines" reviewers-twice.md unparseable 2
run_gate "7 / 6 reviewers completed" reviewers-over.md unparseable 2

# every .md fixture has its rendering committed
for md in "$FX"/*.md; do
  assert_file_exists "rendered: $(basename "$md")" "${md%.md}.html"
done

# file and usage errors
out=$(python3 "$GATE" --html-file "$FX/does-not-exist.html" 2>/dev/null); rc=$?
assert_eq "missing file: status" "unparseable" "$(printf '%s' "$out" | json_field status)"
assert_exit "missing file: exit" 2 "$rc"
python3 "$GATE" >/dev/null 2>&1; rc=$?
assert_exit "no arguments: exit" 64 "$rc"
python3 "$GATE" --html-file >/dev/null 2>&1; rc=$?
assert_exit "--html-file without a value: exit" 64 "$rc"
python3 "$GATE" --comment-file "$FX/clean-empty.md" >/dev/null 2>&1; rc=$?
assert_exit "the markdown input flag is gone: exit" 64 "$rc"
python3 "$GATE" --bogus x >/dev/null 2>&1; rc=$?
assert_exit "unknown flag: exit" 64 "$rc"

# #632, #537: the line verify-round.py writes before the report is posted. It does not change the status; a cross-model
# seat that did not complete is a degraded verify, also when nothing else in the report says so.
# spec-example: idd-pr-hitl-modes / what the gate reads from the Round check line
round() { # name line(s, `|` between two) cross_model severity_checked process_gaps
  python3 - "$FX/clean-empty.html" "$2" > "$TMP_HTML" <<'PY'
import sys
html = open(sys.argv[1], encoding="utf-8").read()
at = "6 / 6 reviewers completed</p>"
assert at in html
print(html.replace(at, "5 / 5 reviewers completed</p>" + "".join(f"\n<p>{l}</p>" for l in sys.argv[2].split("|") if l)))
PY
  LAST_OUT=$(python3 "$GATE" --html-file "$TMP_HTML" 2>/dev/null)
  assert_eq "$1" "clean $3 $4 $5" "$(for f in status cross_model severity_checked process_gaps; do printf '%s' "$LAST_OUT" | json_field $f; done | tr '\n' ' ' | sed 's/ $//')"
}
TMP_HTML=$(mktemp "${TMPDIR:-/tmp}/verify-gate-XXXXXX"); trap 'rm -f "$TMP_HTML"' EXIT
C="Round check: cross-model"
round "completed and covered" "$C completed; severity 3 / 3 covered" completed True False
round "a run without the cross-model seat, 5 / 5 and no other sign" "$C not run (declined by the user); severity 0 / 0 covered" "not run" True True
round "the call failed and the report says 5 / 5" "$C not completed (exit 1); severity 2 / 2 covered" "not completed" True True
round "severities not compared" "$C completed; severity not checked (no FINDING line from codex)" completed False False
round "2 of 3 covered" "$C completed; severity 2 / 3 covered" completed False False
round "no line" "" null null False
round "two lines" "$C completed; severity 0 / 0 covered|$C completed; severity 0 / 0 covered" null null False
round "a line in other words" "$C ok; severity fine" null null False

# #966: a cross-model seat without a result is a row of the findings, under one of two titles: codex-call failed, or the
# agent that drives it did not get to its end. Either is a degraded verify, also when nothing else in the report says so.
# spectra-scenario: idd-pr-hitl-modes / A row says that the cross-model seat has no result / the title of the row and the result
titled() { # name finding process_gaps — a report that is complete but for an INFO row of codex
  python3 - "$FX/clean-empty.html" "$2" > "$TMP_HTML" <<'PY'
import sys
html, at = open(sys.argv[1], encoding="utf-8").read(), "</thead>"
assert at in html and "6 / 6 reviewers completed" in html and "0 follow-up" in html
print(html.replace("0 follow-up", "1 follow-up").replace(at, at + f"<tbody><tr><td>1</td><td>INFO</td><td>{sys.argv[2]}</td><td>codex</td><td>Follow-up</td></tr></tbody>"))
PY
  LAST_OUT=$(python3 "$GATE" --html-file "$TMP_HTML" 2>/dev/null)
  assert_eq "$1" "clean $3" "$(for f in status process_gaps; do printf '%s' "$LAST_OUT" | json_field $f; done | tr '\n' ' ' | sed 's/ $//')"
}
titled "codex-call reported a failure" "cross-model pass incomplete — HTTP 503" True
titled "the agent that drives codex-call did not get to its end" "cross-model agent did not complete — it was skipped" True
# the first line of the body as parallel-ai-agents writes it (ensemble-workflow.js): it names the other title too
AGENT_SAYS='cross-model agent did not complete — this is not a codex-call failure report (that would be the codex lens'"'"'s own "cross-model pass incomplete" finding with codex-call'"'"'s reason)'
titled "… with the body that names the other title" "$AGENT_SAYS" True
titled "… in other letters, over two lines" "<strong>Cross-Model agent</strong><br>did not complete" True
titled "another finding of that seat" "the cross-model prompt is complete" False

# #890: whether the missing cross-model seat, for its quota, is the only gap a report shows. GitHub draws the heading and
# the list as in these pieces (`GET …/issues/877/comments`, comment 7974971708).
# spectra-scenario: idd-pr-hitl-modes / The cross-model seat is missing because its quota was used up / which report lacks only that seat
GAP="codex: cross-model pass incomplete — its quota is used up"
only() { # name expected reviewers "round check" "html at the end"; AFTER: what follows the words of the reviewers line
  python3 - "$FX/clean-empty.html" "$3" "$4" "$5" "${AFTER:-}" > "$TMP_HTML" <<'PY'
import sys
html, at = open(sys.argv[1], encoding="utf-8").read(), "6 / 6 reviewers completed</p>"
assert at in html
print(html.replace(at, sys.argv[2] + " reviewers completed" + sys.argv[5] + "</p>\n<p>" + sys.argv[3] + "</p>") + sys.argv[4])
PY
  LAST_OUT=$(python3 "$GATE" --html-file "$TMP_HTML" 2>/dev/null)
  assert_eq "$1" "$2" "$(printf '%s' "$LAST_OUT" | json_field only_quota_gap)"
}
Q="$C not run (its quota is used up); severity 0 / 0 covered"
gaps() { printf '<h3 dir="auto">%s</h3>\n%s\n' "$1" "$2"; }
list() { printf '<ul dir="auto">\n'; printf '<li>%s</li>\n' "$@"; printf '</ul>'; }
only "only that seat" True "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")<h3>Rounds so far</h3><p>x</p>"
assert_eq "… the report is degraded all the same" True "$(printf '%s' "$LAST_OUT" | json_field process_gaps)"
only "… with the time of the reset" True "5 / 6" "$Q" "$(gaps "Process Gaps (if any)" "$(list "$GAP; it resets at 2026-12-26 09:00+0800")")"
only "… without one" True "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP; the answer gives no reset time")")"
# GitHub's other form of a heading: the `<h3>` in a div with its anchor
box() { printf '<div class="markdown-heading" dir="auto"><h3 class="heading-element" dir="auto">%s</h3><a id="user-content-x" class="anchor" href="#x"><svg><path d="M7"></path></svg></a></div>\n' "$1"; }
only "a heading in the div GitHub puts around one" True "5 / 6" "$Q" "$(box "Process Gaps")$(list "$GAP")$(box "Rounds so far")<p>x</p>"
only "… with a second item" False "5 / 6" "$Q" "$(box "Process Gaps")$(list "$GAP" "logic: Agent failed")"
only "a div that holds more than its heading is no heading: above it" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")<div>logic: no answer<h3>More</h3></div>"
only "… below it" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")<div><h3>More</h3><p>logic: no answer</p></div>"
only "… the section itself" False "5 / 6" "$Q" "<div><h3>Process Gaps</h3><p>logic: no answer</p></div>$(list "$GAP")"
only "a full round" False "6 / 6" "$C completed; severity 0 / 0 covered" ""
only "no section" False "5 / 6" "$Q" ""
only "a second item" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP" "logic: Agent failed")")"
only "more in the same item" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP; logic: Agent failed")")"
only "an item below the item" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP<ul><li>logic: Agent failed</li></ul>")")"
only "a paragraph after the list" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")<p>logic: Agent failed</p>"
only "code after the list" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")<pre>logic: Agent failed</pre>"
only "bare text after the list" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")logic: Agent failed"
only "a second section" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")$(gaps "Process Gaps" "$(list "logic: Agent failed")")"
only "a line about them elsewhere" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")<h3>More</h3><p>Process Gaps: logic</p>"
only "a section in a details block" False "5 / 6" "$Q" "<details><summary>x</summary>$(gaps "Process Gaps" "$(list "$GAP")")</details>"
# #352: a report opens with a summary, and everything below the coverage line is in one fold. GitHub draws both as in the
# pieces below (`GET …/issues/352/comments`, comment 8295891170); the rest of each text is the rendering of a fixture.
# spectra-scenario: plain-summary / A verify report with a summary and a fold / what the gate reads
styled() { # name fixture label-of-the-first-line heading-the-fold-starts-at "status blocking in_scope follow_up process_gaps" [words in the summary]
  python3 - "$FX/$2.html" "$3" "$4" "${6:-}" > "$TMP_HTML" <<'PY'
import sys
html, label, start, words = open(sys.argv[1], encoding="utf-8").read(), *sys.argv[2:]
top, at = "</h2>\n", '<h3 dir="auto">%s' % start
assert html.count(top) == 1 and html.count(at) == 1
head, rest = html.split(top)
items = [(label, "可以合併，或還不能合併。" + words), ("還要修的", "沒有。"), ("要你做的事", "沒有。")]
summary = '<h3 dir="auto">摘要</h3>\n<ul dir="auto">\n' + "".join("<li><strong>%s</strong>：%s</li>\n" % i for i in items) + "</ul>\n"
print(head + top + summary + rest.replace(at, "<details>\n<summary>審查細節</summary>\n" + at) + "</details>")
PY
  LAST_OUT=$(python3 "$GATE" --html-file "$TMP_HTML" 2>/dev/null)
  assert_eq "$1" "$5" "$(for f in status blocking in_scope follow_up process_gaps; do printf '%s' "$LAST_OUT" | json_field $f; done | tr '\n' ' ' | sed 's/ $//')"
}
styled "a PASS report in the new form" followup-only 結果 Findings "clean 0 0 2 False"
styled "a FAIL report in the new form" blocking 結果 Findings "not_clean 1 0 1 False"
styled "a FAIL report with In-scope fix rows" inscope 結果 Findings "not_clean 0 2 0 False"
styled "a summary that calls its first line a verdict" followup-only 結論 Findings "unparseable null null null null"
reason_has "... the reason is the second verdict" "verdict"
styled "the verdict line in the fold" followup-only 結果 Aggregate "unparseable null null null null"
styled "the requirements counted within a line of it" followup-only 結果 Findings "clean 0 0 2 False" " 3 / 3 requirements addressed。"
styled "a line of it that begins with that count is a second coverage line" followup-only '3 / 3 requirements addressed' Findings "unparseable 0 0 2 False"
styled "a summary that names Process Gaps: degraded, also without that section" followup-only 結果 Findings "clean 0 0 2 True" " 見 Process Gaps。"
# spectra-scenario: plain-summary / A verify report with a summary and a fold / where Process Gaps stands
only "the section right after a details block" True "5 / 6" "$Q" "<details><summary>x</summary><h3>Findings</h3><p>y</p></details>$(gaps "Process Gaps" "$(list "$GAP")")<h3>Rounds so far</h3><p>x</p>"
only "a details block right after the section" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")<details><summary>x</summary><h3>Findings</h3><p>y</p></details>"
# spectra-scenario: plain-summary / A verify report with a summary and a fold / what the summary may say about a missing review
said() { gaps 摘要 "$(list "<strong>結果</strong>：$1")"; gaps "Process Gaps" "$(list "$GAP")"; }
for w in '有一位審查者沒有交出結果。' 'One review is missing.'; do only "a summary that says: $w" True "5 / 6" "$Q" "$(said "$w")"; done
for w in 'one reviewer did not return a result' 'one reviewer gave no result' 'the seat failed' '5 / 6 reviewers' 'a self review' '由主流程代審'; do
  only "a summary that says: $w" False "5 / 6" "$Q" "$(said "$w")"
done
only "another seat" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "logic: Agent failed")")"
only "two reviewers short" False "4 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")"
only "no reviewer short" False "6 / 6" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")"
only "no reviewer at all" False "0 / 1" "$Q" "$(gaps "Process Gaps" "$(list "$GAP")")"
only "the seat was declined" False "5 / 6" "$C not run (declined by the user); severity 0 / 0 covered" "$(gaps "Process Gaps" "$(list "$GAP")")"
only "the seat was sent and failed" False "5 / 6" "$C not completed (exit 1); severity 0 / 0 covered" "$(gaps "Process Gaps" "$(list "$GAP")")"
ONE="$(gaps "Process Gaps" "$(list "$GAP")")"
AFTER=" (logic failed twice; the coordinator reviewed it)" only "more words in the reviewers line" False "5 / 6" "$Q" "$ONE"
AFTER=" (one seat had no quota)" only "… whatever they say" False "5 / 6" "$Q" "$ONE"
AFTER="." only "… or a full stop" False "5 / 6" "$Q" "$ONE"
AFTER="<br>5 / 6 reviewers completed" only "the reviewers line twice" False "5 / 6" "$Q" "$ONE"
AFTER="</p><p>Of these, 4 / 6 reviewers read all of it" only "another count of reviewers elsewhere" False "5 / 6" "$Q" "$ONE"
for said in "logic: Agent failed, coordinator fallback" "Logic: COORDINATOR reviewed it" "logic: self&#8209;review" "logic: self<br>review" \
  "the main session stood in for logic" "a stand-in reviewed logic" "logic: fallback review" "logic: the reviewer returned nothing" \
  "logic 由主 session 代審" "logic 這一席是自審"; do
  AFTER="<br>$said" only "a line that says who took the place of a seat: $said" False "5 / 6" "$Q" "$ONE"
done
only "… in a code block" False "5 / 6" "$Q" "<pre><code>logic: coordinator fallback</code></pre>$ONE"
only "… in a details block" False "5 / 6" "$Q" "<details><summary>x</summary><p>logic: coordinator fallback</p></details>$ONE"
AFTER="<br>understanding in full; the fallback path of the parser" only "words that only look like it" True "5 / 6" "$Q" "$ONE"
# #966: an agent that did not get to its end is no used-up quota
only "the agent's title in the place of the item" False "5 / 6" "$Q" "$(gaps "Process Gaps" "$(list "codex: cross-model agent did not complete — its quota is used up")")"
AFTER="<br>codex: cross-model agent did not complete" only "the agent's title elsewhere in the report" False "5 / 6" "$Q" "$ONE"
AFTER="<br>codex: $AGENT_SAYS" only "… with the body that names the title of a used-up quota" False "5 / 6" "$Q" "$ONE"
only "two Round check lines" False "5 / 6" "$Q</p><p>$Q" "$(gaps "Process Gaps" "$(list "$GAP")")"

print_summary
