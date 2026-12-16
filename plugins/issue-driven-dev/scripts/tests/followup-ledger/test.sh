#!/usr/bin/env bash
# followup-ledger suite (#753) — scripts/followup-ledger.py reads the follow-up
# ledger of a verified issue (`read`) and computes the comment that replaces it
# (`apply`). It never writes to GitHub: idd-verify posts what `apply` wrote.
#
# Contract (design.md of change idd-753-verify-followup-ledger):
#   read   one JSON line {status, comment_id, author, editable, rounds, rows, legacy, reason}
#          exit: found 0 · none 0 · error 3 · usage 64
#   apply  writes the comment to --out and prints
#          {status, action, comment_id, round, assigned, imported, reason}
#          exit: ok 0 · error 3 (no output file) · usage 64
#
# No network: comments come from --comments files, the account from --me.
# Expected values are literals written from the fixtures, not computed by the helper.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
LEDGER="$HERE/../../followup-ledger.py"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
T=$(mktemp -d "${TMPDIR:-/tmp}/followup-ledger-test.XXXXXX") || exit 1
trap 'rm -rf "$T"' EXIT
REPO="octo/demo"
HEAD_LINE='### Follow-up Findings Filed (v2.72.0+ #148)'

# mkc OUT [ID LOGIN ASSOC CREATED BODYFILE]... — a comments file in the shape the REST API returns.
mkc() {
  python3 - "$@" <<'PY'
import json, sys
out, rest = sys.argv[1], sys.argv[2:]
items = []
for i in range(0, len(rest), 5):
    cid, login, assoc, created, path = rest[i:i + 5]
    items.append({"id": int(cid), "user": {"login": login}, "author_association": assoc,
                  "created_at": created, "updated_at": created, "body": open(path, encoding="utf-8").read()})
json.dump(items, open(out, "w", encoding="utf-8"), ensure_ascii=False)
PY
}

# jget EXPR — evaluate EXPR over the JSON on stdin (as `d`) and print the result as JSON.
# EXPR is always a literal written in this file (never captured output), so eval sees only test-authored text.
jget() {
  python3 -c 'import json,sys
try:
    d = json.loads(sys.stdin.read())
except Exception:
    print("<not-json>"); sys.exit(0)
try:
    print(json.dumps(eval(sys.argv[1], {"d": d}), ensure_ascii=False))
except Exception as exc:
    print("<missing: %s>" % exc.__class__.__name__)' "$1"
}

# marked FILE JSON — a ledger comment whose first line carries JSON.
marked() { printf '<!-- idd:followup-ledger v1 %s -->\n%s\n\n(table)\n' "$2" "$HEAD_LINE" > "$1"; }

ROW778='{"id":"F1","issue":778,"title":"cache key","first":1,"last":1,"outcome":"filed"}'
ONE_ROW='{"rounds":[{"r":1,"report":7717807400}],"rows":['"$ROW778"']}'

echo "followup-ledger:"
[ -f "$LEDGER" ] || echo "  (helper missing: $LEDGER — every case below fails)"

# ---------------------------------------------------------------- read
# spec-example: verify-followup-ledger / which comment is the current ledger
marked "$T/m_valid.md" "$ONE_ROW"
printf '<!-- idd:followup-ledger v1 {not json -->\n%s\n' "$HEAD_LINE" > "$T/m_broken.md"
printf 'A note.\n\nline 3\nline 4\n<!-- idd:followup-ledger v1 %s -->\n' "$ONE_ROW" > "$T/m_quoted.md"

