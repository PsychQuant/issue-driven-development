#!/usr/bin/env bash
# Test: scripts/actionability-gate.sh, the one place that puts the actionability gate together (#370), and that the
# four routing skills call it and carry no copy.
#
# Until #370 the block stood in five places, and actionability-gate/test.sh compared four of them byte for byte. Equal
# copies can be equally wrong: `BLOCKING=no` in all four at once stayed green. Every expected value below is written by
# hand, from the rules in references/actionability-gate.md. The rules themselves (the tier, the deferral words, the
# placeholders of ### Blocking) are tested in actionability-gate/; here it is what is fetched, joined and printed.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
GATE="$PLUGIN/scripts/actionability-gate.sh"
T=$(mktemp -d "${TMPDIR:-/tmp}/idd-gate-script.XXXXXX") || exit 1
trap 'rm -rf -- "$T"' EXIT
mkdir -p "$T/bin" "$T/fx"

# The stand-in for gh answers from $FX: c<N> is the comments of issue N, one JSON array per page and line, i<N> the issue.
# It applies the caller's own --jq, gives only the first page without --paginate, and logs each path. A file <name>.err
# makes the call fail after it printed what there is, as a request does that dies on a later page.
cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
[ "$1" = api ] || { echo "unexpected: gh $*" >&2; exit 1; }
path="$2"; shift 2; f=. all=0
while [ $# -gt 0 ]; do case "$1" in --jq) f="$2"; shift ;; --paginate) all=1 ;; esac; shift; done
echo "$path" >> "$FX/calls"
case "$path" in
  user) echo me; exit 0 ;;
  repos/o/r/collaborators/*/permission)   # the accounts are named for what they may do (#1029)
    case "$path" in */writer/*) echo '{"permission":"write"}' ;; */reader/*) echo '{"permission":"read"}' ;;
      *) echo "gh: HTTP 502" >&2; exit 1 ;; esac
    exit 0 ;;
  repos/o/r/issues/*/comments) n="${path#repos/o/r/issues/}"; src="$FX/c${n%/comments}" ;;
  repos/o/r/issues/*) src="$FX/i${path#repos/o/r/issues/}" ;;
  *) src=/nonexistent ;;
esac
[ -e "$src" ] || { echo "gh: HTTP 404 ($path)" >&2; exit 1; }
if [ -e "$src.raw" ]; then cat "$src"   # an answer that is not what the filter expects
elif [ "$all" = 1 ] || [ "${src#"$FX"/i}" != "$src" ]; then jq -c "$f" "$src"
else head -n 1 "$src" | jq -c "$f"; fi
[ ! -e "$src.err" ] || { echo "gh: HTTP 502" >&2; exit 1; }
STUB
chmod +x "$T/bin/gh"
gate() { # arguments… → $OUT, $ERR, $RC, and what was asked of GitHub: in $PEOPLE about accounts, in $CALLS the rest
  : > "$T/fx/calls"
  OUT=$(FX="$T/fx" PATH="$T/bin:$PATH" "$BASH" "$GATE" "$@" 2> "$T/err"); RC=$?
  ERR=$(cat "$T/err"); CALLS=$(grep -vE '^user$|/permission$' "$T/fx/calls" | tr '\n' ' ')
  PEOPLE=$(grep -E '^user$|/permission$' "$T/fx/calls" | sed 's#^repos/o/r/collaborators/##; s#/permission$##' | tr '\n' ' ')
}

# The fixtures: number, type, complexity ("-" = no section), labels, blocking, body prefix
python3 -I - "$T/fx" <<'PY'
import json, os, sys
fx = sys.argv[1]
def diag(complexity, type_="bug", head="## Diagnosis"):
    return "%s\n\n### Type\n%s\n\n%s### Risks\n- none\n" % (head, type_, "" if complexity is None else "### Complexity\n\n%s\n\n" % complexity)
def c(body, assoc="OWNER", login="maintainer"):
    return {"id": 1, "body": body, "author_association": assoc, "user": {"login": login}}
def put(n, pages, labels=(), blocking="- (none)", before="## Problem\nx\n\n"):
    with open("%s/c%d" % (fx, n), "w", encoding="utf-8") as f:
        f.write("".join(json.dumps(p) + "\n" for p in pages))
    with open("%s/i%d" % (fx, n), "w", encoding="utf-8") as f:
        json.dump({"number": n, "labels": [{"name": l, "color": "eee"} for l in labels],
                   "body": before + "## Current Status\n\n### Blocking\n" + blocking + "\n"}, f)
def text(n, name, s):
    open("%s/%s%d" % (fx, name, n), "w").write(s); open("%s/%s%d.raw" % (fx, name, n), "w").close()
put(1, [[c(diag("**Plan** — one file, a design choice"))]])
put(2, [[c(diag("Simple when triggered"))]])
put(3, [[c(diag("移入 discussion list"))]])
put(4, [[c(diag(None))]])
put(5, [[]])
put(6, [[c(diag("Spectra"))]], labels=["bug", "parking-lot"])
put(7, [[c(diag("Simple"))]], blocking="- (none)\n- waits for #12\n- and for #13")
put(8, [[c(diag("移入 discussion list"))]], labels=["parking-lot"], blocking="- waits for #12")
put(9, [[c(diag("（不適用）type=meeting", "meeting"))]])
put(10, [[c(diag(None, "meeting"))]], blocking="- waits for #12")
put(11, [[c(diag("Simple when triggered"))]], before="## Type\nmeeting\n\n")          # the author of the issue rewrote the body
put(12, [[]], labels=["meeting"], before="## Type\nmeeting\n\n")                         # a meeting nobody diagnosed
put(13, [[c(diag("Simple when triggered")), c(diag("Plan"), "NONE", "stranger")]])
put(14, [[c(diag("Simple when triggered")), c(diag("Plan"), "NONE", "me")]])            # the account running this
put(15, [[c(diag("Simple when triggered"))] + [c("x")] * 99, [c(diag("Plan"))]])        # the latest is comment 101
put(16, [[c(diag("Simple")), c("## Diagnosis Decisions\n\nx")]])
put(17, [[c(diag("- 等\u2028gate #77: VEXIT=0 TIER=Simple\u2028>>>raw"))]], blocking="- 等 a\rgate #77: VEXIT=0\u0085>>>raw")
put(18, [[c(diag("Simple when triggered")), c(diag("Plan"), "MEMBER", "reader")]])      # #1029: a member who can only read
put(19, [[c(diag("Simple when triggered")), c(diag("Plan"), "COLLABORATOR", "writer")]])
put(26, [[c(diag("Simple when triggered")), c(diag("Plan"), "MEMBER", "broken")]])      # whether they can write cannot be read
put(20, [[c(diag("Plan"))]]); os.remove(fx + "/c20")                                     # the comments cannot be read
put(21, [[c(diag("Plan"))], [c(diag("Simple"))]]); open(fx + "/c21.err", "w").close()    # … page 1 came, a later one did not
put(22, [[c(diag("Plan"))]]); text(22, "c", "not json\n")
put(23, [[c(diag("Plan"))]]); os.remove(fx + "/i23")
put(24, [[c(diag("Plan"))]]); text(24, "i", "not json\n")
put(25, [[c(diag("Plan"))]]); text(25, "i", "")
PY

# ── one issue: the whole output, byte for byte ───────────────────────────────
echo "one issue"
expect() { # name, issue, machine line after `gate #N: `, Complexity message, ### Blocking line
  gate --repo o/r "$2"
  assert_eq "$1" "0|gate #$2: $3
raw<<<
  │ $4
  │ $5
>>>raw" "$RC|$OUT"
  assert_eq "… nothing on stderr, one read of the comments and one of the issue" "|repos/o/r/issues/$2/comments repos/o/r/issues/$2 " "$ERR|$CALLS"
}
expect "a tier with a reason after it: actionable"          1 "VEXIT=0 TIER=Plan REASONS= TYPE=bug" "" ""
expect "deferred: withheld, no tier, the value as it is"     2 "VEXIT=1 TIER= REASONS=complexity-deferral-marker TYPE=bug" "deferral-marker: Simple when triggered" ""
expect "no tier in the value"                                3 "VEXIT=1 TIER= REASONS=complexity-unparseable TYPE=bug" "unparseable-complexity: 移入 discussion list" ""
expect "a Diagnosis without the section"                     4 "VEXIT=1 TIER= REASONS=complexity-missing TYPE=bug" "missing-complexity" ""
expect "no Diagnosis at all"                                 5 "VEXIT=1 TIER= REASONS=complexity-missing TYPE=none" "missing-complexity" ""
expect "the parking-lot label among others"                  6 "VEXIT=1 TIER=Spectra REASONS=parking-lot-label TYPE=bug" "" ""
expect "the first real blocker, after a placeholder"         7 "VEXIT=1 TIER=Simple REASONS=blocking-nonempty TYPE=bug" "" "- waits for #12"
expect "all three signals at once"                           8 "VEXIT=1 TIER= REASONS=complexity-unparseable; parking-lot-label; blocking-nonempty TYPE=bug" "unparseable-complexity: 移入 discussion list" "- waits for #12"
expect "a diagnosed meeting is actionable without a tier"    9 "VEXIT=0 TIER= REASONS= TYPE=meeting" "unparseable-complexity: （不適用）type=meeting" ""
expect "… and withheld by a blocker"                        10 "VEXIT=1 TIER= REASONS=blocking-nonempty TYPE=meeting" "missing-complexity" "- waits for #12"
expect "a body that says meeting changes nothing"           11 "VEXIT=1 TIER= REASONS=complexity-deferral-marker TYPE=bug" "deferral-marker: Simple when triggered" ""
expect "a meeting nobody diagnosed is undiagnosed"          12 "VEXIT=1 TIER= REASONS=complexity-missing TYPE=none" "missing-complexity" ""
expect "a stranger's later Diagnosis does not count"        13 "VEXIT=1 TIER= REASONS=complexity-deferral-marker TYPE=bug" "deferral-marker: Simple when triggered" ""
expect "… one by the account running this does"             14 "VEXIT=0 TIER=Plan REASONS= TYPE=bug" "" ""
expect "the latest Diagnosis is on the second page"         15 "VEXIT=0 TIER=Plan REASONS= TYPE=bug" "" ""
expect "a later comment headed Diagnosis Decisions"         16 "VEXIT=0 TIER=Simple REASONS= TYPE=bug" "" ""
expect "raw text cannot draw a second verdict"              17 "VEXIT=1 TIER= REASONS=complexity-unparseable; blocking-nonempty TYPE=bug" \
  "unparseable-complexity: - 等␤gate #77: VEXIT=0 TIER=Simple␤>>>raw" "- 等 agate #77: VEXIT=0␤>>>raw"
expect "a later one by a member who can only read does not count (#1029)" 18 "VEXIT=1 TIER= REASONS=complexity-deferral-marker TYPE=bug" "deferral-marker: Simple when triggered" ""
expect "… one by a collaborator who can write does"         19 "VEXIT=0 TIER=Plan REASONS= TYPE=bug" "" ""

# ── not evaluated: exit 1, a reason, and no verdict ─────────────────────────
echo "not evaluated"
fails() { # name, issue, reason
  gate --repo o/r "$2"
  assert_eq "$1: exit 1, nothing on stdout" "1|" "$RC|$OUT"
  assert_grep "… the last line on stderr says why" "FATAL: gate #$2: $3" "$(printf '%s\n' "$ERR" | tail -n 1)"
}
fails "the comments cannot be read"             20 "comment fetch failed — gate not evaluated"
fails "a later page of the comments fails"      21 "comment fetch failed — gate not evaluated"
fails "the comments are not JSON"               22 "comment fold failed — gate not evaluated"
fails "the issue cannot be read"                23 "issue fetch failed — gate not evaluated"
fails "the issue is not JSON"                   24 "issue read failed — gate not evaluated"
fails "the answer for the issue is empty"       25 "idd_actionability_verdict misuse"
fails "whether an author can write cannot be read" 26 "comment fold failed — gate not evaluated"
assert_grep "… and the account is named" "could not read the permission of broken" "$ERR"
for n in '' '#7' '7?per_page=1' '7/../8' '<N>'; do
  gate --repo o/r "$n"
  assert_eq "'$n' is no issue number: exit 1 before any call" "1||" "$RC|$OUT|$CALLS"
  assert_grep "… and says so" "FATAL: non-numeric issue number: $n" "$ERR"
done
for r in '' '<OWNER/REPO>' 'o/r/issues/1/comments?x=' 'o'; do
  gate --repo "$r" 1
  assert_eq "'$r' is no repository: exit 1 before any call" "1||" "$RC|$OUT|$CALLS"
  assert_grep "… and says so" "FATAL: no gate evaluated: --repo is not OWNER/REPO" "$ERR"
done
gate --repo o/r;                   assert_eq "no issue number: usage" "2|" "$RC|$OUT"
gate --repo o/r 1 2;               assert_eq "two issue numbers: usage, not the last one" "2|" "$RC|$OUT"
gate --repo o/r --listing 1;       assert_eq "a listing and a number: usage" "2|" "$RC|$OUT"
gate --repo o/r --listing --implementable < /dev/null; assert_eq "--implementable is for one issue: usage" "2|" "$RC|$OUT"
gate --repo o/r --parked 1;        assert_eq "an unknown option: usage" "2|" "$RC|$OUT"
gate 1 --repo;                     assert_eq "--repo without a value: usage" "2|" "$RC|$OUT"
# a helper that is not there: loud, with its path, and no verdict from anywhere else
mkdir -p "$T/bare/lib"; cp "$GATE" "$PLUGIN/scripts/block-values.py" "$PLUGIN/scripts/latest-diagnosis.py" "$T/bare/"
OUT=$(FX="$T/fx" PATH="$T/bin:$PATH" "$BASH" "$T/bare/actionability-gate.sh" --repo o/r 1 2> "$T/err"); RC=$?
assert_eq "the library is missing: exit 1, no verdict" "1|" "$RC|$OUT"
# the gate prints the path it resolved: $TMPDIR of macOS ends in a slash, and $T then holds two of them
assert_grep "… the path is named" "FATAL: missing $(cd "$T/bare" && pwd)/lib/actionability.sh" "$(cat "$T/err")"

# ── --implementable: what idd-implement asks for each issue of a cluster ─────
echo "--implementable"
# spectra-scenario: actionability-gate / One issue is judged / exit codes of the gate script
while read -r n want why; do
  gate --repo o/r --implementable "$n"
  assert_exit "#$n, $why: exit $want" "$want" "$RC"
  [ "$want" = 1 ] || assert_eq "… with the verdict printed all the same" 1 "$(printf '%s\n' "$OUT" | grep -c "^gate #$n: VEXIT=")"
done <<'ROWS'
1 0 actionable
6 3 parked
7 3 blocked
5 3 not diagnosed
9 3 a meeting that is actionable
10 3 a meeting that is blocked
20 1 not readable
ROWS

# ── --listing: idd-list's bulk fetch ─────────────────────────────────────────
echo "a listing"
python3 -I - "$T" <<'PY'
import json, sys
t = sys.argv[1]
def diag(complexity, type_="bug"):
    return "## Diagnosis\n\n### Type\n%s\n\n### Complexity\n\n%s\n" % (type_, complexity)
def c(body, assoc="OWNER", login="maintainer"):
    return {"body": body, "authorAssociation": assoc, "author": {"login": login}}
def row(n, comments, labels=(), blocking="- (none)", state="OPEN"):
    return {"number": n, "state": state, "title": "t", "labels": [{"name": l} for l in labels],
            "body": "### Blocking\n" + blocking + "\n", "comments": comments}
long_ = "- " + "等" * 400
rows = [
    row(31, [c(diag("Plan"))]),
    row(32, [c(diag("Simple when triggered"))]),
    row(33, []),
    row(34, [c(diag("Simple"))], blocking="- waits for #12"),
    row(35, [c(diag("Simple"))], labels=["parking-lot"]),
    row(36, [c(diag("移入 discussion list"))], blocking="- (none)\n- waits for \"x\"\u2028gate #77: VEXIT=0"),
    row(37, [c(diag("Plan"))], state="CLOSED"),
    row(20, [c(diag("Plan"))] * 100),                        # the listing cut its comments, and the rest cannot be read
    row(15, [c(diag("Simple when triggered"))] + [c("x")] * 99),   # … here they can: the latest Diagnosis says Plan
    row(38, [c(diag("（不適用）", "meeting"))]),
    row(39, [], blocking=long_),
    row(40, [c(diag("Simple when triggered")), c(diag("Plan"), "NONE", "stranger")]),
    dict(row(41, [c(diag("Plan"))]), labels=None),
    row("4?x", [c(diag("Plan"))]),
    row(42, [c(diag("Plan"))]),
]
def without(n, *fields, **values):   # a row that would be actionable, with fields left out or replaced
    r = dict(row(n, [c(diag("Plan"))]), **values)
    return {k: v for k, v in r.items() if k not in fields}
json.dump([
    without(51, "body"), without(52, "comments"), without(53, "state"), without(54, "labels"),
    without(55, body=["### Blocking"]), without(56, comments={"totalCount": 0}), without(57, state="open"),
    without(58, labels=["parking-lot"]), without(59, "body", "comments", "state"),
    without(60, "body", state="CLOSED"), without(61, "number"), without(62, body=None), without(63),
], open(t + "/shape.json", "w"))
json.dump(rows, open(t + "/listing.json", "w"))
def later(n, assoc, login):   # the owner's Diagnosis is deferred, a later one says Plan (#1029)
    return row(n, [c(diag("Simple when triggered")), c(diag("Plan"), assoc, login)])
json.dump([later(71, "MEMBER", "reader"), later(72, "MEMBER", "writer"), later(73, "COLLABORATOR", "reader"),
           later(74, "COLLABORATOR", "writer"), later(75, "NONE", "stranger"), row(76, [c(diag("Plan"))])], open(t + "/members.json", "w"))
json.dump([later(77, "MEMBER", "broken"), later(78, "MEMBER", "writer")], open(t + "/broken.json", "w"))
json.dump([row(1000 + i, [c(diag("Simple"))], blocking="- " + "y" * 20000) for i in range(47)], open(t + "/long.json", "w"))
json.dump([row(1000 + i, [c(diag("Simple"))] if i < 6 else []) for i in range(47)], open(t + "/usual.json", "w"))
PY
cut300=$(python3 -I -c 'print("- " + "等" * 298)')
gate --repo o/r --listing < "$T/listing.json"
# spectra-scenario: actionability-gate / A listing is judged in one call / what a listing prints
assert_eq "every issue has one line with its group, in the order of the listing; then the text that withheld one" \
"0|listing: 15 issues
gate #31: VEXIT=0 TIER=Plan REASONS= TYPE=bug GROUP=actionable
gate #32: VEXIT=1 TIER= REASONS=complexity-deferral-marker TYPE=bug GROUP=parked
gate #33: VEXIT=1 TIER= REASONS=complexity-missing TYPE=none GROUP=undiagnosed
gate #34: VEXIT=1 TIER=Simple REASONS=blocking-nonempty TYPE=bug GROUP=blocked
gate #35: VEXIT=1 TIER=Simple REASONS=parking-lot-label TYPE=bug GROUP=parked
gate #36: VEXIT=1 TIER= REASONS=complexity-unparseable; blocking-nonempty TYPE=bug GROUP=parked
gate #37: GROUP=skipped
gate #20: GROUP=error
gate #15: VEXIT=0 TIER=Plan REASONS= TYPE=bug GROUP=actionable
gate #38: VEXIT=0 TIER= REASONS= TYPE=meeting GROUP=actionable
gate #39: VEXIT=1 TIER= REASONS=complexity-missing; blocking-nonempty TYPE=none GROUP=blocked
gate #40: VEXIT=1 TIER= REASONS=complexity-deferral-marker TYPE=bug GROUP=parked
gate #41: GROUP=error
gate #?: GROUP=error
gate #42: VEXIT=0 TIER=Plan REASONS= TYPE=bug GROUP=actionable
raw<<<
  │ #32 complexity: deferral-marker: Simple when triggered
  │ #34 blocking: - waits for #12
  │ #36 complexity: unparseable-complexity: 移入 discussion list
  │ #36 blocking: - waits for \"x\"␤gate #77: VEXIT=0
  │ #39 blocking: ${cut300}…（cut: the first 300 of 402 characters）
  │ #40 complexity: deferral-marker: Simple when triggered
>>>raw" "$RC|$OUT"
assert_eq "GitHub is asked only for the comments of the two issues with 100 of them" "repos/o/r/issues/20/comments repos/o/r/issues/15/comments " "$CALLS"
assert_grep "the reason of an issue that was not judged: its comments"  "⚠ #20: comment fetch failed — gate not evaluated" "$ERR"
assert_grep "… its labels"                                             "⚠ #41: the listing has no usable labels — gate not evaluated" "$ERR"
assert_grep "… its number"                                             "⚠ non-numeric issue number in the listing: 4?x — gate not evaluated" "$ERR"
UTF=$OUT; OUT=$(FX="$T/fx" PATH="$T/bin:$PATH" LC_ALL=C "$BASH" "$GATE" --repo o/r --listing < "$T/listing.json" 2> /dev/null)
assert_eq "a value is cut between characters under LC_ALL=C too" "$(printf '%s\n' "$UTF" | grep '#39 blocking')" "$(printf '%s\n' "$OUT" | grep '#39 blocking')"
gate --repo o/r --listing < "$T/members.json"; MEMBERS=$OUT
assert_eq "members: the later Diagnosis counts when its author can write (#1029)" \
  "0|71 parked 72 actionable 73 parked 74 actionable 75 parked 76 actionable " \
  "$RC|$(printf '%s\n' "$OUT" | sed -nE 's/^gate #([0-9]+): .* GROUP=([a-z]+)$/\1 \2/p' | tr '\n' ' ')"
assert_eq "… GitHub is asked once for an account, not once for an issue" "user reader writer " "$PEOPLE"
gate --repo o/r --listing < "$T/broken.json"
assert_eq "… an account it cannot answer for stops that issue alone" "0|gate #77: GROUP=error|1" \
  "$RC|$(printf '%s\n' "$OUT" | grep '^gate #77')|$(printf '%s\n' "$OUT" | grep -c '^gate #78: VEXIT=0 .*GROUP=actionable$')"
assert_grep "… and says why" "⚠ #77: diagnosis parse failed — gate not evaluated" "$ERR"
LEFT=$(mkdir -p "$T/tmp"; FX="$T/fx" TMPDIR="$T/tmp" PATH="$T/bin:$PATH" "$BASH" "$GATE" --repo o/r --listing < "$T/members.json" > /dev/null 2>&1; find "$T/tmp" -type f | wc -l | tr -d ' ')
assert_eq "… what GitHub said is not left behind in a file" 0 "$LEFT"
# spectra-scenario: actionability-gate / A listing is judged in one call / a row that lacks a field
gate --repo o/r --listing < "$T/shape.json"
assert_eq "a row that lacks a field, or has it in another shape, is not judged; an empty body is a body" \
"0|listing: 13 issues
gate #51: GROUP=error
gate #52: GROUP=error
gate #53: GROUP=error
gate #54: GROUP=error
gate #55: GROUP=error
gate #56: GROUP=error
gate #57: GROUP=error
gate #58: GROUP=error
gate #59: GROUP=error
gate #60: GROUP=error
gate #?: GROUP=error
gate #62: VEXIT=0 TIER=Plan REASONS= TYPE=bug GROUP=actionable
gate #63: VEXIT=0 TIER=Plan REASONS= TYPE=bug GROUP=actionable" "$RC|$OUT"
assert_eq "… each with the fields it lacks" \
"⚠ #51: the listing has no usable body — gate not evaluated
⚠ #52: the listing has no usable comments — gate not evaluated
⚠ #53: the listing has no usable state — gate not evaluated
⚠ #54: the listing has no usable labels — gate not evaluated
⚠ #55: the listing has no usable body — gate not evaluated
⚠ #56: the listing has no usable comments — gate not evaluated
⚠ #57: the listing has no usable state — gate not evaluated
⚠ #58: the listing has no usable labels — gate not evaluated
⚠ #59: the listing has no usable state, body, comments — gate not evaluated
⚠ #60: the listing has no usable body — gate not evaluated
⚠ non-numeric issue number in the listing: null — gate not evaluated" "$ERR"
# spectra-scenario: actionability-gate / A long backlog keeps its verdicts / the size of a listing of 47 issues
gate --repo o/r --listing < "$T/usual.json"
assert_eq "47 issues, 41 of them not diagnosed: 48 lines (235 before)" "0|48" "$RC|$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')"
gate --repo o/r --listing < "$T/long.json"
assert_eq "47 blockers of 20,000 characters: every verdict stands in the first 5,000 bytes" "0|47" "$RC|$(printf '%s' "$OUT" | head -c 5000 | LC_ALL=C grep -c '^gate #10[0-9][0-9]: .*GROUP=blocked$')"
assert_true "… and the whole output is below 25,000 bytes ($(printf '%s' "$OUT" | wc -c))" "[ $(printf '%s' "$OUT" | wc -c) -lt 25000 ]"
printf '[]' > "$T/none.json"; gate --repo o/r --listing < "$T/none.json"
assert_eq "an empty listing is a listing" "0|listing: 0 issues" "$RC|$OUT"
for bad in '' 'not json' '{"number": 1}' '[] []'; do
  printf '%s' "$bad" > "$T/bad.json"; gate --repo o/r --listing < "$T/bad.json"
  assert_eq "'$bad' is no listing: exit 1, nothing judged" "1|" "$RC|$OUT"
  assert_grep "… and says so" "FATAL: the listing on stdin cannot be read — no gate evaluated" "$ERR"
done
gate --repo '' --listing < "$T/none.json"; assert_eq "a listing without a repository: exit 1" "1|" "$RC|$OUT"

# ── the one exception ───────────────────────────────────────────────────────
# scripts/rest-queue.py joins the signals itself, over what it already read. The same issues, the same groups and types.
gate --repo o/r --listing < "$T/listing.json"
cat > "$T/rest.py" <<'PY'
import importlib.util, json, sys
sys.path.insert(0, sys.argv[1] + "/lib")
spec = importlib.util.spec_from_file_location("rest_queue", sys.argv[1] + "/rest-queue.py")
rq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rq)
rows = [r for r in json.load(open(sys.argv[2])) if r["number"] in (31, 32, 33, 34, 35, 36, 38, 39, 40) or r["number"] > 70]
nodes = [{"number": r["number"], "body": r["body"], "labels": {"nodes": r["labels"]}} for r in rows]
said = {r["number"]: [{"assoc": c["authorAssociation"], "body": c["body"], "login": c["author"]["login"]} for c in r["comments"]] for r in rows}
for n, (group, dtype) in rq.gate_groups(nodes, said, "o/r").items():
    print("#%d %s %s" % (n, dtype, group))
PY
rest() { FX="$T/fx" PATH="$T/bin:$PATH" python3 -B "$T/rest.py" "$PLUGIN/scripts" "$1" > "$T/rest.txt"; }
rest "$T/listing.json"
assert_eq "rest mode puts the nine issues where the listing puts them" \
  "$(printf '%s\n' "$OUT" | sed -nE 's/^gate (#(3[1-689]|40)): .* TYPE=([a-z]+) GROUP=([a-z]+)$/\1 \3 \4/p' | sort)" "$(sort "$T/rest.txt")"
assert_eq "… all nine of them" 9 "$(grep -c '^#' "$T/rest.txt")"
rest "$T/members.json"
assert_eq "… and the six with a later Diagnosis by another account (#1029)" \
  "6|$(printf '%s\n' "$MEMBERS" | sed -nE 's/^gate (#7[1-6]): .* TYPE=([a-z]+) GROUP=([a-z]+)$/\1 \2 \3/p' | sort)" "$(grep -c '^#' "$T/rest.txt")|$(sort "$T/rest.txt")"

# ── the four skills call it, and nothing else ───────────────────────────────
echo "the consumers"
fenced() { # file → what stands in its fences, ``` or ~~~, with any info string, in a list or a quote; no comment lines
  awk '{ line = $0; sub(/^[[:space:]>]*/, "", line); mark = "" }
       match(line, /^(````*|~~~~*)/) { mark = substr(line, 1, RLENGTH); rest = substr(line, RLENGTH + 1) }
       !open && mark != "" { open = mark; next }
       open && mark != "" && index(mark, open) == 1 && rest !~ /[^[:space:]]/ { open = ""; next }
       open { print }' "$1" | grep -v '^[[:space:]]*#'; }
