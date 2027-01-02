#!/usr/bin/env bash
# Test: where the issue type is read from (#385).
#
# Two readers had no stated source:
#   - idd-close branched on `type=meeting` in four places and read no type anywhere. The only issue
#     read it prescribed was the body, which the issue author can edit after a maintainer's diagnosis.
#   - idd-diagnose Step 1 called its label/body rule mechanical, but never said which labels are type
#     labels (GitHub's defaults are `enhancement` and `documentation`, not `feature` and `docs`), what
#     a body value outside the five types means, or what may be written under `### Type`.
#
# Part 1 runs scripts/issue-labels.py type-signals against a stub `gh` that serves issue JSON.
# Part 2 cuts the Step 1 signal block out of idd-diagnose and runs it as written.
# Part 3 cuts the type-read block out of idd-close and runs it as written; the stub applies the
#        block's own jq filter to raw comment lists, so the author filter is exercised, not assumed.
# Part 4 checks the wording at the places that branch on the type.
#
# The extracted blocks get NUMBER, GITHUB_REPO and CLAUDE_PLUGIN_ROOT and nothing else: every other
# variable must be assigned by the block itself. They run under bash and, when present, `zsh -f`.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
HELPER="$PLUGIN/scripts/issue-labels.py"
DIAGNOSE="$PLUGIN/skills/idd-diagnose/SKILL.md"
CLOSE="$PLUGIN/skills/idd-close/SKILL.md"
REF="$PLUGIN/references/actionability-gate.md"
. "$PLUGIN/scripts/lib/assert-helpers.sh"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/type-source-XXXXXX") || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# --- stub gh -----------------------------------------------------------------------------------
# `gh api repos/o/r/issues/<n>`           → $FX/issue-<n>.json   (no file: HTTP 404)
# `gh api repos/o/r/issues/<n>/comments`  → $FX/comments-<n>.json (no file: HTTP 502)
# `gh api repos/o/r/collaborators/<login>/permission` → `reader` can only read, for `broken` GitHub fails, anyone else can write
# `gh api user`                           → somebody else
# A `--jq F` argument is applied with the real jq, as gh does.
mkdir -p "$TMP/bin" "$TMP/fx"
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
[ "${1:-}" = api ] || { echo "unexpected gh $*" >&2; exit 1; }
path="${2:-}"; shift 2
filter=""
while [ $# -gt 0 ]; do
  case "$1" in --jq) filter="${2:-}"; shift 2 ;; --hostname) shift 2 ;; *) shift ;; esac