read_case() { # name comments-file want_status want_comment_id want_exit
  local out rc
  out=$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$2" --me alice 2>/dev/null); rc=$?
  assert_eq "read · $1: status" "\"$3\"" "$(printf '%s' "$out" | jget 'd["status"]')"
  assert_eq "read · $1: comment_id" "$4" "$(printf '%s' "$out" | jget 'd["comment_id"]')"
  assert_exit "read · $1: exit" "$5" "$rc"
  LAST_OUT="$out"
}
mkc "$T/c1.json" 10 mallory NONE 2026-12-01T00:00:00Z "$T/m_valid.md"
read_case "marker by an account without write access" "$T/c1.json" none null 0
mkc "$T/c2.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_quoted.md"
read_case "marker quoted on line 5" "$T/c2.json" none null 0
mkc "$T/c3.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_valid.md" 20 carol COLLABORATOR 2026-12-02T00:00:00Z "$T/m_valid.md"
read_case "two trusted ledgers: the newest" "$T/c3.json" found 20 0
mkc "$T/c4.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_valid.md" 20 dave CONTRIBUTOR 2026-12-02T00:00:00Z "$T/m_valid.md"
read_case "a newer one by a contributor is ignored" "$T/c4.json" found 10 0
assert_eq "read · found: the row comes from the first line" '[["F1", 778, "cache key", 1, 1]]' \
  "$(printf '%s' "$LAST_OUT" | jget '[[r["id"], r["issue"], r["title"], r["first"], r["last"]] for r in d["rows"]]')"
assert_eq "read · found: editable for the author" 'true' "$(printf '%s' "$LAST_OUT" | jget 'd["editable"]')"
mkc "$T/c5.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_valid.md" 20 alice OWNER 2026-12-02T00:00:00Z "$T/m_broken.md"
read_case "the newest is damaged: error, no fallback to the older" "$T/c5.json" error 20 3

# A bypass that is a list cannot be looked up; it is still an unreadable ledger (status error, exit 3), not a traceback.
marked "$T/m_listbypass.md" '{"rounds":[{"r":1,"report":7717807400,"bypass":[]}],"rows":['"$ROW778"']}'
mkc "$T/c6.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_listbypass.md"
read_case "a bypass that is a list" "$T/c6.json" error 10 3

python3 "$LEDGER" read --repo "$REPO" >/dev/null 2>&1; rc=$?
assert_exit "read · missing --issue: exit" 64 "$rc"
python3 "$LEDGER" read --repo 'not a repo' --issue 42 --comments "$T/c1.json" --me alice >/dev/null 2>&1; rc=$?
assert_exit "read · a repository that is not owner/name: exit" 64 "$rc"
python3 "$LEDGER" bogus >/dev/null 2>&1; rc=$?
assert_exit "an unknown command: exit" 64 "$rc"

# ---------------------------------------------------------------- apply
apply() { # comments report decisions-json [extra args...] → APPLY_OUT (stdout), APPLY_RC, body in $T/out.md
  local comments="$1" report="$2" decisions="$3"; shift 3
  printf '%s' "$decisions" > "$T/decisions.json"
  rm -f "$T/out.md"
  APPLY_OUT=$(python3 "$LEDGER" apply --repo "$REPO" --issue 42 --report-id "$report" --decisions "$T/decisions.json" \
              --out "$T/out.md" --comments "$comments" --me alice "$@" 2>/dev/null); APPLY_RC=$?
}
audit_lines() { awk 'f { print } /^Latest round \(R[0-9]+\):$/ { f = 1 }' "$1"; }

# spec-example: verify-followup-ledger / two rows after the second round
mkc "$T/one.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_valid.md"
apply "$T/one.json" 7724000001 '{"matched": ["F1"], "new": [{"title": "retry | loop", "issue": 801, "outcome": "filed"}], "bypass": null}'
assert_exit "apply · second round: exit" 0 "$APPLY_RC"
assert_eq "apply · second round: status" '"ok"' "$(printf '%s' "$APPLY_OUT" | jget 'd["status"]')"
assert_eq "apply · second round: round" '2' "$(printf '%s' "$APPLY_OUT" | jget 'd["round"]')"
assert_grep "apply · second round: line 1 is the marker" '<!-- idd:followup-ledger v1 {' "$(sed -n 1p "$T/out.md" 2>/dev/null)"
assert_eq "apply · second round: line 2 is the heading" "$HEAD_LINE" "$(sed -n 2p "$T/out.md" 2>/dev/null)"
assert_output_grep "apply · second round: the matched row" '| F1 | cache key | #778 | R1 | R2 |' "$T/out.md"
assert_output_grep "apply · second round: the new row, with its pipe escaped" '| F2 | retry \| loop | #801 | R2 | R2 |' "$T/out.md"
assert_eq "apply · second round: the audit lines" "$(printf 'Filed: #801\nAlready tracked: F1 (#778)')" "$(audit_lines "$T/out.md" 2>/dev/null)"