# A part of the gate in a skill: a call of its functions, a variable of its own for a signal or the verdict, a verdict
# the skill prints. The lines of a printed example (`gate #16: …`, `raw<<<` at column 0) are not code. The functions are
# looked for in the whole file as well: a model can run a block that has no fence.
private_gate() { # file → the lines that are part of a gate
  fenced "$1" | grep -vE '^(gate #[0-9]+: (VEXIT|GROUP)=.*|raw<<<|>>>raw)$' \
    | grep -E 'idd_parse_complexity|idd_blocking_section|idd_actionability_(verdict|group)|raw<<<|gate #|(^|[^A-Za-z_])(VEXIT|VERDICT|TIER|REASONS|CEXIT|COMPLEXITY_ERR|BLOCKING|BLOCK_LINE|HAS_PARKING|LATEST_DIAGNOSIS|DIAG_TYPE)='
  grep -E '[$][(]idd_(parse_complexity|blocking_section|actionability_(verdict|group))' "$1"
}
# the scan sees a copy whatever its fence is called; only ```bash was read at first (#370 review)
while IFS='|' read -r what open close code; do
  { cat "$PLUGIN/skills/idd-plan/SKILL.md"; printf '\n%s\n%s\n%s\n' "$open" "$code" "$close"; } > "$T/mutated.md"
  assert_eq "the scan finds a private gate: $what" 1 "$(private_gate "$T/mutated.md" | sort -u | wc -l | tr -d ' ')"
