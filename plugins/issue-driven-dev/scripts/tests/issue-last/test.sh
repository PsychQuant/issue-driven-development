#!/usr/bin/env bash
# issue-last suite (#775) — scripts/issue-last.py is the mechanical half of `/idd-issue last`: which arguments select
# the mode, the marker of a discussion issue, the lookup that keeps a rerun from opening a second issue, and the
# check of the drafted text. What belongs to a topic is the model's judgement and is not tested here.
#
# gh is a stub: `gh api repos/<o>/<r>/issues/<n>` answers from $ISSUES/<n>.json, the list of issues from
# $ISSUES/list.json (through jq, as gh's --jq would), and every call is logged.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
IL="$PLUGIN/scripts/issue-last.py"
SKILL="$PLUGIN/skills/idd-issue/SKILL.md"
REF="$PLUGIN/references/issue-last.md"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/issue-last-XXXXXX") || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT
ISSUES="$TMP/issues"; mkdir -p "$ISSUES"

cat > "$TMP/stub-gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
[ "${1:-}" = api ] || exit 1
case "$2" in
  repos/*/issues\?*)
    [ -f "$ISSUES/list.fail" ] && { echo "gh: HTTP 502" >&2; exit 1; }
    jq=""; prev=""; for a in "$@"; do [ "$prev" = "--jq" ] && jq="$a"; prev="$a"; done
    jq -c "$jq" "$ISSUES/list.json"; exit 0 ;;
  repos/*/issues/*)
    n="${2##*/}"
    if [ -f "$ISSUES/$n.json" ]; then cat "$ISSUES/$n.json"; exit 0; fi
    echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
esac
exit 1
STUB
chmod +x "$TMP/stub-gh"
export IDD_CLOSE_STAGE_TEST=1 IDD_GH="$TMP/stub-gh" GH_LOG="$TMP/gh.log" ISSUES
: > "$GH_LOG"

