#!/usr/bin/env bash
# Test: one definition of "this PR body references issue N" (#368).
#
# `idd-list` built its issue→PR index with a pattern of its own (`#` + digits anywhere), so a cross-repository
# reference and a prose mention both showed up as "this issue has a PR". The rule of
# references/pr-issue-matching.md now lives in scripts/lib/issuerefs.py; scripts/check-existing-work.sh and
# scripts/pr-ref-index.py both import it. This suite checks
#   1. the module, on a table of PR bodies;
#   2. that the index and the helper split the SAME fixtures the same way (declared = E1, mentioned = E2),
#      so the two cannot drift;
#   3. that neither the skill nor the index script carries a `#N` pattern of its own.
#
# `gh` is a stub that answers `gh api` paths from files and refuses porcelain (#416).
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "$HERE/../../.." && pwd)"
LIB="$PLUGIN_ROOT/scripts/lib"
MODULE="$LIB/issuerefs.py"
INDEX="$PLUGIN_ROOT/scripts/pr-ref-index.py"
HELPER="$PLUGIN_ROOT/scripts/check-existing-work.sh"
SKILL="$PLUGIN_ROOT/skills/idd-list/SKILL.md"
CONTRACT="$PLUGIN_ROOT/references/pr-issue-matching.md"
. "$LIB/assert-helpers.sh"

assert_file_exists "the shared module exists" "$MODULE"
[ -f "$MODULE" ] || { print_summary "issue-refs"; exit 1; }

T=$(mktemp -d "${TMPDIR:-/tmp}/issue-refs.XXXXXX")
trap 'rm -rf -- "$T"' EXIT
mkdir -p "$T/bin" "$T/fx"