done
case "$path" in
  user) echo runner; exit 0 ;;
  repos/o/r/collaborators/broken/permission) echo "gh: HTTP 502" >&2; exit 1 ;;
  repos/o/r/collaborators/reader/permission) echo '{"permission": "read"}'; exit 0 ;;
  repos/o/r/collaborators/*/permission) echo '{"permission": "write"}'; exit 0 ;;
  repos/o/r/issues/*/comments*) n="${path#repos/o/r/issues/}"; file="$FX/comments-${n%%/*}.json"; miss="gh: HTTP 502: Bad Gateway" ;;
  repos/o/r/issues/*)           file="$FX/issue-${path#repos/o/r/issues/}.json"; miss="gh: Not Found (HTTP 404)" ;;
  *) echo "unexpected api $path" >&2; exit 1 ;;
esac
[ -f "$file" ] || { echo "$miss" >&2; exit 1; }
if [ -n "$filter" ]; then jq "$filter" "$file"; else cat "$file"; fi
STUB
chmod +x "$TMP/bin/gh"
export GH_LOG="$TMP/gh.log" FX="$TMP/fx"

# issue N LABELS BODY — LABELS is a comma list; BODY may hold \n and \xNN escapes (UTF-8 bytes)
issue() {
  python3 -I -c '
import json, sys
labels = [{"name": n} for n in sys.argv[2].split(",") if n]
body = sys.argv[3].encode().decode("unicode_escape").encode("latin-1").decode("utf-8")
json.dump({"number": int(sys.argv[1]), "labels": labels, "body": body}, open(sys.argv[4], "w"))
' "$1" "$2" "$3" "$FX/issue-$1.json"
}
# comments N  (ASSOC[:LOGIN] TYPE)…  — one `## Diagnosis` comment per pair, oldest first. TYPE `-` = not a Diagnosis.
comments() {
  local n="$1"; shift
  python3 -I -c '
import json, sys
out, args = [], sys.argv[2:]
for i in range(0, len(args), 2):
    (assoc, _, login), typ = args[i].partition(":"), args[i + 1]
    body = "just a remark" if typ == "-" else "## Diagnosis\n\n### Type\n" + typ + "\n\n### Complexity\nSimple\n"
    out.append({"id": i + 1, "author_association": assoc, "user": {"login": login or assoc.lower()}, "body": body})
json.dump(out, open(sys.argv[1], "w"))
' "$FX/comments-$n.json" "$@"
}

signals() { # issue-number → stdout in $OUT, stderr in $ERR, code in $RC
  : > "$GH_LOG"
  OUT=$(PATH="$TMP/bin:$PATH" python3 -I "$HELPER" type-signals --repo o/r --issue "$1" 2> "$TMP/err"); RC=$?
  ERR=$(cat "$TMP/err")
}
sig_of() { # LABELS BODY → the signal line of a scratch issue
  issue 900 "$1" "$2"; signals 900; printf '%s|%s' "$RC" "$OUT"
}
line() { printf '0|#900 type signals: LABEL=%s LABEL_NAMES=%s BODY=%s DECLARES_MEETING=%s RESOLVED=%s' "$@"; }

echo "Part 1 — issue-labels.py type-signals"
# spec-example: idd-issue-labels / the type signals of an issue
assert_eq "one type label is the type"                 "$(line bug bug none no bug)"                 "$(sig_of bug '')"
assert_eq "a label is matched without regard to case"  "$(line bug bug none no bug)"                 "$(sig_of Bug '')"
assert_eq "enhancement is the feature label"           "$(line feature enhancement none no feature)" "$(sig_of enhancement,question '')"
assert_eq "documentation is the docs label"            "$(line docs documentation none no docs)"     "$(sig_of documentation '')"
assert_eq "a label that is not in the table is not a type label" "$(line none - none no infer)"      "$(sig_of 'question,P1,good first issue' '')"
assert_eq "a label and a different body value: the label" "$(line bug bug feature no bug)"           "$(sig_of bug '## Type\nfeature\n')"
assert_eq "two type labels of different types: none, both named" "$(line conflict bug,meeting none yes infer)" "$(sig_of meeting,bug '')"
assert_eq "bug and enhancement are two type labels"    "$(line conflict bug,enhancement refactor no refactor)" "$(sig_of enhancement,bug '## Type\nrefactor\n')"
assert_eq "feature and enhancement name one type"      "$(line feature feature,enhancement none no feature)" "$(sig_of enhancement,feature '')"
assert_eq "no label: the body value"                   "$(line none - refactor no refactor)"         "$(sig_of '' 'text\n\n## Type\n\nrefactor\n\n## Expected\nx\n')"
assert_eq "a body value enhancement is feature"        "$(line none - feature no feature)"           "$(sig_of '' '## Type\nenhancement\n')"
assert_eq "a body value documentation is docs"         "$(line none - docs no docs)"                 "$(sig_of '' '## Type\nDocumentation\n')"
assert_eq "a decorated body value keeps its leading type" "$(line none - feature no feature)"        "$(sig_of '' '## Type\nfeature\xef\xbc\x88enhancement\xef\xbc\x89\n')"
assert_eq "bold is decoration"                         "$(line none - bug no bug)"                   "$(sig_of '' '## Type\n**Bug** (regression in the docs build)\n')"
assert_eq "a body value outside the table is no signal" "$(line none - out-of-set no infer)"         "$(sig_of '' '## Type\nchore\n')"
assert_eq "a word that only starts with a type is outside the table" "$(line none - out-of-set no infer)" "$(sig_of '' '## Type\nbugfix\n')"
assert_eq "the unfilled template placeholder is no signal" "$(line none - out-of-set yes infer)"     "$(sig_of '' '## Type\n{bug / feature / refactor / docs / meeting}\n')"
assert_eq "a line that names two types is no signal"   "$(line none - ambiguous no infer)"           "$(sig_of '' '## Type\nbug / feature\n')"
assert_eq "an empty Type section is no signal"         "$(line none - none no infer)"                "$(sig_of '' '## Type\n\n## Expected\nbug\n')"
assert_eq "a Type heading inside a code fence is not the section" "$(line none - none no infer)"     "$(sig_of '' '```\n## Type\nbug\n```\n')"
# review of PR #809: the heading is the word Type, and a fence ends at a run that is as long as the one that opened it
assert_eq "a heading that only begins with Type is not the Type section" "$(line none - none no infer)" "$(sig_of '' '## TypeScript compatibility\nbug\n')"
assert_eq "…nor is '## Types'"                         "$(line none - none no infer)"                "$(sig_of '' '## Types\nmeeting\n')"
assert_eq "'## Type: bug' on one line still reads"      "$(line none - bug no bug)"                   "$(sig_of '' '## Type: bug\n')"
assert_eq "three backticks inside a four-backtick fence do not close it" "$(line none - none no infer)" "$(sig_of '' '````\n```\n## Type\nbug\n```\n````\n')"
assert_eq "a fence line with text after the run does not close a fence" "$(line none - none no infer)" "$(sig_of '' '```\n```python\n## Type\nbug\n```\n')"
assert_eq "a tilde run does not close a backtick fence" "$(line none - none no infer)"               "$(sig_of '' '```\n~~~\n## Type\nbug\n```\n')"
assert_eq "after a fence is closed the section is read" "$(line none - docs no docs)"                 "$(sig_of '' '````\n```\n````\n## Type\ndocs\n')"
assert_eq "neither a label nor a body value: infer"    "$(line none - none no infer)"                "$(sig_of '' 'no heading here')"
assert_eq "a meeting label is meeting"                 "$(line meeting meeting none yes meeting)"    "$(sig_of meeting '')"
assert_eq "a body meeting is never resolved here: it waits for the trust check" "$(line none - meeting yes body-meeting)" "$(sig_of '' '## Type\nmeeting\n')"
assert_eq "a label wins over a body meeting, and the declaration is still reported" "$(line bug bug meeting yes bug)" "$(sig_of bug '## Type\nmeeting\n')"
assert_eq "meeting among two named types is no signal, and is reported" "$(line none - ambiguous yes infer)" "$(sig_of '' '## Type\nmeeting / feature\n')"
# the table is the one `resolve` uses: every label name of a row reads back as that row's type
PAIRS=$(python3 -I -c '
import runpy, sys
t = runpy.run_path(sys.argv[1], run_name="not_main")["TYPE_LABELS"]
for typ, names in t.items():
    for n in names: print(n, typ)
' "$HELPER")
assert_eq "the table has the seven label names of the five rows" "7" "$(printf '%s\n' "$PAIRS" | grep -c .)"
while read -r name typ; do
  assert_eq "label $name reads back as $typ (TYPE_LABELS, one table)" "$typ" "$(sig_of "$name" '' | sed 's/.* RESOLVED=//')"
  assert_grep_re "idd-diagnose: the table for readers has $name in the $typ row" "^\\| \`$typ\` \\|.*\`$name\`" "$(cat "$DIAGNOSE")"
  if [ "$typ" != meeting ]; then
    assert_eq "body value $name reads back as $typ" "$typ" "$(sig_of '' "## Type\\n$name\\n" | sed 's/.* RESOLVED=//')"
    refute_grep "…and $name never yields meeting" "meeting" "$(sig_of "$name" "## Type\\n$name\\n")"
  fi
done <<PAIRS_END
$PAIRS
PAIRS_END
refute_grep "the raw body value is never printed" "chore" "$(sig_of '' '## Type\nchore\n')"
signals 404
assert_eq "an issue that cannot be read: exit 1 and the line says unavailable" "1|#404 type signals: unavailable" "$RC|$OUT"
assert_grep "…with gh's reason on stderr" "HTTP 404" "$ERR"
: > "$GH_LOG"; OUT=$(PATH="$TMP/bin:$PATH" python3 -I "$HELPER" type-signals --repo o/r --issue '7/../x' 2>/dev/null); RC=$?
assert_eq "a non-numeric issue: usage error, nothing printed, no request" "2||" "$RC|$OUT|$(cat "$GH_LOG")"
OUT=$(PATH="$TMP/bin:$PATH" python3 -I "$HELPER" type-signals --issue 7 2>/dev/null); RC=$?
assert_eq "no --repo: usage error" "2|" "$RC|$OUT"

# --- running a block cut out of a SKILL.md ---------------------------------------------------------
block_after_in() { awk -v h="$1" 'index($0, h) == 1 { f = 1; next } f && /^```bash$/ { inb = 1; next } inb && /^```$/ { exit } inb { print }' "$2"; }
SHELLS="bash"
if command -v zsh >/dev/null 2>&1; then SHELLS="bash zsh"; fi
run_block() { # shell, source, NUMBER → stdout+stderr; code in $?
  : > "$GH_LOG"
  if [ "$1" = zsh ]; then
    env -i PATH="$TMP/bin:$PATH" HOME="$TMP" GH_LOG="$GH_LOG" FX="$FX" NUMBER="$3" GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT="$PLUGIN" zsh -f -c "$2" 2>&1
  else
    env -i PATH="$TMP/bin:$PATH" HOME="$TMP" GH_LOG="$GH_LOG" FX="$FX" NUMBER="$3" GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT="$PLUGIN" bash -c "$2" 2>&1
  fi
}

echo "Part 2 — idd-diagnose Step 1: the signal block"
SG_SRC=$(block_after_in '**Type 訊號（#385）' "$DIAGNOSE")
assert_true "idd-diagnose: the type-signal block is extractable" "[ -n \"\$SG_SRC\" ]"
issue 11 enhancement '## Type\nbug\n'
issue 12 '' '## Type\nmeeting\n'
issue 13 bug,meeting '## Type\nchore\n'
for sh in $SHELLS; do
  # spec-example: idd-issue-labels / Step 1 prints the signals before it writes the type
  out=$(run_block "$sh" "$SG_SRC" 11); rc=$?
  assert_eq "diagnose ($sh): the block prints the signal line of its issue" "0|#11 type signals: LABEL=feature LABEL_NAMES=enhancement BODY=bug DECLARES_MEETING=no RESOLVED=feature" "$rc|$out"
  out=$(run_block "$sh" "$SG_SRC" '#11')
  assert_grep "diagnose ($sh): an issue number written as #11 is read" "#11 type signals: LABEL=feature" "$out"
  out=$(run_block "$sh" "$SG_SRC" 12)
  assert_grep "diagnose ($sh): a body meeting is left to the trust check" "RESOLVED=body-meeting" "$out"
  refute_grep "diagnose ($sh): …and is not resolved to meeting by this block" "RESOLVED=meeting" "$out"
  out=$(run_block "$sh" "$SG_SRC" 13)
  assert_grep "diagnose ($sh): two type labels are named, and an out-of-set body gives infer" "LABEL=conflict LABEL_NAMES=bug,meeting BODY=out-of-set DECLARES_MEETING=yes RESOLVED=infer" "$out"
  out=$(run_block "$sh" "$SG_SRC" 404)
  assert_grep "diagnose ($sh): an unreadable issue prints unavailable" "#404 type signals: unavailable" "$out"
  refute_grep "diagnose ($sh): …and no RESOLVED value" "RESOLVED=" "$out"
  out=$(run_block "$sh" "$SG_SRC" '7/../x')
  assert_grep "diagnose ($sh): a non-numeric issue number prints unavailable" "type signals: unavailable" "$out"
  assert_eq "diagnose ($sh): …and no request is made" "" "$(cat "$GH_LOG")"
done
# what may be written under `### Type`: the five values the gate reads, nothing else
. "$PLUGIN/scripts/lib/actionability.sh"
for t in bug feature refactor docs meeting; do
  assert_eq "### Type '$t' is read back as $t by the gate's reader" "$t" "$(idd_diagnosis_type "## Diagnosis"$'\n\n'"### Type"$'\n'"$t"$'\n')"
done
for t in enhancement documentation chore; do
  assert_eq "### Type '$t' is read as unknown — a label name is not a type" "unknown" "$(idd_diagnosis_type "## Diagnosis"$'\n\n'"### Type"$'\n'"$t"$'\n')"
done
assert_output_grep "idd-diagnose: ### Type starts with one of the five values" '`### Type` 那一行的開頭只能是這五個值之一' "$DIAGNOSE"
assert_output_grep "idd-diagnose: the type labels are a closed table"          'IDD type label 是封閉列舉' "$DIAGNOSE"
assert_output_grep "idd-diagnose: the table is the helper's, not a second copy" '這張表只有一份，在 `scripts/issue-labels.py` 的 `TYPE_LABELS`' "$DIAGNOSE"
assert_output_grep "idd-diagnose: enhancement is named as the feature alias"    '`enhancement` → `feature`' "$DIAGNOSE"
assert_output_grep "idd-diagnose: documentation is named as the docs alias"     '`documentation` → `docs`' "$DIAGNOSE"
assert_output_grep "idd-diagnose: the aliases never yield meeting"              '別名永遠不會產生 `meeting`' "$DIAGNOSE"
assert_output_grep "idd-diagnose: RESOLVED=body-meeting goes through the trust check" '`RESOLVED=body-meeting`' "$DIAGNOSE"
assert_output_grep "idd-diagnose: unavailable has a row of its own"            '印出 `unavailable` 時' "$DIAGNOSE"
assert_output_grep "idd-diagnose: …and does not stop the diagnosis (r6 #18 kept)" '仍然 `unavailable` 時不停止診斷' "$DIAGNOSE"
assert_output_grep "idd-diagnose: one type means labels that name one type"        'type label 都指向同一個 type 時才算' "$DIAGNOSE"
# the #383 trust block is still the first block after its own heading, untouched
assert_grep "idd-diagnose: the body-meeting trust block is still there" 'BODY_MEETING_TRUSTED=yes' "$(block_after_in '**本文 meeting 的採信條件' "$DIAGNOSE")"

echo "Part 3 — idd-close: the type is read once, from the latest trusted Diagnosis"
CT_SRC=$(block_after_in '### Step 0 之前：讀 issue type（#385）' "$CLOSE")
assert_true "idd-close: the type-read block is extractable" "[ -n \"\$CT_SRC\" ]"
assert_grep "idd-close: the block calls idd_diagnosis_type" 'idd_diagnosis_type' "$CT_SRC"
refute_grep "idd-close: the block is not a copy of the gate block (#370)" 'idd_actionability_verdict' "$CT_SRC"
issue 21 '' 'a meeting';                 comments 21 MEMBER meeting
issue 22 '' '## Type\nmeeting\n';        comments 22 OWNER bug
issue 23 meeting '';                     comments 23 COLLABORATOR feature
issue 24 '' '## Type\nmeeting\n';        comments 24 NONE meeting
issue 25 bug '## Type\nbug\n';           comments 25 NONE -
issue 26 '' ''                           # no comments file: the fetch fails
issue 27 '' '';                          comments 27 OWNER bug MEMBER meeting
issue 28 '' '';                          comments 28 OWNER meeting MEMBER bug
issue 29 '' '';                          comments 29 OWNER bug CONTRIBUTOR meeting
issue 30 enhancement '';                 comments 30 OWNER 'enhancement (label)'
comments 31 OWNER refactor               # no issue file: the label/body read fails
issue 32 '' '## Type\nmeeting\n';        comments 32 OWNER meeting
issue 33 '' '';                          comments 33 OWNER bug MEMBER:reader meeting      # #1029: a member who can only read
issue 34 '' '## Type\nmeeting\n';        comments 34 COLLABORATOR:reader meeting
issue 35 '' '';                          comments 35 OWNER bug MEMBER:broken meeting
for sh in $SHELLS; do
  # spec-example: meeting-issue-type / the type idd-close acts on
  out=$(run_block "$sh" "$CT_SRC" 21); rc=$?
  assert_eq "close ($sh): a trusted meeting Diagnosis → the meeting branch" "0|close type #21: TYPE=meeting" "$rc|$out"
  out=$(run_block "$sh" "$CT_SRC" 22); rc=$?
  assert_eq "close ($sh): a trusted bug Diagnosis with a body that says meeting → exit 0" "0" "$rc"
  assert_grep "close ($sh): …the type is the Diagnosis's, not the body's" "close type #22: TYPE=bug DECLARES_MEETING=yes" "$out"
  assert_grep "close ($sh): …and one line names the mismatch" "⚠ #22: a label or the body says meeting, but the latest trusted Diagnosis records bug" "$out"
  out=$(run_block "$sh" "$CT_SRC" 23)
  assert_grep "close ($sh): a meeting label does not override the Diagnosis either" "close type #23: TYPE=feature DECLARES_MEETING=yes" "$out"
  out=$(run_block "$sh" "$CT_SRC" 24); rc=$?
  assert_grep "close ($sh): a meeting Diagnosis written only by a NONE author is not read" "close type #24: TYPE=none DECLARES_MEETING=yes" "$out"
  assert_grep "close ($sh): …and the line says a Diagnosis is what is missing" "⚠ #24: a label or the body says meeting, but the issue has no Diagnosis by an author who can write to the repository. The" "$out"
  assert_eq "close ($sh): …the close goes on (generic gate)" "0" "$rc"
  out=$(run_block "$sh" "$CT_SRC" 25); rc=$?
  assert_eq "close ($sh): no Diagnosis and no meeting declaration → none, nothing else said" "0|close type #25: TYPE=none DECLARES_MEETING=no" "$rc|$out"
  out=$(run_block "$sh" "$CT_SRC" 26); rc=$?
  assert_eq "close ($sh): a failed comment fetch stops the close" "1" "$rc"
  assert_grep "close ($sh): …with the stop line idd-all copies" "Close stopped: Step 0 — the comments of #26 could not be read" "$out"
  refute_grep "close ($sh): …and no type line" "close type #26" "$out"
  assert_grep "close ($sh): the latest trusted Diagnosis decides (bug, then meeting)" "close type #27: TYPE=meeting" "$(run_block "$sh" "$CT_SRC" 27)"
  assert_grep "close ($sh): the latest trusted Diagnosis decides (meeting, then bug)" "close type #28: TYPE=bug DECLARES_MEETING=no" "$(run_block "$sh" "$CT_SRC" 28)"
  assert_grep "close ($sh): a later Diagnosis by an outside account does not count" "close type #29: TYPE=bug" "$(run_block "$sh" "$CT_SRC" 29)"
  assert_grep "close ($sh): a Diagnosis whose Type is not one of the five is unknown, not meeting" "close type #30: TYPE=unknown DECLARES_MEETING=no" "$(run_block "$sh" "$CT_SRC" 30)"
  out=$(run_block "$sh" "$CT_SRC" 31); rc=$?
  assert_eq "close ($sh): labels and body unreadable → the close still follows the Diagnosis" "0" "$rc"
  assert_grep "close ($sh): …and says the declaration was not checked" "close type #31: TYPE=refactor DECLARES_MEETING=unknown" "$out"
  out=$(run_block "$sh" "$CT_SRC" 32)
  assert_eq "close ($sh): Diagnosis and body agree on meeting → no mismatch line" "close type #32: TYPE=meeting" "$out"
  assert_eq "close ($sh): a later Diagnosis by a member who can only read does not count (#1029)" "close type #33: TYPE=bug DECLARES_MEETING=no" "$(run_block "$sh" "$CT_SRC" 33)"
  out=$(run_block "$sh" "$CT_SRC" 34)
  assert_grep "close ($sh): …nor the only one, by a collaborator who can only read" "close type #34: TYPE=none DECLARES_MEETING=yes" "$out"
  assert_grep "close ($sh): …and the line says what is missing" "but the issue has no Diagnosis by an author who can write to the repository. The" "$out"
  out=$(run_block "$sh" "$CT_SRC" 35); rc=$?
  assert_eq "close ($sh): whether the author can write cannot be read → the close stops, without a type" "1|0" "$rc|$(printf '%s\n' "$out" | grep -c '^close type ')"
  assert_grep "close ($sh): …and the reason is there" "could not read the permission of broken" "$out"
  out=$(run_block "$sh" "$CT_SRC" '#21')
  assert_grep "close ($sh): an issue number written as #21 is read" "close type #21: TYPE=meeting" "$out"
  out=$(run_block "$sh" "$CT_SRC" '7/../x'); rc=$?
  assert_eq "close ($sh): a non-numeric issue number stops the close, no request" "1|" "$rc|$(cat "$GH_LOG")"
  # the output is read by a person: it states what is missing and names no command to run
  for n in 22 24 26 31; do
    refute_grep "close ($sh): #$n — the output tells nobody to run a skill" "/idd-" "$(run_block "$sh" "$CT_SRC" "$n")"
  done
done
out=$(env -i PATH="$TMP/bin:$PATH" HOME="$TMP" GH_LOG="$GH_LOG" FX="$FX" NUMBER=21 GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT="$TMP/nowhere" bash -c "$CT_SRC" 2>&1); rc=$?
assert_eq "close: a missing helper stops the close" "1" "$rc"
assert_grep "close: …and names the path" "nowhere/scripts/lib/actionability.sh" "$out"

echo "Part 4 — the places that branch on the type say where it comes from"
C=$(cat "$CLOSE")
assert_grep "idd-close: Meeting close names the source"    '**`type=meeting` 的來源（#385）**' "$C"
assert_grep "idd-close: …the printed line is the value"    '`close type #N: TYPE=meeting`' "$C"
assert_grep "idd-close: …labels and the body do not decide" 'label 與 issue 本文都不決定走哪一個分支' "$C"
assert_grep "idd-close: Step 0's meeting branch reads the printed type" '（`TYPE=meeting`，〈Step 0 之前〉印出的那一行）' "$C"
assert_grep_re "idd-close: the closing-summary task reads the printed type" 'name="draft_closing_comment".*type 以〈Step 0 之前〉印出的那一行為準（#385）' "$C"
assert_grep "idd-close: the summary variant reads the printed type" '`type=meeting` 指〈Step 0 之前〉印出的 `TYPE=meeting`' "$C"
assert_grep "idd-close: the read is in the task list" 'TaskCreate(name="read_issue_type"' "$C"
assert_grep "idd-close: an undiagnosed meeting does not take the meeting branch" '沒有受信任 Diagnosis 的 issue 不走 meeting 分支' "$C"
assert_grep "idd-close: the retroactive path reads the same line, for the summary form only" '`--retroactive` 也跑這個區塊，只用來選 Step 2 的 summary 格式' "$C"
assert_output_grep "reference: idd-close reads the Diagnosis type" '`idd-close` reads it once, before its Step 0' "$REF"
refute_output_grep "reference: the open gap is no longer recorded" "\`idd-close\`'s meeting branch is #385" "$REF"

print_summary "type-source"