# spec-example: verify-followup-ledger / a title that would end the comment early
mkc "$T/empty.json"
apply "$T/empty.json" 7724000001 '{"matched": [], "new": [{"title": "drop --> and <b>", "issue": 802, "outcome": "filed"}], "bypass": null}'
LINE1=$(sed -n 1p "$T/out.md" 2>/dev/null)
assert_grep "apply · hostile title: > is written as an escape" '\u003e' "$LINE1"
assert_grep "apply · hostile title: < is written as an escape" '\u003c' "$LINE1"
assert_eq "apply · hostile title: one comment end on line 1" 1 "$(printf '%s' "$LINE1" | grep -o -- '-->' | wc -l | tr -d ' ')"
cp "$T/out.md" "$T/hostile.md" 2>/dev/null
mkc "$T/hostile.json" 30 alice OWNER 2026-12-03T00:00:00Z "$T/hostile.md"
assert_eq "apply · hostile title: read returns it unchanged" '"drop --> and <b>"' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/hostile.json" --me alice 2>/dev/null | jget 'd["rows"][0]["title"]')"

# spec-example: verify-followup-ledger / a title that looks like a mention
# The file goes through the real gh-egress.sh, with a gh on PATH that only prints how it was called.
mkdir -p "$T/bin"
printf '#!/bin/bash\nprintf "GH-CALLED"; printf " [%%s]" "$@"; echo\n' > "$T/bin/gh"
chmod +x "$T/bin/gh"
EGRESS="$PLUGIN/scripts/gh-egress.sh"
apply "$T/empty.json" 7724000001 '{"matched": [], "new": [{"title": "uses `@State` and @MainActor", "issue": 803, "outcome": "filed"}], "bypass": null}'
cp "$T/out.md" "$T/mention.md" 2>/dev/null
SENT=$(PATH="$T/bin:$PATH" bash "$EGRESS" comment 42 --repo "$REPO" --body-file "$T/mention.md" --scrub-attested warn 2>&1); rc=$?
assert_exit "egress · a title like a mention: comment exits" 0 "$rc"
assert_grep "egress · a title like a mention: comment reaches gh" 'GH-CALLED [issue] [comment] [42]' "$SENT"
SENT=$(PATH="$T/bin:$PATH" bash "$EGRESS" edit-comment 555 --repo "$REPO" --body-file "$T/mention.md" --scrub-attested warn 2>&1); rc=$?
assert_exit "egress · a title like a mention: edit-comment exits" 0 "$rc"
assert_grep "egress · a title like a mention: edit-comment reaches gh" 'GH-CALLED [api] [repos/octo/demo/issues/comments/555]' "$SENT"
assert_eq "apply · a title like a mention: no @ in the file" 0 "$(grep -c '@' "$T/mention.md")"
mkc "$T/mention.json" 30 alice OWNER 2026-12-03T00:00:00Z "$T/mention.md"
assert_eq "apply · a title like a mention: read returns it unchanged" '"uses `@State` and @MainActor"' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/mention.json" --me alice 2>/dev/null | jget 'd["rows"][0]["title"]')"