# ── 1. the module ───────────────────────────────────────────────────────────
py() { python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import issuerefs
print(eval(sys.argv[2], {"r": issuerefs}))' "$LIB" "$1" 2>&1; }

assert_eq "cross-repo form repo#7 is no reference"          '([], [])' "$(py 'r.numbers("Fixes codex-pro#7 upstream")')"
assert_eq "owner/repo#12 is no reference"                   '([], [])' "$(py 'r.numbers("see PsychQuant/foo#12")')"
assert_eq "word#3 is no reference"                          '([], [])' "$(py 'r.numbers("version#3 notes")')"
assert_eq "a URL fragment is no reference"                  '([], [])' "$(py 'r.numbers("https://x/issues/5#issuecomment-123 and page.html#12")')"
assert_eq "#123 is not #12"                                 '([123], [123])' "$(py 'r.numbers("Refs #123")')"
assert_eq "a declaring line declares every number on it"    '([42, 7], [42, 7])' "$(py 'r.numbers("Refs #42 and #7")')"
assert_eq "a prose mention is mentioned, not declared"      '([42], [42, 43, 44])' "$(py 'r.numbers("Refs #42\n\nFollow-ups recorded, not changed: #43, #44")')"
assert_eq "the four keywords, any case, optional colon, indented" '([51, 52, 53, 54], [51, 52, 53, 54])' \
  "$(py 'r.numbers("refs #51\nCLOSES #52\nFixes: #53\n  Resolves #54")')"
assert_eq "a list item is not a declaration"                '([], [61])' "$(py 'r.numbers("- Closes #61")')"
assert_eq "a sentence is not a declaration"                 '([], [62])' "$(py 'r.numbers("this PR fixes #62")')"
assert_eq "a declaration in a backtick fence is a mention"  '([], [47])' "$(py 'r.numbers("example:\n```\nCloses #47\n```\n")')"
assert_eq "a declaration in a tilde fence is a mention"     '([45], [45, 46])' "$(py 'r.numbers("Refs #45\n~~~\nRefs #46\n~~~\n")')"
# a fence ends only at a line of the same character, at least as long (CommonMark): an example of Markdown in a longer
# fence, or a backtick line in a tilde fence, does not end it early
assert_eq "a shorter backtick line inside a four-backtick fence does not end it" '([1], [1, 42])' "$(py 'r.numbers("Refs #1\n````md\n```\nRefs #42\n```\n````\n")')"
assert_eq "… and declares() agrees" 'False' "$(py 'r.declares("Refs #1\n````md\n```\nRefs #42\n```\n````\n", 42)')"
assert_eq "a backtick line inside a tilde fence does not end it" '([], [43])' "$(py 'r.numbers("~~~\n```\nRefs #43\n~~~\n")')"
assert_eq "after the fence closes, a declaration counts again" '([44], [43, 44])' "$(py 'r.numbers("~~~~\nRefs #43\n~~~\n~~~~\nRefs #44\n")')"
assert_eq "a number is listed once, first appearance first" '([9, 3], [9, 3, 4])' "$(py 'r.numbers("Refs #9, #3, #9\nsee #4 and #3")')"
assert_eq "#0 and a zero-padded number are no reference"    '([], [])' "$(py 'r.numbers("Refs #0 and #007")')"
assert_eq "no body"                                         '([], [])' "$(py 'r.numbers(None)')"
assert_eq "declares(): the single-number form agrees"       '[True, False, False]' \
  "$(py '[r.declares("Refs #42\nsee #43", 42), r.declares("Refs #42\nsee #43", 43), r.declares("Refs #420", 42)]')"
assert_eq "precise(): the single-number form agrees"        '[True, True, False]' \
  "$(py '[bool(r.precise(n).search("Refs #42\nsee #43 and x#44")) for n in (42, 43, 44)]')"
assert_eq "a commit message declares only with Refs"        '[True, False]' \
  "$(py '[r.declares("subject\n\nRefs #5", 5, r.COMMIT_REFS), r.declares("subject\n\nCloses #5", 5, r.COMMIT_REFS)]')"
# A `#` followed by thousands of digits: int() refuses such a string on Python 3.11+ (the digit limit), which
# stopped the index on one PR body. No issue number is that long, so the token is skipped before it is converted.
assert_eq "a # followed by 5000 digits is no reference, and no crash" '([42], [42])' "$(py 'r.numbers("Refs #42 and #" + "7" * 5000)')"
assert_eq "… nor is one of ten digits; nine digits still are"          '([123456789], [123456789])' "$(py 'r.numbers("Refs #1234567890 #123456789")')"
python3 -I -c 'import json,sys
json.dump([{"number": 42, "state": "OPEN"}], open(sys.argv[1] + "/long-issues.json", "w"))
json.dump([{"number": 5, "title": "t", "body": "Refs #42\nsee #" + "9" * 5000, "isDraft": False, "mergeable": "MERGEABLE", "url": "u"}],
          open(sys.argv[1] + "/long-prs.json", "w"))' "$T"
python3 "$INDEX" --issues-file "$T/long-issues.json" --prs-file "$T/long-prs.json" --state open --repo test/repo > "$T/long.json" 2> "$T/long.err"
assert_eq "index: a PR body with such a token still gives an answer (exit 0)" 0 "$?"
assert_eq "index: … and the declared issue keeps its PR" '[5]' \
  "$(python3 -I -c 'import json,sys; print(json.dumps([p["number"] for p in json.load(open(sys.argv[1]))["issue_to_prs"]["42"]]))' "$T/long.json" 2>&1)"
# numbers() and the single-number forms are one rule: they agree on every body above, for every number near them
assert_eq "numbers() agrees with precise()/declares() on every fixture body" 'True' "$(py '
all(((n in r.numbers(b)[0]) == r.declares(b, n)) and ((n in r.numbers(b)[1]) == bool(r.precise(n).search(b)))
    for b in ("Fixes codex-pro#7 upstream", "see PsychQuant/foo#12", "version#3 notes", "Refs #123", "Refs #42 and #7",
              "Refs #42\n\nFollow-ups recorded, not changed: #43, #44", "refs #51\nCLOSES #52\nFixes: #53\n  Resolves #54",
              "- Closes #61", "example:\n```\nCloses #47\n```\n", "Refs #45\n~~~\nRefs #46\n~~~\n", "Refs #0 and #007",
              "Refs #1\n````md\n```\nRefs #42\n```\n````\n", "~~~\n```\nRefs #43\n~~~\n")
    for n in range(1, 130))')"

# ── 2. the index and the helper split one set of fixtures the same way ──────
python3 -I - "$T" <<'PY'
import json, os, sys
T = sys.argv[1]
ISSUE_T, NEWER, OLDER = "2026-10-01T00:00:00Z", "2026-10-05T10:00:00Z", "2026-09-01T00:00:00Z"
bodies = [
    (1, NEWER, "Fixes codex-pro#7 upstream"),
    (2, NEWER, "see PsychQuant/foo#12"),
    (3, NEWER, "version#3 notes"),
    (4, NEWER, "https://x/issues/5#issuecomment-123 and page.html#12"),
    (5, NEWER, "Refs #42\n\nFollow-ups recorded, not changed: #43, #44"),
    (6, NEWER, "Refs #45\n~~~\nRefs #46\n~~~\n"),
    (8, NEWER, "example:\n```\nCloses #47\n```\n"),
    (9, NEWER, "refs #51\nCLOSES #52\nFixes: #53\n  Resolves #54"),
    (10, NEWER, "Refs #123"),
    (11, OLDER, "Refs #60"),
    (13, NEWER, "- Closes #61"),
    (14, NEWER, "Refs #12345678"),   # an eight-digit issue: the helper accepts it, so the index has to (one rule)
]
issues = [3, 7, 12, 42, 43, 44, 45, 46, 47, 51, 52, 53, 54, 60, 61, 123, 12345678]
json.dump([{"number": n, "state": "OPEN", "createdAt": ISSUE_T} for n in issues], open(f"{T}/issues.json", "w"))
json.dump([{"number": n, "title": "t", "body": b, "isDraft": False, "mergeable": "MERGEABLE",
            "headRefName": f"codex/{n}", "createdAt": c, "url": f"https://x/pull/{n}"} for n, c, b in bodies],
          open(f"{T}/prs.json", "w"))
# the same PRs and issues in the REST shape the helper reads through gh-rest.sh
json.dump([{"number": n, "body": b, "html_url": f"https://x/pull/{n}", "created_at": c, "merged_at": None,
            "state": "open", "head": {"ref": f"codex/{n}", "sha": f"sha{n}"}} for n, c, b in bodies],
          open(f"{T}/fx/pulls_open.json", "w"))
for n in issues:
    json.dump({"number": n, "created_at": ISSUE_T, "state": "open"}, open(f"{T}/fx/issue_{n}.json", "w"))
open(f"{T}/numbers.txt", "w").write(" ".join(str(n) for n in issues))
PY
cat > "$T/bin/gh" <<'SHIM'
#!/usr/bin/env bash
echo "$*" >> "$FX/calls.log"
[ "$1" = "api" ] || { echo "unexpected porcelain gh $*" >&2; exit 1; }
path="$2"
case "$path" in
  repos/*/pulls\?*)
    case "$path" in *"&page=1") : ;; *) echo '[]'; exit 0 ;; esac
    case "$path" in
      *state=open*)   cat "$FX/pulls_open.json" ;;
      *state=closed*) echo '[]' ;;
      *) echo "unexpected pulls query $path" >&2; exit 1 ;;
    esac ;;
  repos/*/issues/*/events) echo '[]' ;;
  repos/*/issues/*) n="${path##*/}"
    [ -f "$FX/issue_$n.json" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
    cat "$FX/issue_$n.json" ;;
  *) echo "unexpected api $path" >&2; exit 1 ;;
