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
HEAD_LINE='### Follow-up Findings Filed'

# The helper asks GitHub two things besides the comments and the login, and nothing else: whether an account can
# write to the repository (#771), and which issues carry a follow-up key (#768). Both go through this stub, named
# by the seam of lib/ghread.py (IDD_CLOSE_STAGE_TEST=1 + IDD_GH), so no case of this suite reaches the network.
#   repos/<o>/<r>/collaborators/<login>/permission   alice, bob, carol: write · ghost: the call fails · others: read
#   user                                             fails (the cases pass --me)
#   repos/<o>/<r>                                    full_name, from $STUB_FULL_NAME (the call fails when unset)
#   search/issues?…                                  the file $STUB_SEARCH (the call fails when unset)
# Every call is appended to $STUB_LOG.
cat > "$T/stub-gh" <<'SH'
#!/bin/bash
echo "$*" >> "$STUB_LOG"
[ "${1:-}" = api ] || exit 1
path="${2:-}"
case "$path" in
  repos/*/collaborators/*/permission)
    login="${path%/permission}"; login="${login##*/}"
    case "$login" in
      alice|bob|carol) echo '{"permission": "write", "role_name": "write"}' ;;
      ghost) echo "gh: could not read" >&2; exit 1 ;;
      *) echo '{"permission": "read", "role_name": "read"}' ;;
    esac ;;
  search/issues*) [ -n "${STUB_SEARCH:-}" ] && [ -f "$STUB_SEARCH" ] || exit 1; cat "$STUB_SEARCH" ;;
  repos/*/*/*) exit 1 ;;
  repos/*/*) [ -n "${STUB_FULL_NAME:-}" ] || exit 1; printf '{"full_name": "%s"}\n' "$STUB_FULL_NAME" ;;
  *) exit 1 ;;
esac
SH
chmod +x "$T/stub-gh"
export IDD_CLOSE_STAGE_TEST=1 IDD_GH="$T/stub-gh" STUB_LOG="$T/gh-stub.log"
unset STUB_SEARCH STUB_FULL_NAME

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

# spec-example: verify-followup-ledger / an association is not write access
# reader is a member of the organisation who can only read the repository; ghost's permission cannot be looked up.
printf '%s\nFiled: #901\n' "$HEAD_LINE" > "$T/legacy_reader.md"
marked "$T/m_forged.md" '{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":991,"title":"forged","first":1,"last":1,"outcome":"filed"}]}'
mkc "$T/w1.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_valid.md" 20 reader MEMBER 2026-12-02T00:00:00Z "$T/m_forged.md" \
  21 reader MEMBER 2026-12-03T00:00:00Z "$T/legacy_reader.md"
read_case "a newer ledger by a member who can only read is ignored" "$T/w1.json" found 10 0
assert_eq "read · a member who can only read: the rows are the owner's, and nothing of the member's is imported" '[[778], []]' \
  "$(printf '%s' "$LAST_OUT" | jget '[[r["issue"] for r in d["rows"]], d["legacy"]]')"
assert_eq "read · the session account can write: writer" 'true' "$(printf '%s' "$LAST_OUT" | jget 'd["writer"]')"
mkc "$T/w2.json" 20 reader MEMBER 2026-12-02T00:00:00Z "$T/m_forged.md"
read_case "the only ledger is by a member who can only read" "$T/w2.json" none null 0
# the permission of an author cannot be looked up: which comment is the ledger is not known, so nothing may be filed
mkc "$T/w3.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_valid.md" 20 ghost MEMBER 2026-12-02T00:00:00Z "$T/m_forged.md"
read_case "the permission of a ledger's author cannot be looked up" "$T/w3.json" error null 3
assert_eq "read · permission unknown: no rows, and legacy is null" '[[], null]' "$(printf '%s' "$LAST_OUT" | jget '[d["rows"], d["legacy"]]')"
assert_grep "read · permission unknown: the reason names the account" 'ghost' "$(printf '%s' "$LAST_OUT" | jget 'd["reason"]')"
mkc "$T/w4.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_valid.md" 20 ghost MEMBER 2026-12-02T00:00:00Z "$T/legacy_reader.md"
read_case "the permission of an unmarked comment's author cannot be looked up" "$T/w4.json" error 10 3
assert_eq "read · permission unknown (unmarked comment): legacy is null" 'null' "$(printf '%s' "$LAST_OUT" | jget 'd["legacy"]')"
# one call for each author, none for an author the association already rules out, none for a comment that is no candidate
printf 'An ordinary comment.\n' > "$T/plain.md"
mkc "$T/w5.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_valid.md" 11 alice OWNER 2026-12-02T00:00:00Z "$T/legacy_reader.md" \
  12 alice OWNER 2026-12-03T00:00:00Z "$T/m_valid.md" 13 mallory NONE 2026-12-04T00:00:00Z "$T/m_forged.md" \
  14 carol COLLABORATOR 2026-12-05T00:00:00Z "$T/plain.md"
: > "$STUB_LOG"
python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/w5.json" --me bob >/dev/null 2>&1
assert_eq "read · permission: one call for each author that is a candidate, and one for the session account" \
  'api repos/octo/demo/collaborators/alice/permission|api repos/octo/demo/collaborators/bob/permission' \
  "$(sort "$STUB_LOG" | tr '\n' '|' | sed 's/|$//')"
# the session account: writer is what GitHub says, null when it cannot be looked up
assert_eq "read · the session account can only read: writer" 'false' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/c3.json" --me reader 2>/dev/null | jget 'd["writer"]')"
assert_eq "read · the permission of the session account cannot be looked up: writer" 'null' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/c3.json" --me ghost 2>/dev/null | jget 'd["writer"]')"
# a login that could not be one of GitHub's is not put into a request path, and is not trusted
mkc "$T/w6.json" 10 '../../x' OWNER 2026-12-01T00:00:00Z "$T/m_valid.md"
: > "$STUB_LOG"
read_case "a login that is not a GitHub login" "$T/w6.json" none null 0
assert_eq "read · a login that is not a GitHub login: no permission call for it" 0 "$(grep -c 'x/permission' "$STUB_LOG")"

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
apply "$T/one.json" 7724000001 '{"matched": ["F1"], "new": [{"key": "k1", "severity": "LOW", "title": "retry | loop", "issue": 801, "outcome": "filed"}], "bypass": null}'
assert_exit "apply · second round: exit" 0 "$APPLY_RC"
assert_eq "apply · second round: status" '"ok"' "$(printf '%s' "$APPLY_OUT" | jget 'd["status"]')"
assert_eq "apply · second round: round" '2' "$(printf '%s' "$APPLY_OUT" | jget 'd["round"]')"
assert_grep "apply · second round: line 1 is the marker" '<!-- idd:followup-ledger v1 {' "$(sed -n 1p "$T/out.md" 2>/dev/null)"
assert_eq "apply · second round: line 2 is the heading" "$HEAD_LINE" "$(sed -n 2p "$T/out.md" 2>/dev/null)"
assert_output_grep "apply · second round: the matched row" '| F1 | — | cache key | #778 | R1 | R2 |  |' "$T/out.md"
assert_output_grep "apply · second round: the new row, with its pipe escaped" '| F2 | LOW | retry \| loop | #801 | R2 | R2 |  |' "$T/out.md"
assert_eq "apply · second round: the audit lines" "$(printf 'Filed: #801\nAlready tracked: F1 (#778)')" "$(audit_lines "$T/out.md" 2>/dev/null)"

# spec-example: verify-followup-ledger / a title that would end the comment early
mkc "$T/empty.json"
apply "$T/empty.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "drop --> and <b>", "issue": 802, "outcome": "filed"}], "bypass": null}'
LINE1=$(sed -n 1p "$T/out.md" 2>/dev/null)
assert_grep "apply · hostile title: > is written as an escape" '\u003e' "$LINE1"
assert_grep "apply · hostile title: < is written as an escape" '\u003c' "$LINE1"
assert_eq "apply · hostile title: one comment end on line 1" 1 "$(printf '%s' "$LINE1" | grep -o -- '-->' | wc -l | tr -d ' ')"
cp "$T/out.md" "$T/hostile.md" 2>/dev/null
mkc "$T/hostile.json" 30 alice OWNER 2026-12-03T00:00:00Z "$T/hostile.md"
assert_eq "apply · hostile title: read returns it unchanged" '"drop --> and <b>"' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/hostile.json" --me alice 2>/dev/null | jget 'd["rows"][0]["title"]')"

# spec-example: verify-followup-ledger / a title that would hide the rest of the table
# On GitHub a `<!--` in a cell opens an HTML comment: the rest of the table and the audit lines are not shown (#766).
apply "$T/empty.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "see <!-- here", "issue": 804, "outcome": "filed"}, {"key": "k2", "severity": "LOW", "title": "a <details> block", "issue": null, "outcome": "not-filed", "reason": "refused: <script> in the body"}], "bypass": null}'
assert_exit "apply · a title with <!--: exit" 0 "$APPLY_RC"
assert_output_grep "apply · a title with <!--: the cell holds no <" '| F1 | LOW | see ＜!-- here | #804 | R1 | R1 |  |' "$T/out.md"
assert_output_grep "apply · a reason with a tag: the note holds no <" '| F2 | LOW | a ＜details> block | — | R1 | R1 | not filed: refused: ＜script> in the body |' "$T/out.md"
assert_eq "apply · a title with <!--: the audit lines hold no <" "$(printf 'Filed: #804\nNot filed: a ＜details> block — refused: ＜script> in the body')" "$(audit_lines "$T/out.md" 2>/dev/null)"
assert_eq "apply · a title with <!--: below the first line the comment holds no <" 0 "$(sed 1d "$T/out.md" | grep -c '<')"
assert_eq "apply · a title with <!--: the first line holds one <, that of the marker" 1 "$(sed -n 1p "$T/out.md" | grep -o '<' | wc -l | tr -d ' ')"
cp "$T/out.md" "$T/lt.md" 2>/dev/null; mkc "$T/lt.json" 30 alice OWNER 2026-12-03T00:00:00Z "$T/lt.md"
assert_eq "apply · a title with <!--: read returns the titles and the reason unchanged" '["see <!-- here", "a <details> block", "refused: <script> in the body"]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/lt.json" --me alice 2>/dev/null | jget '[d["rows"][0]["title"], d["rows"][1]["title"], d["rows"][1]["reason"]]')"

# spec-example: verify-followup-ledger / a title that looks like a mention
# The file goes through the real gh-egress.sh, with a gh on PATH that only prints how it was called.
mkdir -p "$T/bin"
printf '#!/bin/bash\n{ printf "GH-CALLED"; printf " [%%s]" "$@"; echo; } >> "%s"\necho "https://github.com/$(echo "$2" | cut -d/ -f2,3)/issues/42"\n' "$T/gh.log" > "$T/bin/gh"
chmod +x "$T/bin/gh"
EGRESS="$PLUGIN/scripts/gh-egress.sh"
apply "$T/empty.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "uses `@State` and @MainActor", "issue": 803, "outcome": "filed"}], "bypass": null}'
cp "$T/out.md" "$T/mention.md" 2>/dev/null
SENT=$(PATH="$T/bin:$PATH" bash "$EGRESS" comment 42 --repo "$REPO" --body-file "$T/mention.md" --scrub-attested warn 2>&1); rc=$?
SENT="$SENT $(cat "$T/gh.log" 2>/dev/null)"
assert_exit "egress · a title like a mention: comment exits" 0 "$rc"
assert_grep "egress · a title like a mention: comment reaches gh" 'GH-CALLED [api] [repos/octo/demo/issues/42/comments] [-X] [POST]' "$SENT"
SENT=$(PATH="$T/bin:$PATH" bash "$EGRESS" edit-comment 555 --repo "$REPO" --body-file "$T/mention.md" --scrub-attested warn 2>&1); rc=$?
SENT="$SENT $(cat "$T/gh.log" 2>/dev/null)"
assert_exit "egress · a title like a mention: edit-comment exits" 0 "$rc"
assert_grep "egress · a title like a mention: edit-comment reaches gh" 'GH-CALLED [api] [repos/octo/demo/issues/comments/555] [-X] [PATCH]' "$SENT"
assert_eq "apply · a title like a mention: no @ in the file" 0 "$(grep -c '@' "$T/mention.md")"
mkc "$T/mention.json" 30 alice OWNER 2026-12-03T00:00:00Z "$T/mention.md"
assert_eq "apply · a title like a mention: read returns it unchanged" '"uses `@State` and @MainActor"' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/mention.json" --me alice 2>/dev/null | jget 'd["rows"][0]["title"]')"

# spec-example: verify-followup-ledger / three rows survive an empty round
THREE='{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed","severity":"HIGH","refuted":1,"filed":1},{"id":"F2","issue":779,"title":"b","first":1,"last":1,"outcome":"filed","filed":null},{"id":"F3","issue":null,"title":"c","first":1,"last":1,"outcome":"skipped-a","severity":"LOW","reason":"why not","filed":null}]}'
marked "$T/m_three.md" "$THREE"
mkc "$T/three.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_three.md"
apply "$T/three.json" 7724000001 '{"matched": [], "new": [], "bypass": null}'
cp "$T/out.md" "$T/after_empty.md" 2>/dev/null
mkc "$T/after_empty.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/after_empty.md"
assert_eq "apply · empty round: the three rows are unchanged, every field" '[["F1", 778, "a", 1, 1, "filed", "HIGH", null, 1, 1], ["F2", 779, "b", 1, 1, "filed", null, null, null, null], ["F3", null, "c", 1, 1, "skipped-a", "LOW", "why not", null, null]]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/after_empty.json" --me alice 2>/dev/null | jget '[[r[k] for k in ("id", "issue", "title", "first", "last", "outcome", "severity", "reason", "refuted", "filed")] for r in d["rows"]]')"
# a row that has an issue and filed null stays that way: the same report and decisions give the same text again (round 2, row 5)
cp "$T/out.md" "$T/empty1.md" 2>/dev/null
apply "$T/after_empty.json" 7724000001 '{"matched": [], "new": [], "bypass": null}'
require "apply · empty round: applied again, the output is the same" cmp -s "$T/empty1.md" "$T/out.md"
assert_output_grep "apply · empty round: both reports are named" 'Rounds: R1 = comment 7717807400 · R2 = comment 7724000001' "$T/out.md"
assert_eq "apply · empty round: the audit lines" '(none surfaced)' "$(audit_lines "$T/out.md" 2>/dev/null)"
assert_output_grep "apply · empty round: a row without an issue shows a dash" '| F3 | LOW | c | — | R1 | R1 | not filed: why not |' "$T/out.md"

# spec-example: verify-followup-ledger / identifiers continue after the highest one
GAP='{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed"},{"id":"F4","issue":781,"title":"d","first":1,"last":1,"outcome":"filed"}]}'
marked "$T/m_gap.md" "$GAP"
mkc "$T/gap.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_gap.md"
apply "$T/gap.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "e", "issue": 810, "outcome": "filed"}, {"key": "k2", "severity": "LOW", "title": "f", "issue": 811, "outcome": "filed"}], "bypass": null}'
assert_eq "apply · identifiers continue after F4" '[{"id": "F5", "issue": 810}, {"id": "F6", "issue": 811}]' "$(printf '%s' "$APPLY_OUT" | jget 'd["assigned"]')"
apply "$T/gap.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "e", "issue": 810, "outcome": "filed"}, {"key": "k2", "severity": "LOW", "title": "f", "issue": 811, "outcome": "parked-b"}], "bypass": null}'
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
refused "skipped-a with an issue number" '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "x", "issue": 812, "outcome": "skipped-a", "reason": "seen once"}], "bypass": null}'
refused "filed without an issue number" '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "x", "issue": null, "outcome": "filed"}], "bypass": null}'
refused "an outcome outside the four" '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "x", "issue": 813, "outcome": "done"}], "bypass": null}'
refused "decisions that are not JSON" '{not json'
refused "a bypass that is a list" '{"matched": [], "new": [], "bypass": []}'

# spec-example: verify-followup-ledger / the same report applied twice
TWICE='{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "late write", "issue": 801, "outcome": "filed"}, {"key": "k2", "severity": "LOW", "title": "statistical race", "issue": null, "outcome": "skipped-a", "reason": "seen once, no reproduction"}], "bypass": null}'
apply "$T/one.json" 7724000001 "$TWICE"
cp "$T/out.md" "$T/first.md" 2>/dev/null; R1=$(printf '%s' "$APPLY_OUT" | jget 'd["round"]')
mkc "$T/first.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/first.md"
apply "$T/first.json" 7724000001 "$TWICE"
R2=$(printf '%s' "$APPLY_OUT" | jget 'd["round"]')
require "apply · the same report twice: the second output equals the first" cmp -s "$T/first.md" "$T/out.md"
assert_eq "apply · the same report twice: the round is the same" "$R1" "$R2"
assert_eq "apply · the same report twice: that round is 2" '2' "$R2"

# spec-example: verify-followup-ledger / an unmarked comment is imported once
printf '%s\nFiled: #778, #779\nSkipped: (b) infeasible — filed as #790 with parking-lot label\n' "$HEAD_LINE" > "$T/legacy.md"
printf '%s\n- Filed: #778\n- Skipped: (c) blocked-on-external — filed as #791 with parking-lot label\n' "$HEAD_LINE" > "$T/legacy_list.md"
mkc "$T/legacy_list.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy_list.md"
assert_eq "read · unmarked comments: lines with a list marker are read too" '[778, 791]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/legacy_list.json" --me alice 2>/dev/null | jget 'd["legacy"]')"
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
assert_output_grep "apply · import: an imported row is shown as earlier" '| F2 | — |  | #779 | earlier | earlier |  |' "$T/out.md"
apply "$T/imported.json" 7724000002 '{"matched": [], "new": [], "bypass": null}'
assert_eq "apply · import: nothing is imported the second time" '[]' "$(printf '%s' "$APPLY_OUT" | jget 'd["imported"]')"
assert_eq "apply · import: the second time edits the ledger" '["edit", 40]' "$(printf '%s' "$APPLY_OUT" | jget '[d["action"], d["comment_id"]]')"

# spec-example: verify-followup-ledger / a finding that matches an imported issue
printf '%s\nFiled: #778, #779\n' "$HEAD_LINE" > "$T/legacy2.md"
mkc "$T/legacy2.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy2.md"
apply "$T/legacy2.json" 7724000001 '{"matched": [], "legacy": [778, 778], "new": [], "bypass": null}' --titles "$T/titles.json"
assert_eq "apply · match with legacy: imported, and nothing assigned" '[[778, 779], []]' "$(printf '%s' "$APPLY_OUT" | jget '[d["imported"], d["assigned"]]')"
assert_output_grep "apply · match with legacy: the imported row keeps its title and moves to this round" '| F1 | — | cache key | #778 | earlier | R1 |  |' "$T/out.md"
assert_output_grep "apply · match with legacy: the other imported row does not move" '| F2 | — |  | #779 | earlier | earlier |  |' "$T/out.md"
assert_eq "apply · match with legacy: the audit lines" "$(printf '(none surfaced)\nAlready tracked: F1 (#778)')" "$(audit_lines "$T/out.md" 2>/dev/null)"

# spec-example: verify-followup-ledger / which action apply reports
NOTHING='{"matched": [], "new": [], "bypass": null}'
apply "$T/empty.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "x", "issue": 820, "outcome": "filed"}], "bypass": null}'
assert_eq "apply · action: no ledger" '["create", null]' "$(printf '%s' "$APPLY_OUT" | jget '[d["action"], d["comment_id"]]')"
apply "$T/one.json" 7724000001 "$NOTHING"
assert_eq "apply · action: the session account posted it" '["edit", 20]' "$(printf '%s' "$APPLY_OUT" | jget '[d["action"], d["comment_id"]]')"
TWO='{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed"},{"id":"F2","issue":779,"title":"b","first":1,"last":1,"outcome":"filed"}]}'
marked "$T/m_two.md" "$TWO"
mkc "$T/bob.json" 20 bob MEMBER 2026-12-01T00:00:00Z "$T/m_two.md"
apply "$T/bob.json" 7724000001 "$NOTHING"
assert_eq "apply · action: another maintainer posted it" '["create", null]' "$(printf '%s' "$APPLY_OUT" | jget '[d["action"], d["comment_id"]]')"
assert_output_grep "apply · action: the new comment carries row F1" '| F1 | — | a | #778 | R1 | R1 |  |' "$T/out.md"
cp "$T/out.md" "$T/moved.md" 2>/dev/null
mkc "$T/moved.json" 20 bob MEMBER 2026-12-01T00:00:00Z "$T/m_two.md" 30 alice OWNER 2026-12-05T00:00:00Z "$T/moved.md"
assert_eq "apply · action: read on the new comment returns both rows" '[["F1", 778, "a"], ["F2", 779, "b"]]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/moved.json" --me alice 2>/dev/null | jget '[[r["id"], r["issue"], r["title"]] for r in d["rows"]]')"
assert_output_grep "apply · action: the new comment carries row F2" '| F2 | — | b | #779 | R1 | R1 |  |' "$T/out.md"

# spec-example: verify-followup-ledger / a session account without write access
apply_as() { # me comments report decisions-json → APPLY_OUT, APPLY_RC
  printf '%s' "$4" > "$T/decisions.json"; rm -f "$T/out.md"
  APPLY_OUT=$(python3 "$LEDGER" apply --repo "$REPO" --issue 42 --report-id "$3" --decisions "$T/decisions.json" \
              --out "$T/out.md" --comments "$2" --me "$1" 2>/dev/null); APPLY_RC=$?
}
for who in reader ghost; do
  apply_as "$who" "$T/one.json" 7724000001 "$NOTHING"
  assert_exit "apply · the session account $who cannot write, or it cannot be checked: exit" 3 "$APPLY_RC"
  assert_eq "apply · the session account $who: status" '"error"' "$(printf '%s' "$APPLY_OUT" | jget 'd["status"]')"
  assert_grep "apply · the session account $who: the reason says write access" 'write access' "$(printf '%s' "$APPLY_OUT" | jget 'd["reason"]')"
  assert_file_absent "apply · the session account $who: no output file" "$T/out.md"
done

# spec-example: verify-followup-ledger / a ledger past the size limit
python3 - "$T/m_big.md" "$HEAD_LINE" <<'PY'
import json, sys
rows = [{"id": "F%d" % i, "issue": 1000 + i, "title": "t" * 120, "first": 1, "last": 1, "outcome": "filed"} for i in range(1, 301)]
data = json.dumps({"rounds": [{"r": 1, "report": 7717807400}], "rows": rows}, separators=(",", ":"))
open(sys.argv[1], "w", encoding="utf-8").write("<!-- idd:followup-ledger v1 %s -->\n%s\n" % (data, sys.argv[2]))
PY
mkc "$T/big.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_big.md"
apply "$T/big.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "one more", "issue": 2000, "outcome": "filed"}], "bypass": null}'
assert_eq "apply · size limit: status" '"error"' "$(printf '%s' "$APPLY_OUT" | jget 'd["status"]')"
assert_grep "apply · size limit: the reason names the limit" '60000' "$(printf '%s' "$APPLY_OUT" | jget 'd["reason"]')"
assert_exit "apply · size limit: exit" 3 "$APPLY_RC"
assert_file_absent "apply · size limit: no output file" "$T/out.md"

# ---------------------------------------------------------------- fix round 1 (idd-753-fix1)
# spec-example: verify-followup-ledger / a row with severity, a reason and a refutation
SEV='{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed","severity":"HIGH"},{"id":"F2","issue":null,"title":"b","first":1,"last":1,"outcome":"skipped-a","severity":"LOW","reason":"seen once"}]}'
marked "$T/m_sev.md" "$SEV"
mkc "$T/sev.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_sev.md"
apply "$T/sev.json" 7724000001 '{"matched": [], "refuted": ["F1"], "new": [{"key": "k1", "severity": "MEDIUM", "title": "c", "issue": null, "outcome": "skipped-a", "reason": "cannot act | yet"}], "bypass": null}'
assert_exit "apply · refuted: exit" 0 "$APPLY_RC"
assert_output_grep "apply · the table has the severity and note columns" '| ID | Severity | Finding | Issue | First | Last | Note |' "$T/out.md"
assert_output_grep "apply · refuted: the row says in which round" '| F1 | HIGH | a | #778 | R1 | R1 | judged not valid in R2 |' "$T/out.md"
assert_output_grep "apply · a row that was not filed keeps its reason" '| F2 | LOW | b | — | R1 | R1 | not filed: seen once |' "$T/out.md"
assert_output_grep "apply · a new skipped row shows its reason, pipe escaped" '| F3 | MEDIUM | c | — | R2 | R2 | not filed: cannot act \| yet |' "$T/out.md"
assert_eq "apply · refuted: the audit lines" "$(printf 'Skipped: (a) unactionable observation (F3)\nJudged not valid: F1')" "$(audit_lines "$T/out.md" 2>/dev/null)"
cp "$T/out.md" "$T/sev2.md" 2>/dev/null
mkc "$T/sev2.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/sev2.md"
assert_eq "read · severity, reason and refuted come back" '[["F1", "HIGH", null, 2], ["F2", "LOW", "seen once", null], ["F3", "MEDIUM", "cannot act | yet", null]]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/sev2.json" --me alice 2>/dev/null | jget '[[r["id"], r["severity"], r["reason"], r["refuted"]] for r in d["rows"]]')"
apply "$T/sev2.json" 7724000002 '{"matched": ["F1"], "new": [], "bypass": null}'
assert_output_grep "apply · a refuted row that appears again is no longer refuted" '| F1 | HIGH | a | #778 | R1 | R3 |  |' "$T/out.md"

# spec-example: verify-followup-ledger / a row without an issue is filed in a later round
apply "$T/sev.json" 7724000001 '{"matched": [], "filed": [{"id": "F2", "issue": 805}], "new": [], "bypass": null}'
assert_exit "apply · filed later: exit" 0 "$APPLY_RC"
assert_output_grep "apply · filed later: the row has the issue and no reason" '| F2 | LOW | b | #805 | R1 | R2 |  |' "$T/out.md"
assert_eq "apply · filed later: the audit lines" "$(printf 'Filed: #805\nAlready tracked: F2 (#805)')" "$(audit_lines "$T/out.md" 2>/dev/null)"
assert_eq "apply · filed later: nothing is assigned a new identifier" '[]' "$(printf '%s' "$APPLY_OUT" | jget 'd["assigned"]')"
SEV3='{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed"},{"id":"F2","issue":null,"title":"b","first":1,"last":1,"outcome":"skipped-a","reason":"r"},{"id":"F3","issue":null,"title":"c","first":1,"last":1,"outcome":"skipped-a","reason":"r"}]}'
marked "$T/m_sev3.md" "$SEV3"
mkc "$T/sev3.json" 4 alice OWNER 2026-11-20T00:00:00Z "$T/legacy2.md" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_sev3.md"
refused3() { apply "$T/sev3.json" 7724000001 "$2"
  assert_eq "apply · refused · $1: status" '"error"' "$(printf '%s' "$APPLY_OUT" | jget 'd["status"]')"
  assert_exit "apply · refused · $1: exit" 3 "$APPLY_RC"; assert_file_absent "apply · refused · $1: no output file" "$T/out.md"; }
refused3 "two rows filed as one issue" '{"matched": [], "filed": [{"id": "F2", "issue": 805}, {"id": "F3", "issue": 805}], "new": []}'
refused3 "one row filed twice" '{"matched": [], "filed": [{"id": "F2", "issue": 805}, {"id": "F2", "issue": 806}], "new": []}'
refused3 "filed and new name one issue" '{"matched": [], "filed": [{"id": "F2", "issue": 805}], "new": [{"key": "k1", "severity": "LOW", "title": "z", "issue": 805, "outcome": "filed"}]}'
refused3 "a filed entry whose id is a list" '{"matched": [], "filed": [{"id": ["F2"], "issue": 805}], "new": []}'
refused3 "a row both refuted and filed" '{"matched": [], "refuted": ["F2"], "filed": [{"id": "F2", "issue": 805}], "new": []}'
refused3 "a row refuted while new names its issue" '{"matched": [], "refuted": ["F1"], "new": [{"key": "k1", "severity": "LOW", "title": "z", "issue": 778, "outcome": "filed"}]}'
refused3 "a severity that ends with a line break" '{"matched": [], "new": [{"key": "k1", "severity": "LOW\n", "title": "z", "issue": 840, "outcome": "filed"}]}'
apply "$T/sev3.json" 7724000001 '{"matched": [], "filed": [{"id": "F2", "issue": 805, "outcome": "parked-b"}], "new": []}'
assert_grep "apply · filed later as parked: the audit line of that outcome" 'Skipped: (b) infeasible — filed as #805 with parking-lot label' "$(audit_lines "$T/out.md" 2>/dev/null)"
refused "filed names a row that already has an issue" '{"matched": [], "filed": [{"id": "F1", "issue": 806}], "new": [], "bypass": null}'

# spec-example: verify-followup-ledger / a finding whose filing failed keeps a row
LONG=$(python3 -c 'print("r" * 150)')
apply "$T/empty.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "HIGH", "title": "lost update", "issue": null, "outcome": "not-filed", "reason": "'"$LONG"'"}], "bypass": null}'
assert_exit "apply · not filed: exit" 0 "$APPLY_RC"
assert_eq "apply · not filed: action and the row" '["create", [{"id": "F1", "issue": null}]]' "$(printf '%s' "$APPLY_OUT" | jget '[d["action"], d["assigned"]]')"
assert_output_grep "apply · not filed: the note holds the whole reason, 150 characters" "| F1 | HIGH | lost update | — | R1 | R1 | not filed: $LONG |" "$T/out.md"
assert_eq "apply · not filed: the audit line" "Not filed: lost update — $LONG" "$(audit_lines "$T/out.md" 2>/dev/null)"
refused "not-filed with an issue number" '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "x", "issue": 850, "outcome": "not-filed", "reason": "r"}], "bypass": null}'
refused "not-filed without a reason" '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "x", "issue": null, "outcome": "not-filed"}], "bypass": null}'
# a row of this round judged not valid, then found again through new: the judgement is cleared
RF='{"rounds":[{"r":1,"report":7717807400},{"r":2,"report":7724000001}],"rows":[{"id":"F1","issue":null,"title":"flaky","first":2,"last":2,"outcome":"skipped-a","reason":"r","refuted":2,"filed":null,"key":"k1"}]}'
marked "$T/m_rf.md" "$RF"; mkc "$T/rf.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_rf.md"
apply "$T/rf.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "flaky", "issue": null, "outcome": "skipped-a", "reason": "r"}], "bypass": null}'
assert_output_grep "apply · found again through new: no longer judged not valid" '| F1 | — | flaky | — | R2 | R2 | not filed: r |' "$T/out.md"
refused_on() { apply "$1" "$2" "$4"; assert_exit "apply · refused · $3: exit" 3 "$APPLY_RC"; assert_file_absent "apply · refused · $3: no output file" "$T/out.md"; }
refused_on "$T/rf.json" 7717807400 "filed in a round before the row was first seen" '{"matched": [], "filed": [{"id": "F1", "issue": 860}], "new": []}'
apply "$T/rf.json" 7724000002 '{"matched": [], "retitle": {"F1": {"reason": "path removed"}}, "new": [], "bypass": null}'
assert_output_grep "apply · retitle: the reason of an existing row is corrected" '| F1 | — | flaky | — | R2 | R2 | not filed: path removed; judged not valid in R2 |' "$T/out.md"

# spec-example: verify-followup-ledger / the title of an existing row is corrected
apply "$T/one.json" 7724000001 '{"matched": [], "retitle": {"F1": "cache key (path removed)"}, "new": [], "bypass": null}'
assert_output_grep "apply · retitle: the row has the new title" '| F1 | — | cache key (path removed) | #778 | R1 | R1 |  |' "$T/out.md"

# spec-example: verify-followup-ledger / data that is refused instead of raised
refused "a key that is not one of the decisions" '{"match": ["F1"], "new": [], "bypass": null}'
refused "decisions without matched" '{"new": [], "bypass": null}'
refused "a new finding without a severity" '{"matched": [], "new": [{"key": "k1", "title": "x", "issue": 830, "outcome": "filed"}], "bypass": null}'
# the same two entries with the one missing thing added are accepted: each of the two cases breaks one rule only (#777)
apply "$T/one.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "x", "issue": 830, "outcome": "filed"}], "bypass": null}'
assert_exit "apply · the entry without a severity, with one: accepted" 0 "$APPLY_RC"
apply "$T/one.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "x", "issue": null, "outcome": "skipped-a", "reason": "seen once"}], "bypass": null}'
assert_exit "apply · the skipped-a entry, without the issue number: accepted" 0 "$APPLY_RC"
refused "skipped-a without a reason" '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "x", "issue": null, "outcome": "skipped-a"}], "bypass": null}'
refused "a row both matched and refuted" '{"matched": ["F1"], "refuted": ["F1"], "new": [], "bypass": null}'
printf '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "bad \\ud800 text", "issue": 831, "outcome": "filed"}], "bypass": null}' > "$T/surrogate.json"
rm -f "$T/out.md"
SUR=$(python3 "$LEDGER" apply --repo "$REPO" --issue 42 --report-id 7724000001 --decisions "$T/surrogate.json" --out "$T/out.md" --comments "$T/one.json" --me alice 2>/dev/null); rc=$?
assert_exit "apply · a title that cannot be encoded: exit" 3 "$rc"
assert_eq "apply · a title that cannot be encoded: status" '"error"' "$(printf '%s' "$SUR" | jget 'd["status"]')"
assert_file_absent "apply · a title that cannot be encoded: no output file" "$T/out.md"
marked "$T/m_nokey.md" '{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","title":"cache key","first":1,"last":1,"outcome":"filed"}]}'
mkc "$T/c7.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_nokey.md"
read_case "a row without the issue key" "$T/c7.json" error 10 3
marked "$T/m_dupround.md" '{"rounds":[{"r":1,"report":7717807400},{"r":2,"report":7717807400}],"rows":[]}'
mkc "$T/c8.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_dupround.md"
read_case "one report in two rounds" "$T/c8.json" error 10 3

# spec-example: verify-followup-ledger / an earlier report applied again does not move a row back
LATER='{"rounds":[{"r":1,"report":7717807400},{"r":2,"report":7724000001},{"r":3,"report":7724000002}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":3,"outcome":"filed"}]}'
marked "$T/m_later.md" "$LATER"
mkc "$T/later.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_later.md"
apply "$T/later.json" 7724000001 '{"matched": ["F1"], "new": [], "bypass": null}'
assert_eq "apply · an earlier report again: round" '2' "$(printf '%s' "$APPLY_OUT" | jget 'd["round"]')"
assert_output_grep "apply · an earlier report again: last stays R3" '| F1 | — | a | #778 | R1 | R3 |  |' "$T/out.md"

# A refutation never moves back either.
LATER2='{"rounds":[{"r":1,"report":7717807400},{"r":2,"report":7724000001},{"r":3,"report":7724000002}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed","refuted":3}]}'
marked "$T/m_later2.md" "$LATER2"
mkc "$T/later2.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_later2.md"
apply "$T/later2.json" 7724000001 '{"matched": [], "refuted": ["F1"], "new": []}'
assert_output_grep "apply · an earlier report again: the refutation stays at R3" '| F1 | — | a | #778 | R1 | R1 | judged not valid in R3 |' "$T/out.md"

# spec-example: verify-followup-ledger / two findings of one round with one title
apply "$T/one.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "flaky", "issue": null, "outcome": "skipped-a", "reason": "one"}, {"key": "k2", "severity": "HIGH", "title": "flaky", "issue": null, "outcome": "skipped-a", "reason": "two"}]}'
assert_eq "apply · one title twice in a round: both get a row" '[{"id": "F2", "issue": null}, {"id": "F3", "issue": null}]' "$(printf '%s' "$APPLY_OUT" | jget 'd["assigned"]')"
cp "$T/out.md" "$T/flaky.md" 2>/dev/null
mkc "$T/flaky.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/flaky.md"
apply "$T/flaky.json" 7724000001 '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "flaky", "issue": null, "outcome": "skipped-a", "reason": "one"}, {"key": "k2", "severity": "HIGH", "title": "flaky", "issue": null, "outcome": "skipped-a", "reason": "two"}]}'
assert_eq "apply · one title twice in a round: the report applied again adds none" '[]' "$(printf '%s' "$APPLY_OUT" | jget 'd["assigned"]')"
require "apply · one title twice in a round: the second output equals the first" cmp -s "$T/flaky.md" "$T/out.md"

# spec-example: verify-followup-ledger / only the lines of the section are imported
printf '%s\nFiled: #778\n\n### Format example\n```\nFiled: #999\n```\nFiled: #998\n' "$HEAD_LINE" > "$T/legacy3.md"
printf '%s\n```\nFiled: #997\n```\nFiled: #779\n' "$HEAD_LINE" > "$T/legacy4.md"
printf '%s\n<!-- idd:followup-ledger v1 {} -->\nFiled: #996\n' "$HEAD_LINE" > "$T/legacy5.md"
# spec-example: verify-followup-ledger / a code block, an indented heading and a number in the text
printf '%s\n````\n```\nFiled: #995\n````\n```\n~~~\nFiled: #994\n```\n  ### Indented heading\nFiled: #993\n' "$HEAD_LINE" > "$T/legacy6.md"
printf '%s\nFiled: #801 — retry loop (see #42)\nFiled: #802, #803 (via legacy 3-option ask)\nFiled #804\nFiled: #806, #807. See #44\nSkipped: (b) infeasible — filed as #805 with parking-lot label, like #43\n' "$HEAD_LINE" > "$T/legacy7.md"
mkc "$T/legacy6.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy6.md"
mkc "$T/legacy7.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy7.md"
assert_eq "read · legacy: a fence closes only on its own kind and length, an indented heading ends the section" '[]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/legacy6.json" --me alice 2>/dev/null | jget 'd["legacy"]')"
assert_eq "read · legacy: only the list of numbers that opens a Filed line, and the number after filed as" '[801, 802, 803, 805, 806, 807]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/legacy7.json" --me alice 2>/dev/null | jget 'd["legacy"]')"
mkc "$T/legacy3.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy3.md" 6 alice OWNER 2026-11-21T00:00:00Z "$T/legacy4.md" 7 alice OWNER 2026-11-22T00:00:00Z "$T/legacy5.md"
assert_eq "read · legacy: other sections, fenced lines and a comment that holds the marker are left out" '[778, 779]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/legacy3.json" --me alice 2>/dev/null | jget 'd["legacy"]')"

# spec-example: verify-followup-ledger / a damaged ledger still lists the issues of unmarked comments
mkc "$T/broken_legacy.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy2.md" 20 alice OWNER 2026-12-02T00:00:00Z "$T/m_broken.md"
BL=$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/broken_legacy.json" --me alice 2>/dev/null); rc=$?
assert_exit "read · damaged ledger with unmarked comments: exit" 3 "$rc"
assert_eq "read · damaged ledger with unmarked comments: status and legacy" '["error", [778, 779]]' "$(printf '%s' "$BL" | jget '[d["status"], d["legacy"]]')"
# the account cannot be found (`gh api user` fails; the stub still answers the permission of the ledger's
# author, #771): the comments were read, so the rows and legacy are still listed
mkdir -p "$T/nobin"; PY3=$(command -v python3)
NOGH=$(PATH="$T/nobin" "$PY3" "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/one.json" 2>/dev/null); rc=$?
assert_exit "read · the account cannot be found: exit" 0 "$rc"
assert_eq "read · the account cannot be found: the rows are still returned, editable is unknown" '["found", ["F1"], null]' "$(printf '%s' "$NOGH" | jget '[d["status"], [r["id"] for r in d["rows"]], d["editable"]]')"
rm -f "$T/out.md"; printf '%s' "$NOTHING" > "$T/decisions.json"
NOGA=$(PATH="$T/nobin" "$PY3" "$LEDGER" apply --repo "$REPO" --issue 42 --report-id 7724000001 --decisions "$T/decisions.json" --out "$T/out.md" --comments "$T/one.json" 2>/dev/null); rc=$?
assert_exit "apply · the account cannot be found: exit" 3 "$rc"
assert_file_absent "apply · the account cannot be found: no output file" "$T/out.md"
# the comments themselves cannot be read: legacy is null, which is not an empty list
NOC=$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/does-not-exist.json" --me alice 2>/dev/null); rc=$?
assert_exit "read · the comments cannot be read: exit" 3 "$rc"
assert_eq "read · the comments cannot be read: legacy is null" '["error", null]' "$(printf '%s' "$NOC" | jget '[d["status"], d["legacy"]]')"
for bad in '"body": 0' '"body": false' '"body": []' '"author_association": []' '"created_at": 0'; do
  python3 - "$T/falsy.json" "$bad" <<'PY'
import json, sys
c = {"id": 1, "user": {"login": "alice"}, "author_association": "OWNER", "created_at": "2026-12-01T00:00:00Z", "body": "x"}
c.update(json.loads("{" + sys.argv[2] + "}"))
json.dump([c], open(sys.argv[1], "w"))
PY
  FB=$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/falsy.json" --me alice 2>/dev/null); rc=$?
  assert_exit "read · a comment with $bad: exit" 3 "$rc"
  assert_eq "read · a comment with $bad: status" '"error"' "$(printf '%s' "$FB" | jget 'd["status"]')"
done
# data nobody planned for ends as an error with a reason, never as a traceback
marked "$T/m_deep.md" "$(python3 -c 'print("{\"rounds\":" + "[" * 100000 + "]" * 100000 + ",\"rows\":[]}")')"
mkc "$T/c9.json" 4 alice OWNER 2026-11-20T00:00:00Z "$T/legacy2.md" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_deep.md"
DP=$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/c9.json" --me alice 2>"$T/deep.err"); rc=$?
assert_exit "read · JSON nested too deep: exit" 3 "$rc"
assert_eq "read · JSON nested too deep: status, and legacy is still listed" '["error", [778, 779]]' "$(printf '%s' "$DP" | jget '[d["status"], d["legacy"]]')"
assert_eq "read · JSON nested too deep: no traceback" 0 "$(grep -c Traceback "$T/deep.err")"
printf '%s\nFiled: #%s\n' "$HEAD_LINE" "$(python3 -c 'print("9" * 5000)')" > "$T/huge.md"
mkc "$T/c10.json" 4 alice OWNER 2026-11-20T00:00:00Z "$T/huge.md"
HG=$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/c10.json" --me alice 2>"$T/huge.err"); rc=$?
assert_eq "read · a number too long to read: no traceback" 0 "$(grep -c Traceback "$T/huge.err")"
assert_eq "read · a number too long to read: status is not-json-free" 'true' "$(printf '%s' "$HG" | jget 'd["status"] in ("none", "error")')"
marked "$T/m_tw.md" '{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"台灣","first":1,"last":1,"outcome":"filed"}]}'
mkc "$T/tw.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_tw.md"
marked "$T/m_dupissue.md" '{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed"},{"id":"F2","issue":778,"title":"b","first":1,"last":1,"outcome":"filed"}]}'
mkc "$T/c11.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_dupissue.md"
read_case "two rows with one issue" "$T/c11.json" error 10 3
printf '{"778": "bad \\ud800"}' > "$T/badtitles.json"
apply "$T/legacy2.json" 7724000001 "$NOTHING" --titles "$T/badtitles.json"
assert_exit "apply · a title of the titles file that cannot be encoded: exit" 3 "$APPLY_RC"
assert_eq "apply · a title of the titles file that cannot be encoded: status" '"error"' "$(printf '%s' "$APPLY_OUT" | jget 'd["status"]')"
assert_file_absent "apply · a title of the titles file that cannot be encoded: no output file" "$T/out.md"
printf '{"778": 5}' > "$T/badtitles2.json"
apply "$T/legacy2.json" 7724000001 "$NOTHING" --titles "$T/badtitles2.json"
assert_exit "apply · a title of the titles file that is not text: exit" 3 "$APPLY_RC"
assert_eq "apply · a title of the titles file that is not text: status" '"error"' "$(printf '%s' "$APPLY_OUT" | jget 'd["status"]')"
assert_file_absent "apply · a title of the titles file that is not text: no output file" "$T/out.md"
# what the helper prints is ASCII: a title outside ASCII cannot break the one line of JSON, whatever the terminal
AS=$(PYTHONIOENCODING=ascii python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/tw.json" --me alice 2>"$T/tw.err"); rc=$?
assert_exit "read · a title outside ASCII on an ASCII terminal: exit" 0 "$rc"
assert_eq "read · a title outside ASCII on an ASCII terminal: the title comes back" '"台灣"' "$(printf '%s' "$AS" | jget 'd["rows"][0]["title"]')"
printf '[{"id": 1, "user": {"login": "alice"}, "author_association": ["OWNER"], "created_at": 5, "body": 7}]' > "$T/badtypes.json"
refused "two new findings filed as one issue" '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "lost update", "issue": 870, "outcome": "filed"}, {"key": "k2", "severity": "LOW", "title": "bad cache key", "issue": 870, "outcome": "filed"}], "bypass": null}'
refused_on "$T/rf.json" 7724000001 "a row refuted and found again through new in one run" '{"matched": [], "refuted": ["F1"], "new": [{"key": "k1", "severity": "LOW", "title": "flaky", "issue": null, "outcome": "skipped-a", "reason": "r"}]}'
FL='{"rounds":[{"r":1,"report":7717807400},{"r":2,"report":7724000001}],"rows":[{"id":"F1","issue":805,"title":"flaky","first":2,"last":2,"outcome":"filed","filed":2,"key":"k1"}]}'
marked "$T/m_fl.md" "$FL"; mkc "$T/fl.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_fl.md"
refused_on "$T/fl.json" 7717807400 "filed again, by a round before the row was first seen" '{"matched": [], "filed": [{"id": "F1", "issue": 805}], "new": []}'
# spec-example: verify-followup-ledger / an earlier round applied again after a later round filed its row
R1D='{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "flaky", "issue": null, "outcome": "skipped-a", "reason": "r"}], "bypass": null}'
apply "$T/empty.json" 7717807400 "$R1D"; cp "$T/out.md" "$T/re1.md" 2>/dev/null; mkc "$T/re1.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/re1.md"
apply "$T/re1.json" 7724000001 '{"matched": [], "filed": [{"id": "F1", "issue": 805}], "new": []}'; cp "$T/out.md" "$T/re2.md" 2>/dev/null; mkc "$T/re2.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/re2.md"
apply "$T/re2.json" 7717807400 "$R1D"
assert_eq "apply · round 1 again after round 2 filed its row: no second row" '[]' "$(printf '%s' "$APPLY_OUT" | jget 'd["assigned"]')"
require "apply · round 1 again after round 2 filed its row: the ledger is unchanged" cmp -s "$T/re2.md" "$T/out.md"

# spec-example: verify-followup-ledger / a renamed row is found again by its key
apply "$T/re1.json" 7724000001 '{"matched": [], "retitle": {"F1": "flaky under load"}, "new": []}'; cp "$T/out.md" "$T/rn2.md" 2>/dev/null; mkc "$T/rn2.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/rn2.md"
apply "$T/rn2.json" 7717807400 "$R1D"
assert_eq "apply · round 1 again after its row was renamed: no second row" '[]' "$(printf '%s' "$APPLY_OUT" | jget 'd["assigned"]')"
assert_output_grep "apply · round 1 again after its row was renamed: the new title stays" '| F1 | LOW | flaky under load | — | R1 | R1 | not filed: r |' "$T/out.md"
refused "a new finding without a key" '{"matched": [], "new": [{"severity": "LOW", "title": "x", "issue": 880, "outcome": "filed"}], "bypass": null}'
refused "two new findings with one key" '{"matched": [], "new": [{"key": "k1", "severity": "LOW", "title": "x", "issue": 881, "outcome": "filed"}, {"key": "k1", "severity": "LOW", "title": "y", "issue": 882, "outcome": "filed"}], "bypass": null}'
refused "a new finding that names the issue of an existing row" '{"matched": [], "new": [{"key": "k9", "severity": "LOW", "title": "x", "issue": 778, "outcome": "filed"}], "bypass": null}'
refused "legacy names an issue no unmarked comment and no row holds" '{"matched": [], "legacy": [4242], "new": [], "bypass": null}'
refused_on "$T/rf.json" 7724000002 "one row gets a new reason and an issue in one run" '{"matched": [], "retitle": {"F1": {"reason": "x"}}, "filed": [{"id": "F1", "issue": 890}], "new": []}'

# spec-example: verify-followup-ledger / a row is filed with an issue an unmarked comment lists
printf '%s\nFiled: #805\n' "$HEAD_LINE" > "$T/fallback.md"
mkc "$T/fb.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_sev.md" 30 alice OWNER 2026-12-02T00:00:00Z "$T/fallback.md"
assert_eq "read · after a fallback: the row has no issue and legacy lists the one that was filed" '[null, [805]]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/fb.json" --me alice 2>/dev/null | jget '[d["rows"][1]["issue"], d["legacy"]]')"
apply "$T/fb.json" 7724000001 '{"matched": [], "filed": [{"id": "F2", "issue": 805}], "new": []}'
assert_exit "apply · filed with an issue of legacy: exit" 0 "$APPLY_RC"
assert_eq "apply · filed with an issue of legacy: it is not imported as a second row" '[[], []]' "$(printf '%s' "$APPLY_OUT" | jget '[d["imported"], d["assigned"]]')"
assert_output_grep "apply · filed with an issue of legacy: the row has it" '| F2 | LOW | b | #805 | R1 | R2 |  |' "$T/out.md"
assert_eq "apply · filed with an issue of legacy: it was filed earlier, so no Filed line" 'Already tracked: F2 (#805)' "$(audit_lines "$T/out.md" 2>/dev/null | grep -v 'none surfaced')"

# spec-example: verify-followup-ledger / an indented example is neither a ledger nor an unmarked comment
printf '    <!-- idd:followup-ledger v1 {"rounds":[],"rows":[]} -->\n    %s\n' "$HEAD_LINE" > "$T/ind1.md"
printf '    %s\n    Filed: #42\n' "$HEAD_LINE" > "$T/ind2.md"
mkc "$T/ind.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/m_valid.md" 30 alice OWNER 2026-12-02T00:00:00Z "$T/ind1.md" 31 alice OWNER 2026-12-03T00:00:00Z "$T/ind2.md"
assert_eq "read · indented examples: the real ledger is still current and nothing is imported" '[20, ["F1"], []]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/ind.json" --me alice 2>/dev/null | jget '[d["comment_id"], [r["id"] for r in d["rows"]], d["legacy"]]')"
marked "$T/m_incons.md" '{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":null,"title":"a","first":1,"last":1,"outcome":"filed","filed":1}]}'
mkc "$T/c12.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_incons.md"
read_case "a row filed without an issue" "$T/c12.json" error 10 3
printf '[{"id": 1, "login": 0, "author_association": "OWNER", "created_at": "2026-12-01T00:00:00Z", "body": "x"}]' > "$T/login0.json"
L0=$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/login0.json" --me alice 2>/dev/null); rc=$?
assert_exit "read · a comment whose login is 0: exit" 3 "$rc"
printf '%s\nFiled: #778\n\n    <!-- idd:followup-ledger v1 {} -->\n' "$HEAD_LINE" > "$T/legacy8.md"
mkc "$T/legacy8.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy8.md"
assert_eq "read · legacy: an indented marker shown as an example does not hide the comment" '[778]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/legacy8.json" --me alice 2>/dev/null | jget 'd["legacy"]')"
printf '[{"id": 1, "user": {"login": "alice"}, "author_association": "OWNER", "created_at": "2026-12-01T00:00:00Z", "body": null}]' > "$T/nullbody.json"
NB=$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/nullbody.json" --me alice 2>/dev/null); rc=$?
assert_exit "read · a comment whose body is null: exit" 3 "$rc"
assert_eq "read · a comment whose body is null: status, and legacy is null" '["error", null]' "$(printf '%s' "$NB" | jget '[d["status"], d["legacy"]]')"
BT=$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/badtypes.json" --me alice 2>/dev/null); rc=$?
assert_exit "read · a comments file with the wrong types: exit" 3 "$rc"
assert_eq "read · a comments file with the wrong types: status" '"error"' "$(printf '%s' "$BT" | jget 'd["status"]')"

# ---------------------------------------------------------------- recorded before it is filed (#768)
# spec-example: verify-followup-ledger / a finding is recorded, filed, and given its number
PLAN='{"matched": [], "new": [{"key": "5", "severity": "MEDIUM", "title": "lost update", "issue": null, "outcome": "pending"}], "bypass": null}'
apply "$T/empty.json" 7724000001 "$PLAN"
assert_exit "apply · recorded first: exit" 0 "$APPLY_RC"
assert_eq "apply · recorded first: the row has an identifier and no issue" '[{"id": "F1", "issue": null}]' "$(printf '%s' "$APPLY_OUT" | jget 'd["assigned"]')"
assert_eq "apply · recorded first: the key to write into the issue" '[{"id": "F1", "marker": "<!-- idd:followup-key v1 42-F1 -->"}]' "$(printf '%s' "$APPLY_OUT" | jget 'd["pending"]')"
assert_output_grep "apply · recorded first: the row says it is being filed, with its key" '| F1 | MEDIUM | lost update | — | R1 | R1 | being filed: key 42-F1 |' "$T/out.md"
assert_eq "apply · recorded first: the audit line" 'Pending: F1 (key 42-F1)' "$(audit_lines "$T/out.md" 2>/dev/null)"
cp "$T/out.md" "$T/plan.md" 2>/dev/null; mkc "$T/plan.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/plan.md"
assert_eq "read · recorded first: the row is pending since round 1" '["pending", null, 1]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/plan.json" --me alice 2>/dev/null | jget '[d["rows"][0][k] for k in ("outcome", "issue", "intent")]')"
apply "$T/plan.json" 7724000001 "$PLAN"
require "apply · recorded first: the same decisions again change nothing" cmp -s "$T/plan.md" "$T/out.md"
FILL='{"matched": [], "new": [{"key": "5", "severity": "MEDIUM", "title": "lost update", "issue": null, "outcome": "pending"}], "filed": [{"id": "F1", "issue": 801}], "bypass": null}'
apply "$T/plan.json" 7724000001 "$FILL"
assert_exit "apply · the number is filled in: exit" 0 "$APPLY_RC"
assert_output_grep "apply · the number is filled in: the row" '| F1 | MEDIUM | lost update | #801 | R1 | R1 |  |' "$T/out.md"
assert_eq "apply · the number is filled in: the audit line" 'Filed: #801' "$(audit_lines "$T/out.md" 2>/dev/null)"
assert_eq "apply · the number is filled in: nothing is pending" '[]' "$(printf '%s' "$APPLY_OUT" | jget 'd["pending"]')"
cp "$T/out.md" "$T/fill.md" 2>/dev/null; mkc "$T/fill.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/fill.md"
apply "$T/fill.json" 7724000001 "$FILL"
require "apply · the number is filled in: the same decisions again change nothing" cmp -s "$T/fill.md" "$T/out.md"
apply "$T/fill.json" 7724000001 "$PLAN"
require "apply · the number is filled in: the first decisions again do not take the number away" cmp -s "$T/fill.md" "$T/out.md"
# filing was refused before a request was sent: the row keeps a reason instead of a number
apply "$T/plan.json" 7724000001 '{"matched": [], "new": [], "not_filed": {"F1": "the wrapper refused the body"}, "bypass": null}'
assert_output_grep "apply · filing refused: the row keeps the reason" '| F1 | MEDIUM | lost update | — | R1 | R1 | not filed: the wrapper refused the body |' "$T/out.md"
assert_eq "apply · filing refused: the audit line" 'Not filed: lost update — the wrapper refused the body' "$(audit_lines "$T/out.md" 2>/dev/null)"

# spectra-scenario: verify-followup-ledger / A result is written into new for a row that is recorded already / what apply says about an entry it does not take
# #895: the entry of new matches the row by its key, so its issue and its outcome change nothing. apply says so.
entry() { # issue outcome [reason] [other keys of the decisions] — the decisions with this entry for F1
  printf '{"matched": [], "new": [{"key": "5", "severity": "MEDIUM", "title": "lost update", "issue": %s, "outcome": "%s"%s}]%s, "bypass": null}' "$1" "$2" "${3:+, \"reason\": \"$3\"}" "${4:-}"; }
not_taken() { # name, comments file, the ledger it holds, decisions, the reason
  apply "$2" 7724000001 "$4"
  assert_eq "apply · $1: status and exit stay ok" '"ok" 0' "$(printf '%s' "$APPLY_OUT" | jget 'd["status"]') $APPLY_RC"
  assert_eq "apply · $1: the reason" "$5" "$(printf '%s' "$APPLY_OUT" | python3 -c 'import json, sys; print(json.load(sys.stdin)["reason"])')"
  require "apply · $1: the ledger is what it was" cmp -s "$3" "$T/out.md"
}
TAKEN="F1 is recorded already, so new changes nothing in it"
not_taken "an issue in new for a pending row" "$T/plan.json" "$T/plan.md" "$(entry 27 filed)" \
  "not taken from new: $TAKEN: put {\"id\": \"F1\", \"issue\": 27} into filed, and write its entry of new as it was"
not_taken "a parked issue in new for a pending row" "$T/plan.json" "$T/plan.md" "$(entry 27 parked-b)" \
  "not taken from new: $TAKEN: put {\"id\": \"F1\", \"issue\": 27, \"outcome\": \"parked-b\"} into filed, and write its entry of new as it was"
not_taken "a refused filing in new for a pending row" "$T/plan.json" "$T/plan.md" "$(entry null not-filed 'the wrapper refused it')" \
  "not taken from new: $TAKEN: put {\"F1\": \"the wrapper refused it\"} into not_filed"
not_taken "another issue in new for a row that has one" "$T/fill.json" "$T/fill.md" "$(entry 27 filed)" \
  "not taken from new: $TAKEN: it keeps issue #801 with the outcome filed"
not_taken "another outcome in new for a row that has an issue" "$T/fill.json" "$T/fill.md" "$(entry 801 parked-c)" \
  "not taken from new: $TAKEN: it keeps issue #801 with the outcome filed"
# the report applied again as it was written: the row has moved on since, and there is nothing to say
not_taken "the entry as it was recorded, for a pending row" "$T/plan.json" "$T/plan.md" "$PLAN" ""
not_taken "the entry as it was recorded, for a row that has its issue by now" "$T/fill.json" "$T/fill.md" "$PLAN" ""
not_taken "an entry that was not filed, for a row that has its issue by now" "$T/fill.json" "$T/fill.md" "$(entry null skipped-a 'seen once')" ""
apply "$T/plan.json" 7724000001 "$FILL"
assert_eq "apply · the number in filed, as Step 5b says: no reason" '""' "$(printf '%s' "$APPLY_OUT" | jget 'd["reason"]')"
apply "$T/plan.json" 7724000001 "$(entry null not-filed 'refused' ', "not_filed": {"F1": "refused"}')"
assert_eq "apply · the entry also changed, with not_filed as Step 5b says: no reason" '""' "$(printf '%s' "$APPLY_OUT" | jget 'd["reason"]')"
apply "$T/plan.json" 7724000001 "$(entry null skipped-a 'seen once' ', "pending": ["F1"]')"
assert_eq "apply · an entry that was not filed, for a row pending names: no reason" '""' "$(printf '%s' "$APPLY_OUT" | jget 'd["reason"]')"
# round 1 did not file it, round 2 records it as about to be filed, and the report of round 1 is applied again
apply "$T/empty.json" 7724000001 "$(entry null skipped-a 'seen once')"
cp "$T/out.md" "$T/later1.md" 2>/dev/null; mkc "$T/later1.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/later1.md"
apply "$T/later1.json" 7724000002 '{"matched": [], "pending": ["F1"], "new": [], "bypass": null}'
cp "$T/out.md" "$T/later2.md" 2>/dev/null; mkc "$T/later2.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/later2.md"
not_taken "an entry that was not filed, for a row a later round recorded" "$T/later2.json" "$T/later2.md" "$(entry null skipped-a 'seen once')" ""
# the row was recorded as not filed, and its entry of new says something else since
apply "$T/empty.json" 7724000001 "$(entry null skipped-a 'seen once')"
cp "$T/out.md" "$T/skip.md" 2>/dev/null; mkc "$T/skip.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/skip.md"
apply "$T/empty.json" 7724000001 "$(entry null not-filed 'refused')"
cp "$T/out.md" "$T/refu.md" 2>/dev/null; mkc "$T/refu.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/refu.md"
not_taken "a skipped row that new says is to be filed" "$T/skip.json" "$T/skip.md" "$(entry null pending)" 'not taken from new: '"$TAKEN"': put "F1" into pending'
KEEPS="it keeps the outcome skipped-a and its reason (retitle changes a reason)"
not_taken "a skipped row that new says was not filed" "$T/skip.json" "$T/skip.md" "$(entry null not-filed 'refused')" "not taken from new: $TAKEN: $KEEPS"
not_taken "a skipped row with another reason in new" "$T/skip.json" "$T/skip.md" "$(entry null skipped-a 'a new reason')" "not taken from new: $TAKEN: $KEEPS"
not_taken "a row whose filing was refused, with another reason in new" "$T/refu.json" "$T/refu.md" "$(entry null not-filed 'another reason')" \
  "not taken from new: $TAKEN: ${KEEPS/skipped-a/not-filed}"
not_taken "a skipped row, the entry as it was recorded" "$T/skip.json" "$T/skip.md" "$(entry null skipped-a 'seen once')" ""
not_taken "a row whose filing was refused after it was recorded, the entry as it was recorded" "$T/refu.json" "$T/refu.md" "$PLAN" ""
apply "$T/skip.json" 7724000001 "$(entry null pending '' ', "pending": ["F1"]')"
assert_eq "apply · a skipped row in pending, as the reason says: it waits for its issue" '"" ["F1"]' "$(printf '%s' "$APPLY_OUT" | jget 'd["reason"]') $(printf '%s' "$APPLY_OUT" | jget '[p["id"] for p in d["pending"]]')"
apply "$T/skip.json" 7724000001 "$(entry null skipped-a 'seen once' ', "retitle": {"F1": {"reason": "a new reason"}}')"
assert_eq "apply · another reason through retitle: no reason" '""' "$(printf '%s' "$APPLY_OUT" | jget 'd["reason"]')"
cp "$T/out.md" "$T/ret.md" 2>/dev/null; mkc "$T/ret.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/ret.md"
not_taken "… and the entry as it was recorded, after that" "$T/ret.json" "$T/ret.md" "$(entry null skipped-a 'seen once')" ""
apply "$T/skip.json" 7724000002 '{"matched": ["F1"], "new": [], "bypass": null}'
cp "$T/out.md" "$T/again.md" 2>/dev/null; mkc "$T/again.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/again.md"
not_taken "a row a later round has seen since" "$T/again.json" "$T/again.md" "$(entry null pending)" ""
# two rows: one line names both
apply "$T/empty.json" 7724000001 '{"matched": [], "new": [{"key": "1", "severity": "LOW", "title": "a", "issue": null, "outcome": "pending"}, {"key": "2", "severity": "LOW", "title": "b", "issue": null, "outcome": "pending"}], "bypass": null}'
cp "$T/out.md" "$T/two.md" 2>/dev/null; mkc "$T/two.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/two.md"
apply "$T/two.json" 7724000001 '{"matched": [], "new": [{"key": "1", "severity": "LOW", "title": "a", "issue": 27, "outcome": "filed"}, {"key": "2", "severity": "LOW", "title": "b", "issue": 28, "outcome": "filed"}], "bypass": null}'
assert_eq "apply · two entries that are not taken: one line names both rows" \
  'not taken from new: F1 is recorded already, so new changes nothing in it: put {"id": "F1", "issue": 27} into filed, and write its entry of new as it was; F2 is recorded already, so new changes nothing in it: put {"id": "F2", "issue": 28} into filed, and write its entry of new as it was' \
  "$(printf '%s' "$APPLY_OUT" | python3 -c 'import json, sys; print(json.load(sys.stdin)["reason"])')"
STEP5B="$(sed -n '/^#### Step 5b: /,/^#### Step 5c: /p' "$PLUGIN/skills/idd-verify/SKILL.md")"
assert_grep "Step 5b says what to do when apply did not take an entry" 'not taken from new' "$STEP5B"
assert_grep "… and so does the reference" 'not taken from new' "$(cat "$PLUGIN/references/followup-ledger.md")"

# spec-example: verify-followup-ledger / a row without an issue is recorded before it is filed
PEND2='{"matched": [], "pending": ["F2"], "new": [], "bypass": null}'
apply "$T/sev.json" 7724000001 "$PEND2"
assert_output_grep "apply · an existing row is recorded first: it says it is being filed" '| F2 | LOW | b | — | R1 | R2 | being filed: key 42-F2 |' "$T/out.md"
assert_eq "apply · an existing row is recorded first: the audit lines" "$(printf 'Pending: F2 (key 42-F2)\nAlready tracked: F2')" "$(audit_lines "$T/out.md" 2>/dev/null)"
assert_eq "apply · an existing row is recorded first: it is not a new row" '[[], ["F2"]]' "$(printf '%s' "$APPLY_OUT" | jget '[d["assigned"], [x["id"] for x in d["pending"]]]')"
cp "$T/out.md" "$T/pend2.md" 2>/dev/null; mkc "$T/pend2.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/pend2.md"
apply "$T/pend2.json" 7724000001 '{"matched": [], "pending": ["F2"], "filed": [{"id": "F2", "issue": 805}], "new": [], "bypass": null}'
assert_output_grep "apply · an existing row, filed in the round that recorded it" '| F2 | LOW | b | #805 | R1 | R2 |  |' "$T/out.md"
assert_eq "apply · an existing row, filed in the round that recorded it: the audit lines" "$(printf 'Filed: #805\nAlready tracked: F2 (#805)')" "$(audit_lines "$T/out.md" 2>/dev/null)"

# spec-example: verify-followup-ledger / a later round finds the issue of a pending row
# Round 2 recorded F2 and was interrupted; round 3 found its issue by the key. The issue was filed by round 2.
apply "$T/pend2.json" 7724000002 '{"matched": [], "filed": [{"id": "F2", "issue": 805}], "new": [], "bypass": null}'
assert_output_grep "apply · found by its key a round later: the row has the issue" '| F2 | LOW | b | #805 | R1 | R3 |  |' "$T/out.md"
assert_eq "apply · found by its key a round later: round 3 did not file it" "$(printf '(none surfaced)\nAlready tracked: F2 (#805)')" "$(audit_lines "$T/out.md" 2>/dev/null)"
cp "$T/out.md" "$T/rec3.md" 2>/dev/null; mkc "$T/rec3.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/rec3.md"
assert_eq "read · found by its key a round later: filed in the round that recorded it" '2' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/rec3.json" --me alice 2>/dev/null | jget 'd["rows"][1]["filed"]')"
# a person said the issue was never filed (round 3); the decisions of round 2, applied again, do not record it anew
apply "$T/pend2.json" 7724000002 '{"matched": [], "not_filed": {"F2": "never filed, checked by hand"}, "new": [], "bypass": null}'
assert_output_grep "apply · a held row released by not_filed" '| F2 | LOW | b | — | R1 | R3 | not filed: never filed, checked by hand |' "$T/out.md"
cp "$T/out.md" "$T/rel3.md" 2>/dev/null; mkc "$T/rel3.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/rel3.md"
apply "$T/rel3.json" 7724000001 "$PEND2"
require "apply · an earlier round applied again does not make a released row pending" cmp -s "$T/rel3.md" "$T/out.md"

# spec-example: verify-followup-ledger / decisions about a pending row that are refused
refused_on "$T/sev.json" 7724000001 "pending names a row that is not in the ledger" '{"matched": [], "pending": ["F9"], "new": []}'
refused_on "$T/sev.json" 7724000001 "pending is not a list" '{"matched": [], "pending": "F2", "new": []}'
refused_on "$T/sev.json" 7724000001 "a row both pending and refuted" '{"matched": [], "pending": ["F2"], "refuted": ["F2"], "new": []}'
refused_on "$T/pend2.json" 7724000001 "not_filed names a row that is not in the ledger" '{"matched": [], "not_filed": {"F9": "r"}, "new": []}'
refused_on "$T/pend2.json" 7724000001 "not_filed without a reason" '{"matched": [], "not_filed": {"F2": ""}, "new": []}'
refused_on "$T/pend2.json" 7724000001 "a row both filed and not_filed" '{"matched": [], "filed": [{"id": "F2", "issue": 805}], "not_filed": {"F2": "r"}, "new": []}'
refused_on "$T/sev.json" 7724000001 "a pending entry of new that names an issue" '{"matched": [], "new": [{"key": "5", "severity": "LOW", "title": "x", "issue": 806, "outcome": "pending"}]}'
refused_on "$T/sev.json" 7724000001 "a pending entry of new that gives a reason" '{"matched": [], "new": [{"key": "5", "severity": "LOW", "title": "x", "issue": null, "outcome": "pending", "reason": "r"}]}'
marked "$T/m_nointent.md" '{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":null,"title":"a","first":1,"last":1,"outcome":"pending","filed":null}]}'
mkc "$T/c13.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_nointent.md"
read_case "a pending row that does not say since which round" "$T/c13.json" error 10 3
marked "$T/m_strayintent.md" '{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed","intent":1}]}'
mkc "$T/c14.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_strayintent.md"
read_case "a row that is not pending and says since which round it is" "$T/c14.json" error 10 3

# spec-example: verify-followup-ledger / a report applied again knows which row each finding matched
apply "$T/sev.json" 7724000001 '{"matched": ["F1"], "keys": {"3": "F1", "4": "F2"}, "pending": ["F2"], "new": [], "bypass": null}'
assert_exit "apply · keys: exit" 0 "$APPLY_RC"
cp "$T/out.md" "$T/keys.md" 2>/dev/null; mkc "$T/keys.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/keys.md"
assert_eq "read · keys: the round says which row each finding of its report matched" '[null, {"3": "F1", "4": "F2"}]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/keys.json" --me alice 2>/dev/null | jget '[d["rounds"][0].get("seen") or None, d["rounds"][1]["seen"]]')"
apply "$T/keys.json" 7724000001 '{"matched": ["F1"], "keys": {"3": "F1", "4": "F2"}, "pending": ["F2"], "new": [], "bypass": null}'
require "apply · keys: the same decisions again change nothing" cmp -s "$T/keys.md" "$T/out.md"
apply "$T/legacy2.json" 7724000001 '{"matched": [], "legacy": [778], "keys": {"4": 778}, "new": [], "bypass": null}' --titles "$T/titles.json"
cp "$T/out.md" "$T/keys2.md" 2>/dev/null; mkc "$T/keys2.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy2.md" 40 alice OWNER 2026-12-04T00:00:00Z "$T/keys2.md"
assert_eq "read · keys: a finding that matched an issue of legacy points at the row that issue became" '{"4": "F1"}' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/keys2.json" --me alice 2>/dev/null | jget 'd["rounds"][0]["seen"]')"
refused_on "$T/sev.json" 7724000001 "keys names a row that is not in the ledger" '{"matched": [], "keys": {"3": "F9"}, "new": []}'
refused_on "$T/sev.json" 7724000001 "keys names an issue no row holds" '{"matched": [], "keys": {"3": 4242}, "new": []}'
refused_on "$T/sev.json" 7724000001 "keys is not an object" '{"matched": [], "keys": ["3"], "new": []}'
refused_on "$T/sev.json" 7724000001 "a key of keys that is not a key" '{"matched": [], "keys": {"a b": "F1"}, "new": []}'
refused_on "$T/sev.json" 7724000001 "one key in keys and in new" '{"matched": [], "keys": {"5": "F1"}, "new": [{"key": "5", "severity": "LOW", "title": "x", "issue": null, "outcome": "pending"}]}'
refused_on "$T/keys.json" 7724000001 "a key that an earlier run of the report gave to another row" '{"matched": ["F1"], "keys": {"3": "F2"}, "new": []}'
refused_on "$T/keys.json" 7724000001 "a key of new that an earlier run of the report matched to a row" '{"matched": [], "new": [{"key": "3", "severity": "LOW", "title": "x", "issue": null, "outcome": "pending"}]}'
apply "$T/keys.json" 7724000002 '{"matched": [], "new": [{"key": "3", "severity": "LOW", "title": "x", "issue": null, "outcome": "pending"}], "bypass": null}'
assert_exit "apply · keys: the same key in another report is another finding" 0 "$APPLY_RC"
marked "$T/m_badseen.md" '{"rounds":[{"r":1,"report":7717807400,"seen":{"3":"F9"}}],"rows":['"$ROW778"']}'
mkc "$T/c15.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_badseen.md"
read_case "a round whose seen names a row that is not in the ledger" "$T/c15.json" error 10 3

printf '%s' "$PLAN" > "$T/plan-d.json"
# ---------------------------------------------------------------- the leftovers of verify round 4 (#777)
# spec-example: verify-followup-ledger / an earlier round applied again does not undo a later retitle
apply "$T/one.json" 7724000001 '{"matched": [], "retitle": {"F1": "cache key (round 2)"}, "new": []}'
cp "$T/out.md" "$T/rt2.md" 2>/dev/null; mkc "$T/rt2.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/rt2.md"
apply "$T/rt2.json" 7724000002 '{"matched": [], "retitle": {"F1": "cache key (round 3)"}, "new": []}'
cp "$T/out.md" "$T/rt3.md" 2>/dev/null; mkc "$T/rt3.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/rt3.md"
apply "$T/rt3.json" 7724000001 '{"matched": [], "retitle": {"F1": "cache key (round 2)"}, "new": []}'
assert_exit "apply · round 2 again after round 3 retitled the row: exit" 0 "$APPLY_RC"
require "apply · round 2 again after round 3 retitled the row: the ledger is unchanged" cmp -s "$T/rt3.md" "$T/out.md"
assert_output_grep "apply · round 2 again after round 3 retitled the row: the newer title stays" '| F1 | — | cache key (round 3) | #778 | R1 | R1 |  |' "$T/out.md"
apply "$T/rt3.json" 7724000002 '{"matched": [], "retitle": {"F1": "cache key (round 3, corrected)"}, "new": []}'
assert_output_grep "apply · the round that retitled a row may retitle it again" '| F1 | — | cache key (round 3, corrected) | #778 | R1 | R1 |  |' "$T/out.md"
assert_eq "read · the round of the last retitle is kept in the row" '3' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/rt3.json" --me alice 2>/dev/null | jget 'd["rows"][0]["titled"]')"
# the reason of a row follows the same rule
apply "$T/rf.json" 7724000002 '{"matched": [], "retitle": {"F1": {"reason": "reason of round 3"}}, "new": []}'
cp "$T/out.md" "$T/rr3.md" 2>/dev/null; mkc "$T/rr3.json" 20 alice OWNER 2026-12-01T00:00:00Z "$T/rr3.md"
apply "$T/rr3.json" 7724000001 '{"matched": [], "retitle": {"F1": {"reason": "reason of round 2"}}, "new": []}'
require "apply · round 2 again after round 3 changed the reason: the ledger is unchanged" cmp -s "$T/rr3.md" "$T/out.md"

# spec-example: verify-followup-ledger / two rows of one round with one key
marked "$T/m_dupkey.md" '{"rounds":[{"r":1,"report":7717807400}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed","key":"5"},{"id":"F2","issue":779,"title":"b","first":1,"last":1,"outcome":"filed","key":"5"}]}'
mkc "$T/c16.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_dupkey.md"
read_case "two rows of one round with one key" "$T/c16.json" error 10 3
marked "$T/m_samekey2.md" '{"rounds":[{"r":1,"report":7717807400},{"r":2,"report":7724000001}],"rows":[{"id":"F1","issue":778,"title":"a","first":1,"last":1,"outcome":"filed","key":"5"},{"id":"F2","issue":779,"title":"b","first":2,"last":2,"outcome":"filed","key":"5"}]}'
mkc "$T/c17.json" 10 alice OWNER 2026-12-01T00:00:00Z "$T/m_samekey2.md"
read_case "one key in two rounds is two findings" "$T/c17.json" found 10 0

# spec-example: verify-followup-ledger / an indented example and a marker inside a code block
printf '%s\nFiled: #778\n\n    Filed: #992\n\tFiled: #991\n\n   Filed: #779\n' "$HEAD_LINE" > "$T/legacy9.md"
mkc "$T/legacy9.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy9.md"
assert_eq "read · legacy: a line indented by four spaces or a tab is an example, three spaces are text" '[778, 779]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/legacy9.json" --me alice 2>/dev/null | jget 'd["legacy"]')"
printf '%s\nFiled: #778\n\nThe format of a ledger:\n```\n<!-- idd:followup-ledger v1 {} -->\n```\nFiled: #779\n' "$HEAD_LINE" > "$T/legacy10.md"
mkc "$T/legacy10.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy10.md"
assert_eq "read · legacy: a marker shown inside a code block does not hide the comment" '[778, 779]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/legacy10.json" --me alice 2>/dev/null | jget 'd["legacy"]')"
printf '%s\nFiled: #778\n~~~\nexample\n~~~\n<!-- idd:followup-ledger v1 {} -->\n' "$HEAD_LINE" > "$T/legacy11.md"
mkc "$T/legacy11.json" 5 alice OWNER 2026-11-20T00:00:00Z "$T/legacy11.md"
assert_eq "read · legacy: a marker after a code block has closed still hides the comment" '[]' \
  "$(python3 "$LEDGER" read --repo "$REPO" --issue 42 --comments "$T/legacy11.json" --me alice 2>/dev/null | jget 'd["legacy"]')"

# ---------------------------------------------------------------- pending: the issue of a row is looked up by its key
# search FILE [NUMBER LOGIN ASSOC STATE BODY-LINE|pr]... — an answer of GET search/issues
mksearch() {
  python3 - "$@" <<'PY'
import json, sys
out, rest = sys.argv[1], sys.argv[2:]
items = []
for i in range(0, len(rest), 5):
    number, login, assoc, state, line = rest[i:i + 5]
    item = {"number": int(number), "user": {"login": login}, "author_association": assoc, "state": state.split("+")[0],
            "body": "A finding.\n\n" + line + "\n"}
    if state.endswith("+pr"):
        item["pull_request"] = {"url": "x"}
    items.append(item)
json.dump({"total_count": len(items), "incomplete_results": False, "items": items}, open(out, "w", encoding="utf-8"))
PY
}
KEY1='<!-- idd:followup-key v1 42-F1 -->'
pending_case() { # name comments want-json-of [[id, found, issues]...]  (env: STUB_SEARCH, STUB_FULL_NAME)
  PEND_OUT=$(IDD_GH_BIN="$T/stub-gh" python3 "$LEDGER" pending --repo "$REPO" --issue 42 --comments "$2" 2>/dev/null); PEND_RC=$?
  assert_eq "pending · $1" "$3" "$(printf '%s' "$PEND_OUT" | jget '[[x["id"], x["found"], x["issues"]] for x in d["rows"]]')"
}
export STUB_FULL_NAME="octo/demo"
# spec-example: verify-followup-ledger / which issue carries the key of a pending row
# One issue carries the line. The others the search also returned do not count: a longer key, a pull request,
# the verified issue itself, and an issue by an account that can only read.
mksearch "$T/s_one.json" 812 alice OWNER closed "$KEY1" 813 alice OWNER open '<!-- idd:followup-key v1 42-F10 -->' \
  814 alice OWNER open+pr "$KEY1" 42 alice OWNER open "$KEY1" 815 reader MEMBER open "$KEY1" 816 alice OWNER open "the key is \`$KEY1\`"
export STUB_SEARCH="$T/s_one.json"; : > "$STUB_LOG"
pending_case "one issue carries the key, closed or not" "$T/plan.json" '[["F1", "one", [812]]]'
assert_exit "pending · one issue carries the key: exit" 0 "$PEND_RC"
assert_eq "pending · the answer names the marker" "\"$KEY1\"" "$(printf '%s' "$PEND_OUT" | jget 'd["rows"][0]["marker"]')"
assert_eq "pending · the search is a GET with the query in the path, under the name the repository has now" 1 \
  "$(grep -c '^api search/issues?q=repo%3Aocto%2Fdemo%20is%3Aissue%20in%3Abody%20%22idd%3Afollowup-key%20v1%2042-F1%22&per_page=100$' "$STUB_LOG")"
mksearch "$T/s_many.json" 812 alice OWNER closed "$KEY1" 817 carol COLLABORATOR open "$KEY1"
STUB_SEARCH="$T/s_many.json" pending_case "two issues carry the key" "$T/plan.json" '[["F1", "many", [812, 817]]]'
mksearch "$T/s_none.json" 813 alice OWNER open '<!-- idd:followup-key v1 42-F10 -->'
STUB_SEARCH="$T/s_none.json" pending_case "the search answered and no issue carries the key" "$T/plan.json" '[["F1", "none", []]]'
STUB_SEARCH="$T/does-not-exist.json" pending_case "the search failed" "$T/plan.json" '[["F1", "unknown", []]]'
mksearch "$T/s_ghost.json" 812 ghost MEMBER open "$KEY1"
STUB_SEARCH="$T/s_ghost.json" pending_case "the write access of the author of a hit cannot be read" "$T/plan.json" '[["F1", "unknown", []]]'
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); d["incomplete_results"]=True; json.dump(d, open(sys.argv[2],"w"))' "$T/s_one.json" "$T/s_incomplete.json"
STUB_SEARCH="$T/s_incomplete.json" pending_case "GitHub says the results are incomplete" "$T/plan.json" '[["F1", "unknown", []]]'
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); d["total_count"]=250; json.dump(d, open(sys.argv[2],"w"))' "$T/s_one.json" "$T/s_cut.json"
STUB_SEARCH="$T/s_cut.json" pending_case "more hits than one page holds" "$T/plan.json" '[["F1", "unknown", []]]'
STUB_FULL_NAME="" pending_case "the current name of the repository cannot be read" "$T/plan.json" '[["F1", "unknown", []]]'
assert_grep "pending · the name cannot be read: the reason says so" 'current name' "$(printf '%s' "$PEND_OUT" | jget 'd["rows"][0]["reason"]')"
: > "$STUB_LOG"
STUB_FULL_NAME="new/name" pending_case "a renamed repository" "$T/plan.json" '[["F1", "one", [812]]]'
assert_eq "pending · a renamed repository: the search runs under the current name" 1 "$(grep -c '^api search/issues?q=repo%3Anew%2Fname%20' "$STUB_LOG")"
: > "$STUB_LOG"
pending_case "a ledger without a pending row" "$T/fill.json" '[]'
assert_eq "pending · a ledger without a pending row: GitHub is asked for the write access of the author only" \
  'api repos/octo/demo/collaborators/alice/permission' "$(cat "$STUB_LOG")"
pending_case "no ledger" "$T/empty.json" '[]'
PB=$(python3 "$LEDGER" pending --repo "$REPO" --issue 42 --comments "$T/c5.json" 2>/dev/null); rc=$?
assert_exit "pending · a ledger that cannot be read: exit" 3 "$rc"
assert_eq "pending · a ledger that cannot be read: status" '"error"' "$(printf '%s' "$PB" | jget 'd["status"]')"
unset STUB_SEARCH STUB_FULL_NAME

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
           "body": "<!-- idd:followup-ledger v1 {} -->\n### Follow-up Findings Filed\n"}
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
L_NOISSUE=$(printf '%s\n' "$STEP5B" | grep -F -- '- 對到的那一列沒有 issue')
L_REFUSE=$(printf '%s\n' "$STEP5B" | grep -F '**對照表貼不出去時。**')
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
require "Step 5b: apply comes after the IC_R011 checkpoint has decided" test "$P_IC" -gt 0 -a "$P_IC" -lt "$P_APPLY"
refute_grep_re "Step 5b does not write the ledger with gh api" 'gh api [^|]*(-X|--method)' "$STEP5B"

# spec-example: verify-followup-ledger / Step 5b says how to record a match with an issue in legacy
L_LEGACY=$(printf '%s\n' "$STEP5B" | grep -F '對到 `legacy` 列出的 issue')
require "Step 5b has one rule for a match with legacy" test "$(printf '%s\n' "$L_LEGACY" | grep -c .)" -eq 1
assert_grep "Step 5b: a match with legacy is written to the list legacy" '寫進 `legacy` 清單' "$L_LEGACY"
assert_grep "Step 5b: several findings on one issue of legacy are one entry" '只寫一次' "$L_LEGACY"
refute_grep_re "Step 5b: a match with legacy no longer goes into new" '寫進 `new`' "$L_LEGACY"
assert_grep "Step 5b: a match with legacy files no issue" '不再開 issue' "$L_LEGACY"
assert_grep "Step 5b: a match with legacy goes to the ledger of the issue that lists it" '列出它的那一張' "$L_LEGACY"
assert_grep "Step 5b: a match with legacy carries the number of that existing issue" '寫那張既有 issue 的號碼' "$L_LEGACY"
assert_grep "Step 5b: legacy is compared before a row without an issue is sent to the checkpoint" '先看 `legacy`' "$L_NOISSUE"
assert_grep "Step 5b: a row without an issue that legacy answers is filed with that number, nothing new is filed" '不開新的' "$L_NOISSUE"
assert_grep "Step 5b: a row both found again and judged not valid counts as found again" '以又出現為準' "$STEP5B"
L_BOTHWAYS=$(printf '%s\n' "$STEP5B" | grep -F '以又出現為準')
assert_grep "Step 5b: found again means no refuted, and the rest follows the rules for a match" '不寫 `refuted`，其餘照對到一列的規則' "$L_BOTHWAYS"
refute_grep_re "Step 5b: found again is not reduced to matched alone" '只寫 `matched`' "$L_BOTHWAYS"
L_RERUN=$(printf '%s\n' "$STEP5B" | grep -F '這份報告已經套用過')
require "Step 5b has one rule for a report that was applied before" test "$(printf '%s\n' "$L_RERUN" | grep -c .)" -eq 1
assert_grep "Step 5b: a report applied before is recognised from rounds, before anything is filed" '`rounds` 裡已經有這一份報告' "$L_RERUN"
assert_grep "Step 5b: its findings are recognised by key and do not go through the checkpoint again" '不再進 checkpoint' "$L_RERUN"
require "Step 5b: that rule comes before the filing step" test "$(pos '這份報告已經套用過')" -lt "$(pos '**4. 開 issue。**')"
assert_grep "Step 5b: an issue of legacy fills a row of the same verified issue only" '同一張被驗證的 issue' "$L_NOISSUE"
assert_grep "Step 5b: one issue of legacy fills one row" '只補回一列' "$L_NOISSUE"
assert_grep "Step 5b: every new entry carries its key" '`key`' "$(printf '%s\n' "$STEP5B" | grep -F '`new` 的每一筆都要有')"
assert_grep "Step 5b: a bypass writes new entries only for findings without a row" '只為對照表裡還沒有列的 finding' "$(printf '%s\n' "$STEP5B" | grep -F '整批略過時')"
assert_grep "Step 5b: a refused reason of a new row is corrected in that entry" '那一筆的標題或 `reason`' "$L_REFUSE"
assert_grep "Step 0: the summary has the failed read" 'read 結束碼不是 0 時一張都不開、也不貼' "$(grep -F 'TaskCreate(name="triage_followup_issues"' "$SKILL")"

# spec-example: verify-followup-ledger / Step 5b stops for an account that cannot write
L_WRITER=$(printf '%s\n' "$STEP5B" | grep -F '`writer` 不是 `true`')
require "Step 5b has one rule for an account that cannot write" test "$(printf '%s\n' "$L_WRITER" | grep -c .)" -eq 1
assert_grep "Step 5b: an account that cannot write files no follow-up issue and posts no ledger" '不開 follow-up issue、不貼對照表' "$L_WRITER"
assert_grep "Step 5b: its findings stay in the report" 'finding 留在報告裡' "$L_WRITER"
assert_grep "Step 5b: the output says so" '的 follow-up 沒有開，留在報告裡' "$L_WRITER"
require "Step 5b: the rule on writer comes before the matching step" test "$(pos '`writer` 不是 `true`')" -gt 0 -a "$(pos '`writer` 不是 `true`')" -lt "$(pos '**3. 對應。**')"
assert_grep "Step 5b: a permission that cannot be read is one of the causes of a null legacy" '查不到某一則留言作者的寫入權' "$(printf '%s\n' "$STEP5B" | grep -F -- '- **`read` 的結束碼不是 0**')"

# spec-example: verify-followup-ledger / the lowest-numbered issue takes a finding that belongs to no section
assert_grep "Step 5b: every verified issue's ledger is read before matching" '每一張被驗證的 issue 的對照表' "$STEP5B"
assert_grep "Step 5b: a finding of no section goes to the lowest number" '號碼最小' "$STEP5B"
assert_grep "Step 5b: the numbers are compared as integers" '以整數比較' "$STEP5B"
assert_grep "Step 5b: the rule is about a finding of no section" '不屬於任何一節的，寫進號碼最小的那一張' "$STEP5B"
P_ALL=$(pos '先讀完每一張被驗證的 issue 的對照表，才做下一步'); P_MATCH=$(pos '**3. 對應。**')
P_ASSIGN=$(pos '**2. 決定每一筆屬於哪一張對照表。**'); P_FILE=$(pos '**4. 開 issue。**')
require "Step 5b: each finding is assigned to a ledger before anything is filed" test "$P_ASSIGN" -gt 0 -a "$P_ASSIGN" -lt "$P_MATCH" -a "$P_MATCH" -lt "$P_FILE"
require "Step 5b: every ledger is read before matching begins" test "$P_ALL" -gt 0 -a "$P_ALL" -lt "$P_MATCH"

# spec-example: verify-followup-ledger / Step 5b states the fallback
assert_grep "Step 5b: a non-zero exit falls back" '結束碼不是 0' "$STEP5B"
assert_grep "Step 5b: a ledger gh-egress refuses" '`gh-egress.sh` 拒絕' "$STEP5B"
assert_grep "Step 5b: the fallback is reported" '對照表沒有更新' "$STEP5B"
L_REFUSE=$(printf '%s\n' "$STEP5B" | grep -F '**對照表貼不出去時。**')
assert_grep "Step 5b: a refused title of a new row is corrected in the decisions" '改 `<VERIFY_DIR>/ledger-<N>.json` 裡那一筆的標題' "$L_REFUSE"
assert_grep "Step 5b: a refused title of an existing row is corrected with retitle" '在 `retitle` 寫' "$L_REFUSE"
assert_grep "Step 5b: apply is run again after the correction" '重跑 `apply` 再貼' "$L_REFUSE"
assert_grep "Step 5b: no issue is filed again after a refusal" '不要再開一次' "$L_REFUSE"
assert_grep "Step 5b: a ledger that still cannot be posted before anything was filed means nothing is filed" '建立 issue 之前的那一次，這一張 issue 這一輪就不建立' "$L_REFUSE"
assert_grep "Step 5b: a ledger that cannot be posted after the issues were filed leaves their pending rows" 'pending 列留在上一次貼出的對照表上' "$L_REFUSE"
refute_grep_re "Step 5b: a refused ledger no longer falls back to an unmarked comment" '不帶標記' "$L_REFUSE"
L_READ=$(printf '%s\n' "$STEP5B" | grep -F -- '- **`read` 的結束碼不是 0**')
require "Step 5b has one rule for a ledger that cannot be read" test "$(printf '%s\n' "$L_READ" | grep -c .)" -eq 1
assert_grep "Step 5b: when read fails, no follow-up issue is filed (#768)" '一張 follow-up issue 都不開' "$L_READ"
assert_grep "Step 5b: ...whatever legacy is" '不論 `legacy` 是一份清單還是 `null`' "$L_READ"
assert_grep "Step 5b: ...no comment is posted" '不貼留言' "$L_READ"
assert_grep "Step 5b: ...the findings stay in the report" 'finding 留在報告裡' "$L_READ"
assert_grep "Step 5b: ...and the run goes on" '不停下' "$L_READ"
assert_grep "Step 5b: ...and the step is run again for the same report once the ledger is repaired" '對同一份報告重跑' "$L_READ"
refute_grep "Step 5b: no unmarked comment is posted any more" '另貼一則以' "$STEP5B"
refute_grep "Step 5b: no issue is filed without a row" '唯一沒有先記下一列就建立 issue 的情況' "$STEP5B"
assert_grep "Step 5b: the filing step leaves the findings of such an issue alone" '屬於一張 `read` 結束碼不是 0 的 issue 的 finding 不開' "$STEP5B"
assert_grep "the reference says it too" '一張 follow-up issue 都不開' "$(cat "$PLUGIN/references/followup-ledger.md")"
assert_grep "ic-r011 4.1 no longer names an unmarked comment" '讀不到時不開 issue、不貼留言' "$(grep -F '| `/idd-verify` | `### Follow-up' "$PLUGIN/references/ic-r011-checkpoint.md")"
L_APPLY=$(printf '%s\n' "$STEP5B" | grep -F -- '- **`apply` 的結束碼不是 0**')
assert_grep "Step 5b: when read fails, apply is not run" '不跑 `apply`' "$L_READ"
assert_grep "Step 5b: when apply fails, nothing is filed again" '不要再開一次' "$L_APPLY"
assert_grep "Step 5b: when apply fails, the coordinator does not return to matching or filing" '也不要回第 3 步或第 4 步' "$L_APPLY"
refute_grep_re "Step 5b does not promise that the next round imports the fallback comment" '下一輪[^。]*收進' "$STEP5B"
assert_grep "Step 5b: a refused title of an imported row is corrected in the titles file" '匯入的列改 titles 檔' "$L_REFUSE"
SEC42=$(awk '/^### 4\.2 / { f = 1 } /^### 4\.3 / { f = 0 } f' "$REF")
assert_grep "the reference lists the new audit literal" 'Already tracked: F<n> (#<issue>)' "$SEC42"
assert_grep "the reference lists the form without an issue" '沒有 issue 的列寫成 `F<n>`' "$SEC42"
assert_grep "the reference lists the literal for a refuted row" 'Judged not valid: F<n>' "$SEC42"

# spec-example: verify-followup-ledger / Step 5b sends a matched row without an issue through the checkpoint
L_NOISSUE=$(printf '%s\n' "$STEP5B" | grep -F -- '- 對到的那一列沒有 issue')
require "Step 5b has one rule for a matched row without an issue" test "$(printf '%s\n' "$L_NOISSUE" | grep -c .)" -eq 1
assert_grep "Step 5b: such a finding goes through the checkpoint" '進第 4 步的 checkpoint' "$L_NOISSUE"
assert_grep "Step 5b: a row filed later is written to filed" '寫進 `filed`' "$L_NOISSUE"
assert_grep "Step 5b: a row judged not valid is written to refuted" '第 5 步寫進 `refuted`' "$STEP5B"

# spec-example: verify-followup-ledger / Step 5b files one issue for each finding
assert_grep "Step 5b: findings of a round are not merged" '不把這一輪的幾筆 finding 合成一筆' "$STEP5B"
refute_grep_re "Step 5b no longer allows merging similar findings" '可以先合併成一筆' "$STEP5B"
assert_grep "Step 5b: the first round without a finding is the one exception" '不建一張空的對照表' "$STEP5B"
assert_grep "Step 5b: the values are written in single quotes" "--decisions '<VERIFY_DIR>/ledger-<N>.json'" "$STEP5B"
refute_grep_re "Step 5b puts no placeholder in double quotes" '"<[A-Za-z_/]+>' "$STEP5B"
# every line of every bash block, continuation lines included, and the one option the text names inline
CMDS=$(printf '%s\n' "$STEP5B" | awk '/^```bash/ { f = 1; next } /^```/ { f = 0 } f && !/^#/')
require "Step 5b has commands to check" test "$(printf '%s\n' "$CMDS" | grep -c .)" -ge 4
assert_eq "Step 5b: every placeholder in a command block is inside single quotes" 0 \
  "$(printf '%s\n' "$CMDS" | sed "s/'[^']*'//g" | grep -c '<[A-Za-z_/]*>')"
INLINE=$(printf '%s\n' "$STEP5B" | grep -o -- '`--titles [^`]*`')
require "Step 5b names the --titles option inline" test -n "$INLINE"
assert_eq "Step 5b: the placeholder of the inline --titles option is inside single quotes" 0 \
  "$(printf '%s\n' "$INLINE" | sed "s/'[^']*'//g" | grep -c '<[A-Za-z_/]*>')"
refute_grep_re "Step 5b has no rule that merges findings, in either language" '(可以先合併|may be merged|MAY be merged)' "$STEP5B"
assert_grep "Step 5b: a value that holds a single quote" "寫成 \`'\\''\`" "$STEP5B"
assert_grep "Step 5b: a reason is data too" '`reason`' "$(printf '%s\n' "$STEP5B" | grep -F '當成資料讀')"
L_NOTFILED=$(printf '%s\n' "$STEP5B" | grep -F '在送出前就被拒絕的 finding')
assert_grep "Step 5b: a finding whose filing was refused is recorded through not_filed" '在 `not_filed` 寫' "$L_NOTFILED"
assert_grep "Step 5b: its row becomes not-filed" '`outcome` 變成 `not-filed`' "$L_NOTFILED"
assert_grep "Step 5b: a round skipped as a whole still writes each finding" '整批略過時，每一筆仍各寫一筆' "$STEP5B"
assert_grep "Step 5b: one row without an issue goes through the checkpoint once" '同一列只進一次 checkpoint' "$L_NOISSUE"
assert_grep "Step 0: the task list says that a matched row without an issue is filed too" '對到沒開過的列' "$(grep -F 'TaskCreate(name="triage_followup_issues"' "$SKILL")"
L_NULL=$L_READ
assert_grep "Step 5b: when the comments cannot be read, nothing is filed and nothing is posted" '一張 follow-up issue 都不開，也不貼留言' "$L_NULL"
refute_grep_re "Step 5b: the branch of a failed apply does not say that nothing is posted" '不貼留言' "$L_APPLY"
assert_grep "Step 5b: a matched row without an issue that is not filed again is written to matched, never to new" '不寫進 `new`' "$L_NOISSUE"
assert_grep "Step 5b: a reason longer than the limit is shortened before it is written" '前 200 個字元' "$STEP5B"
assert_grep "Step 5b: a failed apply before anything was filed files nothing" '這時還沒有建立任何 issue，這一張 issue 這一輪就不建立' "$L_APPLY"
assert_grep "Step 5b: a failed apply after the issues were filed leaves their pending rows" 'pending 列已經貼在對照表上' "$L_APPLY"

# spec-example: verify-followup-ledger / Step 5b says which issues get a ledger in a round without a finding
L_WHICH=$(printf '%s\n' "$STEP5B" | grep -F '**5. 重寫對照表。**')
require "Step 5b has one paragraph on which issues are rewritten" test "$(printf '%s\n' "$L_WHICH" | grep -c .)" -eq 1
assert_grep "Step 5b: an issue that has a ledger, or old comments to import, is rewritten in every round" '它已經有對照表、或它的 `legacy` 不是空的' "$L_WHICH"
assert_grep "Step 5b: an issue that meets none of the conditions gets no comment" '都不符合的 issue 不貼任何留言' "$L_WHICH"
assert_grep "Step 5b: a round without a finding still writes the decisions, with two empty lists" '這一輪沒有 `Follow-up` finding 時，`matched` 與 `new` 都是空清單' "$STEP5B"

# spec-example: verify-followup-ledger / Step 5b names the comment a round is identified by
L_REPORT=$(printf '%s\n' "$STEP5B" | grep -F '`<REPORT_ID>` 是 Step 4')
require "Step 5b has one line that says where the report id comes from" test "$(printf '%s\n' "$L_REPORT" | grep -c .)" -eq 1
assert_grep "Step 5b: the report id is the number after #issuecomment-" '`#issuecomment-` 後面的數字' "$L_REPORT"
assert_grep "Step 5b: with a master and pointers, the id is the master's" '用 master 那一則的' "$L_REPORT"
assert_grep "Step 5b: every verified issue of the round uses the same id" '每一張被驗證的 issue 的對照表都用同一個數字' "$L_REPORT"
assert_grep "Step 5b: never the id of a pointer" '不用 pointer 的' "$L_REPORT"
# Step 4 does post one master and several pointers in those modes, and captures the master's URL
STEP4=$(awk '/^### Step 4: Comment/ { f = 1 } /^### Step 4\.5:/ { f = 0 } f' "$SKILL")
require "Step 4 is found in the skill" test -n "$STEP4"
assert_grep "Step 4: the URL of the master is captured" 'MASTER_URL=' "$STEP4"
assert_grep "Step 4: PR mode posts the master to the pull request and a pointer to every issue" '| **PR mode** | `gh pr comment $PR` | **每個** PR ref'"'"'d issue 都貼 pointer |' "$STEP4"

# spec-example: verify-followup-ledger / Step 5b names the exception and the order of two matches
L_NEWONLY=$(printf '%s\n' "$STEP5B" | grep -F '`new` 只放對照表裡還沒有列的 finding')
assert_grep "Step 5b: an issue that is already a row is refused in new" 'issue 號已經是某一列的會被拒絕' "$L_NEWONLY"
assert_grep "Step 5b: except the same round and the same key, when the report is applied again" '同一輪、同一個 `key` 的那一筆除外' "$L_NEWONLY"
L_TWOWAYS=$(printf '%s\n' "$STEP5B" | grep -F -- '- 同一筆 finding 既對到另一張被驗證 issue 的 `legacy`')
require "Step 5b has one rule for a finding that matches another issue's legacy and a row without an issue of its own" test "$(printf '%s\n' "$L_TWOWAYS" | grep -c .)" -eq 1
assert_grep "Step 5b: legacy wins and nothing is filed" '以 `legacy` 為準：不再開 issue' "$L_TWOWAYS"
assert_grep "Step 5b: the number goes to the ledger whose legacy lists it" '寫進列出它的那一張的 `legacy`' "$L_TWOWAYS"
assert_grep "Step 5b: the row of its own ledger is matched, and is not filled across ledgers" '自己那一列這一輪寫 `matched`，不用另一張的 `legacy` 補它' "$L_TWOWAYS"
require "Step 5b: that rule is part of the matching step" test "$(pos '既對到另一張被驗證 issue 的 `legacy`')" -gt "$(pos '**3. 對應。**')" -a "$(pos '既對到另一張被驗證 issue 的 `legacy`')" -lt "$(pos '**4. 開 issue。**')"
# two rules that had no check of their own (#777 item 8)
assert_grep "Step 5b: the number legacy answers for a row without an issue is written to filed" '第 5 步在 `filed` 寫那個號碼' "$L_NOISSUE"
assert_grep "Step 5b: the reason of an existing row is changed through retitle" '在 `retitle` 寫 `{"F2": {"reason": "…"}}`' "$L_NOISSUE"
assert_grep "Step 5b: retitle takes a title, or an object with a reason" '用來改既有列沒開的原因' "$STEP5B"

# spec-example: verify-followup-ledger / Step 5b records a finding before it files it
L_FIRST=$(printf '%s\n' "$STEP5B" | grep -F '**先記再開（#768）。**')
require "Step 5b has one paragraph on recording before filing" test "$(printf '%s\n' "$L_FIRST" | grep -c .)" -eq 1
assert_grep "Step 5b: a new finding to be filed is written as pending" '在 `new` 寫 `"outcome": "pending"`' "$L_FIRST"
assert_grep "Step 5b: an existing row to be filed is written to pending" '寫進 `"pending": ["F2"]`' "$L_FIRST"
assert_grep "Step 5b: the issue is created only after the ledger was posted" '對照表貼出之後才建立 issue' "$L_FIRST"
assert_grep "Step 5b: the marker goes into the body of the issue" '`marker` 原樣放在 issue 正文的最後一行' "$L_FIRST"
assert_grep "Step 5b: apply runs a second time with the same report" '用同一個 `<REPORT_ID>` 再跑一次 `apply`' "$L_FIRST"
assert_grep "Step 5b: an unknown result leaves the row pending" '結果不明的什麼都不加，留著 pending' "$L_FIRST"
assert_grep "Step 5b: no issue without a posted ledger" '對照表沒有貼成功就不建立 issue' "$L_FIRST"
assert_grep "Step 5b: a match is recorded in keys" '在 `keys` 記下它對到哪一列' "$L_FIRST"
P_FIRST=$(pos '**先記再開（#768）。**'); P_PENDCMD=$(pos 'followup-ledger.py" pending')
require "Step 5b: the paragraph comes after apply, and the pending command after the paragraph" test "$P_APPLY" -lt "$P_FIRST" -a "$P_FIRST" -lt "$P_PENDCMD"
# spec-example: verify-followup-ledger / Step 5b holds a row whose issue cannot be found
L_ONLYONE=$(printf '%s\n' "$STEP5B" | grep -F '只有 `found` 是 `one`')
require "Step 5b has one rule for the answers of the pending command" test "$(printf '%s\n' "$L_ONLYONE" | grep -c .)" -eq 1
assert_grep "Step 5b: only one is an answer" '才把那個號碼寫進 `filed`，不建立新的' "$L_ONLYONE"
assert_grep "Step 5b: none, many and unknown file nothing" '`none`、`many`、`unknown` 都不建立 issue，那一列留著' "$L_ONLYONE"
assert_grep "Step 5b: a search that found nothing is not proof" '搜尋查不到不等於沒開過' "$L_ONLYONE"
assert_grep "Step 5b: the held row is reported" '等人核對' "$L_ONLYONE"
assert_grep "Step 5b: the rules are in the reference" 'references/followup-ledger.md' "$L_ONLYONE"
assert_grep "Step 5b: a finding that matches a pending row is not filed" '不進 checkpoint、不建立 issue' "$(printf '%s\n' "$STEP5B" | grep -F -- '- 對到的那一列是 `pending`')"
assert_grep "Step 5b: the filing step only decides" '這一步只做決定' "$STEP5B"
assert_grep "Step 5b: a matched row without an issue is recorded as pending before it is filed" '先寫進 `pending`' "$L_NOISSUE"
assert_grep "Step 5b: a report applied again finds matched rows through seen" '那一輪的 `seen` 裡有這個 `key` 的' "$L_RERUN"
assert_grep "Step 0: the task list puts recording before creating" '要開的先記成 pending 列' "$(grep -F 'TaskCreate(name="triage_followup_issues"' "$SKILL")"
assert_grep "the reference lists the literal for a pending row" 'Pending: F<n> (key <N>-F<n>)' "$SEC42"

# spec-example: verify-followup-ledger / the reference states how a pending row ends
LREF="$PLUGIN/references/followup-ledger.md"
require "the reference on recording before filing exists" test -f "$LREF"
assert_output_grep "reference: the ways a pending row ends are a closed list" '只有這三種結束方式，不得依性質相似類推第四種' "$LREF"
assert_output_grep "reference: a result that is not known writes nothing" '指令送出了但沒有收到結果（逾時、連線中斷、session 被打斷）時，什麼都不寫' "$LREF"
assert_output_grep "reference: the four answers are a closed list" '`found` 只有這四種，各自的做法是固定的' "$LREF"
assert_eq "reference: none, many and unknown each say that nothing is filed" 3 "$(grep -E '^\| `(none|many|unknown)` \|' "$LREF" | grep -c '不建立。那一列留著 pending')"
assert_output_grep "reference: one fills the row and files nothing" '| `one` | 恰好一張 issue 帶著這個鍵 | 不建立新的。' "$LREF"
assert_output_grep "reference: nothing found is not never filed" '`none` 不是「沒開過」' "$LREF"
assert_output_grep "reference: the marker is the last line of the body, on its own" '原樣、獨立一行放在那一張 issue 正文的最後' "$LREF"
assert_output_grep "reference: a failed first apply files nothing" '第 1 步的 `apply` 失敗，或對照表貼不出去：不建立任何 issue' "$LREF"
assert_output_grep "reference: only the row is held" '停下的只有那一列' "$LREF"
assert_output_grep "reference: what was left out is named" '兩個 session 同時對同一張被驗證的 issue 跑 Step 5b 的互斥' "$LREF"
assert_output_grep "reference: the marker the helper prints is the one the reference names" "$(python3 "$LEDGER" apply --repo "$REPO" --issue 42 --report-id 7724000001 --decisions "$T/plan-d.json" --out "$T/plan-o.md" --comments "$T/empty.json" --me alice 2>/dev/null | jget 'd["pending"][0]["marker"]' | sed 's/42-F1/<被驗證的 issue 號>-<列編號>/; s/^"//; s/"$//')" "$LREF"
assert_grep "Step 5b: the warning line is written in both cases" '兩種情況都在 verify 的輸出寫一行' "$STEP5B"
assert_grep "Step 5b: a row filed later as parked names its outcome" '"outcome": "parked-b"' "$L_NOISSUE"
assert_grep "Step 5b: where the scratch directory comes from" 'resolve_scratch_dir' "$STEP5B"

print_summary "followup-ledger"