# spec-example: verify-followup-ledger / three rows survive an empty round
THREE='{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed"},{"id":"F2","issue":779,"title":"b","first":1,"last":1,"outcome":"filed"},{"id":"F3","issue":null,"title":"c","first":1,"last":1,"outcome":"skipped-a"}]}'
marked "$T/m_three.md" "$THREE"
mkc "$T/three.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_three.md"
apply "$T/three.json" 7724000001 '{"matched": [], "new": [], "bypass": null}'
cp "$T/out.md" "$T/after_empty.md" 2>/dev/null
mkc "$T/after_empty.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/after_empty.md"
assert_eq "apply · empty round: the three rows are unchanged" '[["F1", 778, 1, 1], ["F2", 779, 1, 1], ["F3", null, 1, 1]]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/after_empty.json" --me alice 2>/dev/null | jget '[[r["id"], r["issue"], r["first"], r["last"]] for r in d["rows"]]')"
assert_output_grep "apply · empty round: both reports are named" 'Rounds: R1 = comment 7717807400 · R2 = comment 7724000001' "$T/out.md"
assert_eq "apply · empty round: the audit lines" '(none surfaced)' "$(audit_lines "$T/out.md" 2>/dev/null)"
assert_output_grep "apply · empty round: a row without an issue shows a dash" '| F3 | c | — | R1 | R1 |' "$T/out.md"

# spec-example: verify-followup-ledger / identifiers continue after the highest one
GAP='{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed"},{"id":"F4","issue":781,"title":"d","first":1,"last":1,"outcome":"filed"}]}'
marked "$T/m_gap.md" "$GAP"
mkc "$T/gap.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_gap.md"
apply "$T/gap.json" 7724000001 '{"matched": [], "new": [{"title": "e", "issue": 810, "outcome": "filed"}, {"title": "f", "issue": 811, "outcome": "parked-b"}], "bypass": null}'
assert_eq "apply · identifiers continue after F4" '[{"id": "F5", "issue": 810}, {"id": "F6", "issue": 811}]' "$(printf '%s' "$APPLY_OUT" | jget 'd["assigned"]')"
assert_eq "apply · a parked finding keeps its IC_R011 line" \
  "$(printf 'Filed: #810\nSkipped: (b) infeasible — filed as #811 with parking-lot label')" "$(audit_lines "$T/out.md" 2>/dev/null)"

# spec-example: verify-followup-ledger / decisions that are refused
refused() { # name decisions-json
  apply "$T/one.json" 7724000001 "$2"
  assert_eq "apply · refused · $1: status" '"error"' "$(printf '%s' "$APPLY_OUT" | jget 'd["status"]')"
  assert_exit "apply · refused · $1: exit" 3 "$APPLY_RC"
  assert_file_absent "apply · refused · $1: no output file" "$T/out.md"
}
refused "an identifier that is not in the ledger" '{"matched": ["F9"], "new": [], "bypass": null}'
refused "skipped-a with an issue number" '{"matched": [], "new": [{"title": "x", "issue": 812, "outcome": "skipped-a"}], "bypass": null}'
refused "filed without an issue number" '{"matched": [], "new": [{"title": "x", "issue": null, "outcome": "filed"}], "bypass": null}'
refused "an outcome outside the four" '{"matched": [], "new": [{"title": "x", "issue": 813, "outcome": "done"}], "bypass": null}'
refused "decisions that are not JSON" '{not json'
refused "a bypass that is a list" '{"matched": [], "new": [], "bypass": []}'

# spec-example: verify-followup-ledger / the same report applied twice
TWICE='{"matched": [], "new": [{"title": "late write", "issue": 801, "outcome": "filed"}, {"title": "statistical race", "issue": null, "outcome": "skipped-a"}], "bypass": null}'
apply "$T/one.json" 7724000001 "$TWICE"
cp "$T/out.md" "$T/first.md" 2>/dev/null; R1=$(printf '%s' "$APPLY_OUT" | jget 'd["round"]')
mkc "$T/first.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/first.md"
apply "$T/first.json" 7724000001 "$TWICE"
R2=$(printf '%s' "$APPLY_OUT" | jget 'd["round"]')
require "apply · the same report twice: the second output equals the first" cmp -s "$T/first.md" "$T/out.md"
assert_eq "apply · the same report twice: the round is the same" "$R1" "$R2"
assert_eq "apply · the same report twice: that round is 2" '2' "$R2"