il() { python3 "$IL" "$@" > "$TMP/out" 2> "$TMP/err"; RC=$?; }
jget() { # a.b.0.c → that value of the JSON in $TMP/out, compact
  python3 -c 'import json,sys
d=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."):
    d = d[int(k)] if isinstance(d, list) else d[k]
print(json.dumps(d, separators=(",",":")))' "$TMP/out" "$1"; }

echo "── args: which calls are the last mode ──"
# spec-example: idd-issue-last / argument forms
args_row() { # expected-rc expected-mode expected-sources name args...
  local rc="$1" mode="$2" src="$3" name="$4"; shift 4
  il args -- "$@"
  assert_eq "args: $name" "$rc|\"$mode\"|$src" "$RC|$(jget mode)|$(jget sources)"
}
args_row 0 last  "[]"          "the word alone"                              last
args_row 0 last  "[61,77,103]" "the word and three issues"                   last '#61' '#77' '#103'
args_row 0 last  "[61,77]"     "numbers without the hash, repeated, unsorted" last 77 61 '#77'
args_row 0 last  "[5]"         "with --target and its value"                 last '#5' --target o/r
args_row 0 last  "[5]"         "the flag before the word"                    --target=o/r last '#5'
args_row 0 last  "[12]"        "with an evidence mode, which Step 2.7 reads"  last '#12' --evidence sourced
args_row 0 last  "[]"          "… in one word with its value"                last --evidence=sourced
args_row 0 other "[]"          "a description"                               "the login page is slow"
args_row 0 other "[]"          "a description that starts with the word"     last login is slow
args_row 0 other "[]"          "the word in one quoted description"          "last login is slow"
args_row 0 other "[]"          "the word in capitals is a title"             Last
args_row 0 other "[]"          "no argument"
args_row 0 other "[]"          "a file"                                      notes/last.md
args_row 0 other "[]"          "the word is not the first positional"        '#5' last
args_row 1 refuse "[]"         "--open is not available"                     last --open
args_row 1 refuse "[]"         "--draft is not available"                    last --draft
args_row 1 refuse "[]"         "--bundle-mode cannot be combined"            last --bundle-mode ordered
args_row 1 refuse "[]"         "--parent cannot be combined"                 last --parent 5
args_row 1 refuse "[]"         "--multi-finding cannot be combined"          last --multi-finding
args_row 1 refuse "[]"         "--from-discussion cannot be combined"        last --from-discussion=https://example.test/d/1
args_row 1 refuse "[]"         "an unknown flag"                             last '#5' --opne
args_row 1 refuse "[]"         "--target without a value"                    last --target
args_row 1 refuse "[]"         "--evidence without a value"                  last --evidence
il args -- last --open
assert_grep "args: the refusal of --open says what to do" "name the issues" "$(jget reason)"
il args last
assert_exit "args: without the -- separator is a usage error" 2 "$RC"
assert_eq "args: reads nothing from GitHub" "" "$(cat "$GH_LOG")"

echo "── marker ──"
il marker --sources 103 61 77 61
assert_eq "marker: sorted, without repeats" '<!-- idd:last v=1 sources=61,77,103 -->' "$(cat "$TMP/out")"
il marker
assert_eq "marker: no issue named" '<!-- idd:last v=1 sources=conversation -->' "$(cat "$TMP/out")"
il marker --sources 6x
assert_exit "marker: not a number is a usage error" 2 "$RC"

echo "── sources ──"
src() { python3 -c 'import json,sys; n,t,s,pr=sys.argv[2:6]; d={"number":int(n),"title":t,"state":s,"html_url":"https://github.com/o/r/issues/"+n}
if pr=="pr": d["pull_request"]={}
json.dump(d, open(sys.argv[1]+"/"+n+".json","w"))' "$ISSUES" "$@"; }
src 61 "Recording management" open issue
src 77 "Official capabilities" closed issue
src 80 "A pull request" open pr
il sources --repo o/r '#61' 77 404 80
assert_exit "sources: some read: exit 0" 0 "$RC"
assert_eq "sources: the ones read, in order" "[61,77,80]" "$(jget read | python3 -c 'import json,sys; print(json.dumps([r["number"] for r in json.load(sys.stdin)], separators=(",",":")))')"
assert_eq "sources: the state is kept" '"closed"' "$(jget read.1.state)"
assert_eq "sources: a pull request is marked" "true" "$(jget read.2.pull_request)"
assert_eq "sources: the one that could not be read is a gap, not dropped" "404" "$(jget unreadable.0.number)"
il sources --repo o/r 404 405
assert_exit "sources: none read: exit 1" 1 "$RC"
assert_output_grep "sources: none read: says no issue is created" "no issue is created" "$TMP/err"
il sources --repo o/r
assert_exit "sources: no issue: exit 2" 2 "$RC"
il sources --repo "o r" 5
assert_exit "sources: a repository that is not owner/name: exit 2" 2 "$RC"

echo "── find: a rerun does not open a second issue ──"
# spec-example: idd-issue-last / which issue is the match
M_A='<!-- idd:last v=1 sources=61,77,103 -->'
M_C='<!-- idd:last v=1 sources=conversation -->'
python3 - "$ISSUES/list.json" "$M_A" "$M_C" <<'PY'
import json, sys
path, a, c = sys.argv[1:4]
def issue(n, state, assoc, body, pr=False):
    d = {"number": n, "title": f"title {n}", "state": state, "html_url": f"https://github.com/o/r/issues/{n}",
         "body": body, "author_association": assoc}
    if pr:
        d["pull_request"] = {}
    return d
json.dump([
    issue(200, "open", "OWNER", "## Problem\nq\n\n" + a + "\n"),
    issue(201, "open", "NONE", "## Problem\nq\n\n" + a + "\n"),                      # an account that cannot write
    issue(202, "closed", "MEMBER", a + "\n"),                                        # closed: never the match
    issue(203, "open", "COLLABORATOR", "text\n" + c + "\n"),                         # a conversation discussion
    issue(204, "open", "OWNER", "```\n" + a + "\n```\n"),                            # the marker only inside code
    issue(205, "open", "OWNER", "<!-- idd:last v=1 sources=61,77 -->\n"),            # a subset of the sources
    issue(206, "open", "OWNER", "no marker"),
    issue(207, "open", "OWNER", a + "\n", pr=True),                                  # a pull request
    issue(208, "open", "OWNER", "prefix " + a + "\n"),                               # not a line of its own
    issue(209, "open", "OWNER", a + "\n"),                                           # a second issue with the same sources
    issue(210, "open", "OWNER", "an example:\n\n    " + a + "\n"),                    # the marker only in indented code
], open(path, "w"))
PY
il find --repo o/r --sources 103 '#61' 77
assert_exit "find: exit 0" 0 "$RC"
assert_eq "find: the open issue with exactly these sources, the lowest number" "200" "$(jget match.number)"
assert_eq "find: candidates are the open discussion issues by accounts that can write" "[200,203,205,209]" "$(jget candidates | python3 -c 'import json,sys; print(json.dumps([r["number"] for r in json.load(sys.stdin)], separators=(",",":")))')"
assert_eq "find: a closed issue with the same sources is listed apart" "[202]" "$(jget closed | python3 -c 'import json,sys; print(json.dumps([r["number"] for r in json.load(sys.stdin)], separators=(",",":")))')"
il find --repo o/r --sources 61 77
assert_eq "find: a subset is its own key" "205" "$(jget match.number)"
il find --repo o/r --sources 61
assert_eq "find: no issue with these sources: no match" "null" "$(jget match)"
il find --repo o/r
assert_eq "find: without sources the match is never decided here" "null" "$(jget match)"
assert_eq "find: and the candidates are listed for the model" "4" "$(jget candidates | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))')"
assert_eq "find: a candidate carries its sources" "[]" "$(jget candidates.1.sources)"
refute_output_grep "find: the search endpoint is not used" "search" "$GH_LOG"
refute_output_grep "find: gh issue list is not used" "issue list" "$GH_LOG"
: > "$ISSUES/list.fail"
il find --repo o/r --sources 61 77 103
assert_exit "find: the list cannot be read: exit 3" 3 "$RC"
assert_eq "find: and prints no answer" "" "$(cat "$TMP/out")"
assert_output_grep "find: and says nothing is created" "none is created" "$TMP/err"
rm -f "$ISSUES/list.fail"
il find --repo o/r --sources
assert_exit "find: --sources without a number: exit 2" 2 "$RC"

echo "── check: the drafted text ──"
good() { # sources-marker → a body that passes
  cat <<EOF
## Problem

Which write operations should move to the official tools first?

## Type

meeting

## Coverage

- Two stretches of this session on the official tools; the stretch about release notes in between is left out.
- #103 could not be read.

## Topics

### Authorisation

- **Verified** The official tool lists three write operations (#61).
- **AI suggestion** Move uploads first.
- **Decided** Keep the current path for deletes.
- **Open** Whether account authorisation covers renames (#77).

## Open decisions

1. Which operations move first?

$1
EOF
}
chk() { python3 "$IL" check "$@" > "$TMP/out" 2> "$TMP/err"; RC=$?; }
B="$TMP/body.md"
# spec-example: idd-issue-last / the drafted text
good "$M_A" > "$B";                                          chk --kind issue --body-file "$B" --sources 61 77 103 --unreadable 103
assert_exit "check: a complete body passes" 0 "$RC"
assert_eq "check: and says nothing" "" "$(cat "$TMP/err")"
good "$M_C" | sed 's/ (#61)//; s/ (#77)//; /#103/d' > "$B"; chk --kind issue --body-file "$B"
assert_exit "check: a conversation body without sources passes" 0 "$RC"
bad() { # name needle-in-stderr sed-script [check args...]
  local name="$1" needle="$2" script="$3"; shift 3
  good "$M_A" | sed "$script" > "$B"; chk --kind issue --body-file "$B" --sources 61 77 103 --unreadable 103 "$@"
  assert_exit "check: $name: exit 1" 1 "$RC"
  assert_output_grep "check: $name: says why" "$needle" "$TMP/err"
}
bad "no marker"                         "marker line is missing"          '/idd:last/d'
bad "a marker for other sources"        "does not name the sources"       's/sources=61,77,103/sources=61,77/'
bad "no Coverage section"               '`## Coverage` is missing'        's/^## Coverage$/## Notes/'
bad "an empty Coverage section"         '`## Coverage` is empty'          '/^- Two stretches/d; /^- #103 could/d'
bad "the gap is not named"              "does not say that #103"          '/^- #103 could/d'
bad "nothing to decide"                 "no issue is created"             '/^1\. Which operations/d'
bad "the type is not meeting"           "must be"                         's/^meeting$/feature/'
bad "a topic without a labelled line"   "has no statement labelled"       's/\*\*Verified\*\*/Verified/; s/\*\*AI suggestion\*\*/AI/; s/\*\*Decided\*\*/Decided/; s/\*\*Open\*\*/Open/'
bad "no topic heading"                  "has no"                          's/^### Authorisation$/Authorisation/'
bad "a source that is never referred to" "#61 is not referred to"         's/ (#61)//'
bad "sections out of order"             "not in the order"                's/^## Coverage$/## XX/; s/^## Topics$/## Coverage/; s/^## XX$/## Topics/'
# a topic counts as labelled only by a statement that starts with a label, and two topics of one name are two topics
printf '%s\n' '## Coverage' '' '- This stretch.' '' '## Topics' '' '### Authorisation' '' 'The labels are **Verified** and the rest.' > "$B"
chk --kind comment --body-file "$B"
assert_exit "check: a label named in the middle of a sentence labels nothing: exit 1" 1 "$RC"
printf '%s\n' '## Coverage' '' '- This stretch.' '' '## Topics' '' '### Same' '' 'no label here' '' '### Same' '' '- **Open** x' > "$B"
chk --kind comment --body-file "$B"
assert_exit "check: two topics of one name, only the second labelled: exit 1" 1 "$RC"
printf '%s\n' '```' "$(good "$M_A")" '```' > "$B"; chk --kind issue --body-file "$B" --sources 61 77 103
assert_exit "check: a body that is all inside a code block does not pass" 1 "$RC"
chk --kind issue --body-file "$TMP/absent.md"
assert_exit "check: a body file that is not there: exit 1" 1 "$RC"
# a follow-up comment: Coverage and Topics, no marker, no Problem
printf '%s\n' '## Coverage' '' '- One more stretch of this session.' '' '## Topics' '' '### Authorisation' '' '- **Verified** Renames are covered (#77).' > "$B"
chk --kind comment --body-file "$B" --sources 77
assert_exit "check: a follow-up comment passes without a marker" 0 "$RC"
printf '%s\n' '## Topics' '' '### Authorisation' '' '- **Open** x' > "$B"
chk --kind comment --body-file "$B"
assert_exit "check: a comment without Coverage: exit 1" 1 "$RC"
chk --kind draft --body-file "$B"
assert_exit "check: a kind outside the two: exit 2" 2 "$RC"

echo "── an issue that cannot be read is a gap the issue must name ──"
# spectra-scenario: idd-issue-last / one of the issues named cannot be read
il sources --repo o/r 61 77 404
GAP=$(jget unreadable.0.number)
assert_eq "gap: sources still exits 0 and lists #404 as unreadable" "0|404" "$RC|$GAP"
good "$M_A" | sed 's/sources=61,77,103/sources=61,77/; /#103/d' > "$B"; chk --kind issue --body-file "$B" --sources 61 77 --unreadable "$GAP"
assert_exit "gap: a draft whose Coverage does not name #404 is refused" 1 "$RC"
good "$M_A" | sed 's/sources=61,77,103/sources=61,77/; s/^- #103 could not be read\.$/- #404 could not be read./' > "$B"; chk --kind issue --body-file "$B" --sources 61 77 --unreadable "$GAP"
assert_exit "gap: the draft that names it passes" 0 "$RC"

echo "── the skill and its reference ──"
assert_output_grep "idd-issue hands its arguments to the helper" 'scripts/issue-last.py" args --' "$SKILL"
assert_output_grep "idd-issue points at the reference" "references/issue-last.md" "$SKILL"
require "the reference exists" test -s "$REF"
for sub in args marker sources find check; do
  assert_output_grep "the reference uses the $sub command" "issue-last.py\" $sub" "$REF"
done
for section in '## Problem' '## Type' '## Coverage' '## Topics' '## Open decisions'; do
  assert_output_grep "the reference names the section $section" "$section" "$REF"
done
for label in '**Verified**' '**AI suggestion**' '**Decided**' '**Open**'; do
  assert_output_grep "the reference names the label $label" "$label" "$REF"
done
assert_output_grep "the reference sends the follow-up through idd-comment" "idd-comment" "$REF"
# spectra-scenario: idd-issue-last / the duplicate is in the target repository
# the follow-up goes to the repository the duplicate was found in: with --target nothing is written back, and a bare
# number would let idd-comment take the repository of the current directory, where another issue has the number
assert_output_grep "the follow-up names the repository the duplicate was found in" '/idd-comment #<那一張> --repo "$GITHUB_REPO"' "$REF"
assert_output_grep "the reference creates through gh-egress.sh" "gh-egress.sh" "$REF"
refute_grep_re "the reference does not search by repository name (gh issue list --search, gh search)" 'gh (issue|pr) list[^`]*--search|gh search ' "$(cat "$REF")"
# the reference and the helper name the same sections and labels
SAME=$(python3 - "$IL" "$REF" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("il", sys.argv[1]); il = importlib.util.module_from_spec(spec); spec.loader.exec_module(il)
ref = open(sys.argv[2], encoding="utf-8").read()
missing = [x for x in il.ISSUE_SECTIONS + il.LABELS + il.VALUED + (il.marker_line([61, 77]), il.marker_line([])) if x not in ref]
print("same" if not missing else "missing: " + ", ".join(missing))
PY
)
assert_eq "the reference names every section, label, flag and marker shape the helper checks" "same" "$SAME"

print_summary