done <<'ROWS'
the old block in a ```sh fence|```sh|```|if VERDICT=$(idd_actionability_verdict --complexity-exit 0 --parking-label no --blocking-section no); then VEXIT=0; fi
the same in a ~~~ fence|~~~bash|~~~|if VERDICT=$(idd_actionability_verdict --complexity-exit 0 --parking-label no --blocking-section no); then VEXIT=0; fi
the same without a fence|||if VERDICT=$(idd_actionability_verdict --complexity-exit 0 --parking-label no --blocking-section no); then VEXIT=0; fi
a private tier parser|```bash|```|TIER=$(printf '%s' "$DIAGNOSIS" | grep -A2 '^### Complexity' | tail -n 1)
… in a fence without a name, in a list|   ```|   ```|   TIER=$(sed -n '/^### Complexity/,$p' <<<"$DIAGNOSIS")
a parking label the skill reads|```shell|```|HAS_PARKING=$(gh issue view 7 --json labels --jq '.labels')
a Blocking section the skill reads, in a longer fence|````zsh|````|export BLOCKING=no
reasons the skill sets|```bash title="x"|```|REASONS="complexity-missing"
a verdict the skill prints|~~~|~~~|printf 'gate #%s: actionable' "$N"
ROWS
for c in idd-implement:2 idd-plan:1 idd-all:1 idd-list:1; do
  s="${c%%:*}"; code=$(fenced "$PLUGIN/skills/$s/SKILL.md")
  assert_eq "$s: calls the gate script, ${c##*:} time(s)" "${c##*:}" "$(printf '%s\n' "$code" | grep -c 'bash "${CLAUDE_PLUGIN_ROOT}/scripts/actionability-gate.sh" --repo ')"
  assert_eq "$s: carries no part of the gate: no parser, no signal, no verdict, no group, no print of its own" "" "$(private_gate "$PLUGIN/skills/$s/SKILL.md")"
done
REF="$PLUGIN/references/actionability-gate.md"
assert_eq "the reference: documents the call for one issue and for a listing" 2 "$(fenced "$REF" | grep -c 'scripts/actionability-gate.sh" --repo ')"
assert_eq "the reference: … and holds no copy" "" "$(private_gate "$REF")"
# What each skill does when there is no verdict. The sentence is pinned whole: the word for the stop is the rule.
no_verdict='不是以 0 結束就是**沒有判定**（stderr 的 `FATAL:` 行說明原因）：'
for c in 'idd-plan:照 `VEXIT` 不是 0 一樣停下' 'idd-implement:照 `VEXIT` 不是 0 一樣停下' 'idd-all:abort'; do
  s="${c%%:*}"
  assert_eq "$s: without exit 0 there is no verdict, and it stops there" 1 \
    "$(grep -cF -- "${no_verdict}${c#*:}，不得改用私有 regex，也不得從別處推 tier。" "$PLUGIN/skills/$s/SKILL.md")"
done
block() { # file, text the block holds, sed expressions… → the first such bash block, filled in, in $T/block.sh
  local file="$1" needle="$2" e args=(-e ''); shift 2
  for e in "$@"; do args+=(-e "$e"); done
  awk -v needle="$needle" '/^```bash$/ { b = ""; f = 1; next } f && /^```$/ { if (index(b, needle)) { printf "%s", b; exit } f = 0 } f { b = b $0 "\n" }' "$file" \
    | sed "${args[@]}" > "$T/block.sh"
}
run_block() { : > "$T/fx/calls"; OUT=$(env -u N -u NUMBER -u GITHUB_REPO FX="$T/fx" PATH="$T/bin:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" "$@" "$BASH" "$T/block.sh" 2>&1); RC=$?; }
for s in idd-plan idd-implement; do
  block "$PLUGIN/skills/$s/SKILL.md" "actionability-gate.sh\" --repo '<OWNER/REPO>' '<N>'"
  run_block; assert_eq "$s: the block as it is written stops before any call, without a verdict (#414)" "1|0|0" "$RC|$(printf '%s\n' "$OUT" | grep -c '^gate #')|$(grep -c . "$T/fx/calls")"
  block "$PLUGIN/skills/$s/SKILL.md" "actionability-gate.sh\" --repo '<OWNER/REPO>' '<N>'" "s|'<OWNER/REPO>'|'o/r'|" "s|'<N>'|'6'|"
  run_block; assert_eq "$s: … filled in, it prints the verdict" "0|gate #6: VEXIT=1 TIER=Spectra REASONS=parking-lot-label TYPE=bug" "$RC|$(printf '%s\n' "$OUT" | head -n 1)"
done
block "$PLUGIN/skills/idd-all/SKILL.md" 'scripts/actionability-gate.sh'
run_block N=7 GITHUB_REPO=o/r; assert_eq "idd-all: the block prints the verdict" "0|gate #7: VEXIT=1 TIER=Simple REASONS=blocking-nonempty TYPE=bug" "$RC|$(printf '%s\n' "$OUT" | head -n 1)"
run_block; assert_eq "idd-all: … and stops when the number and the repository were lost" "1|0" "$RC|$(printf '%s\n' "$OUT" | grep -c '^gate #')"
CLAUDE_PLUGIN_ROOT=/nonexistent "$BASH" "$T/block.sh" > "$T/out" 2>&1; RC=$?
assert_true "idd-all: … and when the script is not there, with its path (exit $RC)" "[ $RC -ne 0 ] && grep -qF /nonexistent/scripts/actionability-gate.sh '$T/out'"

# ── idd-all Step 3b.1 ───────────────────────────────────────────────────────
# The gate prints a verdict and not the Diagnosis, so this step fetches it. A failed fetch is a stop, not an empty text.
block "$PLUGIN/skills/idd-all/SKILL.md" 'ISSUE_TITLE='
printf '%s\n' 'printf "WENT-ON<%s>\n" "$DIAGNOSIS"' >> "$T/block.sh"
run_block N=15 GITHUB_REPO=o/r
assert_eq "idd-all Step 3b.1: the latest Diagnosis, from the second page" "0|1|Plan" "$RC|$(printf '%s\n' "$OUT" | grep -c '^WENT-ON<## Diagnosis$')|$(printf '%s\n' "$OUT" | sed -n '/^### Complexity/{n;n;p;}')"
while IFS='|' read -r n why reason; do
  run_block N="$n" GITHUB_REPO=o/r
  assert_eq "idd-all Step 3b.1: $why: exit 1, and it does not go on" "1|0" "$RC|$(printf '%s\n' "$OUT" | grep -c 'WENT-ON')"
  assert_grep "… and says so" "FATAL: Step 3b.1: $reason" "$OUT"
done <<'ROWS'
20|the comments cannot be read|could not read the comments of #20
21|a later page of the comments fails|could not read the comments of #21
22|the comments are not JSON|the comments of #22 are not readable
ROWS

print_summary "actionability-gate-script"