# spec-example: verify-followup-ledger / an unmarked comment is imported once
printf '%s\nFiled: #778, #779\n- Skipped: (b) infeasible — filed as #790 with parking-lot label\n' "$HEAD_LINE" > "$T/legacy.md"
printf '### Follow-up Findings Filed\nFiled: #999\n' > "$T/outsider.md"
mkc "$T/legacy.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy.md" 6 mallory NONE 2026-11-21T00:00:00Z "$T/outsider.md"
assert_eq "read · unmarked comments: legacy lists the trusted numbers" '[778, 779, 790]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/legacy.json" --me alice 2>/dev/null | jget 'd["legacy"]')"
printf '{"778": "cache key"}' > "$T/titles.json"
apply "$T/legacy.json" 7724000001 '{"matched": [], "new": [], "bypass": null}' --titles "$T/titles.json"
assert_eq "apply · import: imported" '[778, 779, 790]' "$(printf '%s' "$APPLY_OUT" | jget 'd["imported"]')"
assert_eq "apply · import: action" '"create"' "$(printf '%s' "$APPLY_OUT" | jget 'd["action"]')"
cp "$T/out.md" "$T/imported.md" 2>/dev/null
mkc "$T/imported.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy.md" 6 mallory NONE 2026-11-21T00:00:00Z "$T/outsider.md" \
  40 alice OWNER 2026-12-04T00:00:00Z "$T/imported.md"
assert_eq "apply · import: rows, titles and no issue 999" '[["F1", 778, "cache key"], ["F2", 779, ""], ["F3", 790, ""]]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/imported.json" --me alice 2>/dev/null | jget '[[r["id"], r["issue"], r["title"]] for r in d["rows"]]')"
assert_output_grep "apply · import: an imported row is shown as earlier" '| F2 |  | #779 | earlier | earlier |' "$T/out.md"
apply "$T/imported.json" 7724000002 '{"matched": [], "new": [], "bypass": null}'
assert_eq "apply · import: nothing is imported the second time" '[]' "$(printf '%s' "$APPLY_OUT" | jget 'd["imported"]')"
assert_eq "apply · import: the second time edits the ledger" '["edit", 40]' "$(printf '%s' "$APPLY_OUT" | jget '[d["action"], d["comment_id"]]')"

# spec-example: verify-followup-ledger / a finding that matches an imported issue
printf '%s\nFiled: #778, #779\n' "$HEAD_LINE" > "$T/legacy2.md"
mkc "$T/legacy2.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy2.md"
apply "$T/legacy2.json" 7724000001 '{"matched": [], "new": [{"title": "key collision", "issue": 778, "outcome": "filed"}], "bypass": null}' --titles "$T/titles.json"
assert_eq "apply · match with legacy: imported, and nothing assigned" '[[778, 779], []]' "$(printf '%s' "$APPLY_OUT" | jget '[d["imported"], d["assigned"]]')"
assert_output_grep "apply · match with legacy: the imported row keeps its title and moves to this round" '| F1 | cache key | #778 | earlier | R1 |' "$T/out.md"
assert_output_grep "apply · match with legacy: the other imported row does not move" '| F2 |  | #779 | earlier | earlier |' "$T/out.md"
assert_eq "apply · match with legacy: the audit lines" "$(printf '(none surfaced)\nAlready tracked: F1 (#778)')" "$(audit_lines "$T/out.md" 2>/dev/null)"