esac
SHIM
chmod +x "$T/bin/gh"
export FX="$T/fx"

PATH="$T/bin:$PATH" python3 "$INDEX" --issues-file "$T/issues.json" --prs-file "$T/prs.json" --state open --repo test/repo \
  > "$T/index.json" 2> "$T/index.err"
assert_eq "index: exit 0" 0 "$?"
# shellcheck disable=SC2046
PATH="$T/bin:$PATH" bash "$HELPER" --skip-branches test/repo $(cat "$T/numbers.txt") > "$T/helper.json" 2> "$T/helper.err"
assert_eq "helper: exit 0" 0 "$?"

q() { python3 -I -c 'import json,sys
i = json.load(open(sys.argv[1] + "/index.json")); h = json.load(open(sys.argv[1] + "/helper.json"))
print(json.dumps(eval(sys.argv[2], {"i": i, "h": h}), sort_keys=True))' "$T" "$1" 2>&1; }

# spec-example: idd-existing-work-lookup / the index and the helper split the same PR bodies the same way
assert_eq "index: only a declared issue has a PR" '["123", "12345678", "42", "45", "51", "52", "53", "54"]' "$(q 'sorted(i["issue_to_prs"])')"
assert_eq "index: a mention is listed apart"      '{"43": [5], "44": [5], "46": [6], "47": [8], "61": [13]}' "$(q 'i["mentions"]')"
assert_eq "index: five mention-only refs in the view" '5' "$(q 'i["mention_only_in_view"]')"
assert_eq "index: a cluster needs two declared issues" '{"9": [51, 52, 53, 54]}' "$(q 'i["clusters"]')"
assert_eq "index: a PR that declares one issue and mentions two is a solo PR" 'null' "$(q 'i["issue_to_prs"]["42"][0]["cluster_members"]')"
assert_eq "index: cross-repo forms give no entry" '[false, false, false]' "$(q '[str(n) in i["issue_to_prs"] or str(n) in i["mentions"] for n in (3, 7, 12)]')"
assert_eq "index: a PR older than the issue is not its PR" '[false, [60]]' "$(q '["60" in i["issue_to_prs"], i["dropped"]["pr_older_than_issue"]]')"
assert_eq "index: no lookup was needed (every number is in the listing)" '0' "$(q 'i["lookups"]')"
assert_eq "parity: declared in the index = E1 of the helper, for every issue" 'true' "$(q '
all(sorted(p["number"] for p in i["issue_to_prs"].get(n, [])) == sorted(e["pr"] for e in v["evidence"] if e["kind"] == "E1")
    for n, v in h["issues"].items())')"
assert_eq "parity: mentioned in the index = E2 of the helper, for every issue" 'true' "$(q '
all(sorted(i["mentions"].get(n, [])) == sorted(e["pr"] for e in v["evidence"] if e["kind"] == "E2")
    for n, v in h["issues"].items())')"
assert_eq "parity: the helper saw all seventeen issues" '17' "$(q 'len(h["issues"])')"
assert_eq "parity: the helper found the same declared set" '["123", "12345678", "42", "45", "51", "52", "53", "54"]' \
  "$(q 'sorted(n for n, v in h["issues"].items() if any(e["kind"] == "E1" for e in v["evidence"]))')"

# ── a time the index cannot compare is said, not guessed ────────────────────
python3 -I - "$T" <<'PY'
import json, sys
T = sys.argv[1]
json.dump([{"number": 42, "state": "OPEN"}], open(f"{T}/untimed-issues.json", "w"))
json.dump([{"number": 5, "title": "t", "body": "Refs #42", "isDraft": False, "mergeable": "MERGEABLE", "url": "u",
            "createdAt": "2026-09-01T00:00:00Z"}], open(f"{T}/untimed-prs.json", "w"))
PY
PATH="$T/bin:$PATH" python3 "$INDEX" --issues-file "$T/untimed-issues.json" --prs-file "$T/untimed-prs.json" --state open --repo test/repo \
  > "$T/untimed.json" 2> "$T/untimed.err"
assert_eq "no creation time on one side: the PR is kept" '[5]' \
  "$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(json.dumps([p["number"] for p in d["issue_to_prs"]["42"]]))' "$T/untimed.json")"
assert_eq "no creation time on one side: the output counts the pair" '1' \
  "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["time_check_skipped"])' "$T/untimed.json")"
assert_output_grep "no creation time on one side: stderr says so" 'creation time' "$T/untimed.err"

# ── the helper fails loudly without the module ──────────────────────────────
# spectra-scenario: idd-existing-work-lookup / The module is missing
mkdir -p "$T/copy/lib"
cp "$HELPER" "$T/copy/check-existing-work.sh"
cp "$LIB/gh-rest.sh" "$LIB/gh_rest.py" "$T/copy/lib/" 2>/dev/null
PATH="$T/bin:$PATH" bash "$T/copy/check-existing-work.sh" --skip-branches test/repo 42 > "$T/nomod.out" 2> "$T/nomod.err"; RC=$?
assert_eq "helper without the module: exit 1" 1 "$RC"
assert_eq "helper without the module: nothing on stdout (callers read that as unknown)" "" "$(cat "$T/nomod.out")"
assert_output_grep "helper without the module: names the file" 'issuerefs.py' "$T/nomod.err"

# ── 3. no pattern of their own ──────────────────────────────────────────────
# spectra-scenario: idd-existing-work-lookup / The idd-list index sorts the PRs of a listing
refute_output_grep "index script: no PR_REF_RE"                 'PR_REF_RE' "$INDEX"
refute_output_grep "index script: no fence regex of its own"    'FENCE_RE' "$INDEX"
assert_output_grep "index script: imports the shared module"    'import issuerefs' "$INDEX"
assert_output_grep "helper: imports the shared module"          'issuerefs' "$HELPER"
assert_true "index script: no '#' + digit-class pattern" "! grep -nE '#\\(?\\\\d|#\\[0-9\\]' '$INDEX'"
assert_true "idd-list: no '#' + digit-class pattern"     "! grep -nE '#\\(?\\\\d|#\\[0-9\\]' '$SKILL'"
assert_true "helper: the pattern is not defined twice"   "! grep -nE 'def (precise|declares)\\(' '$HELPER'"
refute_output_grep "idd-list: no 'any #NNN mention' claim" '偵測任何 `#NNN` 提及' "$SKILL"
assert_output_grep "idd-list: Step 3.5 points at the contract" 'references/pr-issue-matching.md' "$SKILL"
assert_output_grep "idd-list: Step 2 fetches the issue's creation time" 'number,title,state,labels,createdAt,updatedAt,body,comments' "$SKILL"
assert_output_grep "idd-list: the footer counts mentions that are not shown" 'mention-only refs not shown' "$SKILL"
refute_output_grep "contract: idd-list is no longer listed as off-contract" '不符合本契約' "$CONTRACT"
assert_output_grep "contract: names the shared module"          'scripts/lib/issuerefs.py' "$CONTRACT"
assert_output_grep "contract: lists the idd-list index as a user of it" 'scripts/pr-ref-index.py' "$CONTRACT"

# spectra-scenario: idd-existing-work-lookup / A caller needs the matching rule / who imports the module
SPEC="$PLUGIN_ROOT/../../openspec/specs/idd-existing-work-lookup/spec.md"
CLOSED=$(grep -F 'exactly these programs and modules import the module directly' "$SPEC" | sed 's/.*exactly these programs//; s/None of them asks.*//' | grep -oE 'scripts/[a-z/-]+\.py' | LC_ALL=C sort -u | tr '\n' ' ')
FOUND=$(cd "$PLUGIN_ROOT" && grep -rlE '^ *(import|from) issuerefs\b' scripts --include='*.py' | grep -v '^scripts/tests/' | LC_ALL=C sort -u | tr '\n' ' ')
assert_eq "the closed list of the spec names every program that imports the module, and no other" "$FOUND" "$CLOSED"

print_summary "issue-refs"
