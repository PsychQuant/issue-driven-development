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
gate() { # arguments… → $OUT, $ERR, $RC, and in $CALLS what was asked of GitHub
  : > "$T/fx/calls"
  OUT=$(FX="$T/fx" PATH="$T/bin:$PATH" "$BASH" "$GATE" "$@" 2> "$T/err"); RC=$?
  ERR=$(cat "$T/err"); CALLS=$(grep -v '^user$' "$T/fx/calls" | tr '\n' ' ')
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
assert_grep "… the path is named" "FATAL: missing $T/bare/lib/actionability.sh" "$(cat "$T/err")"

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
json.dump(rows, open(t + "/listing.json", "w"))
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
assert_grep "… its labels"                                             "⚠ #41: label read failed — gate not evaluated" "$ERR"
assert_grep "… its number"                                             "⚠ non-numeric issue number in the listing: 4?x — gate not evaluated" "$ERR"
UTF=$OUT; OUT=$(FX="$T/fx" PATH="$T/bin:$PATH" LC_ALL=C "$BASH" "$GATE" --repo o/r --listing < "$T/listing.json" 2> /dev/null)
assert_eq "a value is cut between characters under LC_ALL=C too" "$(printf '%s\n' "$UTF" | grep '#39 blocking')" "$(printf '%s\n' "$OUT" | grep '#39 blocking')"
# spectra-scenario: actionability-gate / A long backlog keeps its verdicts / the size of a listing of 47 issues
gate --repo o/r --listing < "$T/usual.json"
assert_eq "47 issues, 41 of them not diagnosed: 48 lines (235 before)" "0|48" "$RC|$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')"
gate --repo o/r --listing < "$T/long.json"
assert_eq "47 blockers of 20,000 characters: every verdict stands in the first 5,000 bytes" "0|47" "$RC|$(printf '%s' "$OUT" | head -c 5000 | grep -c '^gate #10[0-9][0-9]: .*GROUP=blocked$')"
assert_true "… and the whole output is below 25,000 bytes ($(printf '%s' "$OUT" | wc -c))" "[ $(printf '%s' "$OUT" | wc -c) -lt 25000 ]"
printf '[]' > "$T/none.json"; gate --repo o/r --listing < "$T/none.json"
assert_eq "an empty listing is a listing" "0|listing: 0 issues" "$RC|$OUT"
for bad in '' 'not json' '{"number": 1}' '[] []'; do
  printf '%s' "$bad" > "$T/bad.json"; gate --repo o/r --listing < "$T/bad.json"
  assert_eq "'$bad' is no listing: exit 1, nothing judged" "1|" "$RC|$OUT"
  assert_grep "… and says so" "FATAL: the listing on stdin cannot be read — no gate evaluated" "$ERR"
done
gate --repo '' --listing < "$T/none.json"; assert_eq "a listing without a repository: exit 1" "1|" "$RC|$OUT"

# ── the four skills call it, and nothing else ───────────────────────────────
echo "the consumers"
fenced() { # file → its bash blocks, without comment lines
  awk '/^[[:space:]]*```bash/ { f = 1; next } f && /^[[:space:]]*```/ { f = 0 } f' "$1" | grep -v '^[[:space:]]*#'; }
for c in idd-implement:2 idd-plan:1 idd-all:1 idd-list:1; do
  s="${c%%:*}"; code=$(fenced "$PLUGIN/skills/$s/SKILL.md")
  assert_eq "$s: calls the gate script, ${c##*:} time(s)" "${c##*:}" "$(printf '%s\n' "$code" | grep -c 'bash "${CLAUDE_PLUGIN_ROOT}/scripts/actionability-gate.sh" --repo ')"
  refute_grep_re "$s: carries no part of the gate: no parser, no verdict, no group, no print of its own" \
    'idd_parse_complexity|idd_blocking_section|idd_actionability_(verdict|group)|raw<<<|(gate #|VEXIT=)' "$code"
done
REF="$PLUGIN/references/actionability-gate.md"
assert_eq "the reference: documents the call for one issue and for a listing" 2 "$(fenced "$REF" | grep -c 'scripts/actionability-gate.sh" --repo ')"
refute_grep_re "the reference: … and holds no copy" 'idd_parse_complexity|idd_actionability_verdict|printf .gate #' "$(fenced "$REF")"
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

print_summary "actionability-gate-script"