# spec-example: verify-followup-ledger / which action apply reports
NOTHING='{"matched": [], "new": [], "bypass": null}'
apply "$T/empty.json" 7724000001 '{"matched": [], "new": [{"title": "x", "issue": 820, "outcome": "filed"}], "bypass": null}'
assert_eq "apply · action: no ledger" '["create", null]' "$(printf '%s' "$APPLY_OUT" | jget '[d["action"], d["comment_id"]]')"
apply "$T/one.json" 7724000001 "$NOTHING"
assert_eq "apply · action: the session account posted it" '["edit", 20]' "$(printf '%s' "$APPLY_OUT" | jget '[d["action"], d["comment_id"]]')"
TWO='{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed"},{"id":"F2","issue":779,"title":"b","first":1,"last":1,"outcome":"filed"}]}'
marked "$T/m_two.md" "$TWO"
mkc "$T/bob.json" 20 bob MEMBER 2026-12-01T00:00:00Z "$T/m_two.md"
apply "$T/bob.json" 7724000001 "$NOTHING"
assert_eq "apply · action: another maintainer posted it" '["create", null]' "$(printf '%s' "$APPLY_OUT" | jget '[d["action"], d["comment_id"]]')"
assert_output_grep "apply · action: the new comment carries row F1" '| F1 | a | #778 | R1 | R1 |' "$T/out.md"
assert_output_grep "apply · action: the new comment carries row F2" '| F2 | b | #779 | R1 | R1 |' "$T/out.md"

# spec-example: verify-followup-ledger / a ledger past the size limit
python3 - "$T/m_big.md" "$HEAD_LINE" <<'PY'
import json, sys
rows = [{"id": "F%d" % i, "issue": 1000 + i, "title": "t" * 120, "first": 1, "last": 1, "outcome": "filed"} for i in range(1, 301)]
data = json.dumps({"rounds": [{"r": 1, "report": 7717807400}], "rows": rows}, separators=(",", ":"))
open(sys.argv[1], "w", encoding="utf-8").write("<!-- idd:followup-ledger v1 %s -->\n%s\n" % (data, sys.argv[2]))
PY
mkc "$T/big.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_big.md"
apply "$T/big.json" 7724000001 '{"matched": [], "new": [{"title": "one more", "issue": 2000, "outcome": "filed"}], "bypass": null}'
assert_eq "apply · size limit: status" '"error"' "$(printf '%s' "$APPLY_OUT" | jget 'd["status"]')"
assert_grep "apply · size limit: the reason names the limit" '60000' "$(printf '%s' "$APPLY_OUT" | jget 'd["reason"]')"
assert_exit "apply · size limit: exit" 3 "$APPLY_RC"
assert_file_absent "apply · size limit: no output file" "$T/out.md"

# The helper computes; idd-verify posts through gh-egress.sh. It runs gh only to read: the comments
# (`gh api <path> --paginate`, a GET) and the account. No sub-command of gh that writes may appear.
SRC=$(cat "$LEDGER" 2>/dev/null)
require "the helper exists" test -n "$SRC"
refute_grep_re "the helper does not post a comment" '"issue", *"(comment|create|edit|close)"' "$SRC"
refute_grep_re "the helper sends no request with a method or a field" '"(-X|--method|-f|-F|--field|--raw-field|--input)"' "$SRC"

# ---------------------------------------------------------------- the close stage
# spec-example: verify-followup-ledger / a rewritten ledger does not stop the close stage
others() { # login → prints "ok" or the reason check_others raised
  python3 - "$PLUGIN/scripts/lib" "$1" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
from ghread import Stop, parse_iso
from intent import check_others
since = parse_iso("2026-12-15T05:00:00Z")
comment = {"login": sys.argv[2], "type": "User", "created_at": "2026-12-14T09:00:00Z",
           "updated_at": "2026-12-15T05:20:00Z",
           "body": "<!-- idd:followup-ledger v1 {} -->\n### Follow-up Findings Filed (v2.72.0+ #148)\n"}
meta = {"state": "OPEN", "userContentEdits": {"totalCount": 0, "nodes": []},
        "timelineItems": {"totalCount": 0, "filteredCount": 0, "nodes": []}}
try:
    check_others("alice", since, [comment], meta)
    print("ok")
except Stop as exc:
    print("stop: %s" % exc)
PY
}
assert_eq "check_others · a ledger the session account rewrote during the run" 'ok' "$(others alice 2>&1)"
assert_grep "check_others · the same comment by another account stops the run" 'stop: bob commented on the issue (or edited a comment)' "$(others bob 2>&1)"

# ---------------------------------------------------------------- the skill and the reference
SKILL="$PLUGIN/skills/idd-verify/SKILL.md"
REF="$PLUGIN/references/ic-r011-checkpoint.md"
STEP5B=$(awk '/^#### Step 5b:/ { f = 1 } /^#### Step 5c:/ { f = 0 } f' "$SKILL")
require "Step 5b is found in the skill" test -n "$STEP5B"
pos() { # needle → the line of its first occurrence in Step 5b, or 0
  printf '%s\n' "$STEP5B" | grep -n -F -- "$1" | head -n 1 | cut -d: -f1 | grep . || echo 0
}

# spec-example: verify-followup-ledger / Step 5b names the ledger steps in order
P_READ=$(pos 'followup-ledger.py" read'); P_IC=$(pos 'per IC_R011'); P_APPLY=$(pos 'followup-ledger.py" apply')
require "Step 5b runs read" test "$P_READ" -gt 0
require "Step 5b runs apply" test "$P_APPLY" -gt 0
assert_grep "Step 5b: an uncertain match is a new finding" '拿不準就當成新的' "$STEP5B"
assert_grep "Step 5b rewrites through gh-egress" 'gh-egress.sh" edit-comment' "$STEP5B"
require "Step 5b: read comes before filing through IC_R011" test "$P_READ" -gt 0 -a "$P_READ" -lt "$P_IC"
require "Step 5b: apply comes after filing through IC_R011" test "$P_IC" -gt 0 -a "$P_IC" -lt "$P_APPLY"
refute_grep_re "Step 5b does not write the ledger with gh api" 'gh api [^|]*(-X|--method)' "$STEP5B"

# spec-example: verify-followup-ledger / Step 5b says how to record a match with an issue in legacy
L_LEGACY=$(printf '%s\n' "$STEP5B" | grep -F '對到 `legacy` 列出的 issue')
require "Step 5b has one rule for a match with legacy" test "$(printf '%s\n' "$L_LEGACY" | grep -c .)" -eq 1
assert_grep "Step 5b: a match with legacy goes into new with that number" '寫進 `new`' "$L_LEGACY"
assert_grep "Step 5b: a match with legacy has the outcome filed" '`outcome` 寫 `filed`' "$L_LEGACY"
assert_grep "Step 5b: a match with legacy files no issue" '不再開 issue' "$L_LEGACY"
assert_grep "Step 5b: a match with legacy goes to the ledger of the issue that lists it" '列出它的那一張' "$L_LEGACY"

# spec-example: verify-followup-ledger / the lowest-numbered issue takes a finding that belongs to no section
assert_grep "Step 5b: every verified issue's ledger is read before matching" '每一張被驗證的 issue 的對照表' "$STEP5B"
assert_grep "Step 5b: a finding of no section goes to the lowest number" '號碼最小' "$STEP5B"
assert_grep "Step 5b: the numbers are compared as integers" '以整數比較' "$STEP5B"

# spec-example: verify-followup-ledger / Step 5b states the fallback
assert_grep "Step 5b: a non-zero exit falls back" '結束碼不是 0' "$STEP5B"
assert_grep "Step 5b: the fallback comment has no marker" '不帶標記' "$STEP5B"
assert_grep "Step 5b: a ledger gh-egress refuses" '`gh-egress.sh` 拒絕' "$STEP5B"
assert_grep "Step 5b: the fallback is reported" '對照表沒有更新' "$STEP5B"
SEC42=$(awk '/^### 4\.2 / { f = 1 } /^### 4\.3 / { f = 0 } f' "$REF")
assert_grep "the reference lists the new audit literal" 'Already tracked: F<n> (#<issue>)' "$SEC42"

print_summary "followup-ledger"
