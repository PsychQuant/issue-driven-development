#!/usr/bin/env bash
# Test: a bash block in a SKILL.md does not read a variable it did not set (#414).
#
# WHY THIS EXISTS
#
# Every Bash tool call is a new shell; only the working directory carries over. The skills
# were written as one long script cut into fenced blocks, so a later block reads `$NUMBER`,
# `$GITHUB_REPO`, `$TAG_DIR` that an earlier block set. Run as written, those are empty:
# a gate reads an empty body and passes, `"$TAG_DIR/x"` becomes `/x`, a loop runs zero times.
#
# scan.py finds those reads. This suite
#   A. proves the scan sees what it exists to stop, and does not report the legal forms;
#   B. holds every skill to the number in limits.tsv (idd-edit and idd-discuss at 0). A skill over its
#      number fails. No skill is exempt.
# The lexer is scripts/lib/skillblocks.py.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"
SCAN="$HERE/scan.py"

TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# reads <file> → the names scan.py reports for the file, one line per block: "<line>: A B"
reads() { python3 -I "$SCAN" file "$1" | python3 -I -c 'import json,sys
r = json.load(sys.stdin)
for v in r["violations"]: print("%d: %s" % (v["line"], " ".join(v["vars"])))
for v in r["pseudo"]: print("pseudo %d: %s" % (v["line"], " ".join(v["vars"])))
for n in r.get("unlabelled", []): print("unlabelled %d" % n)'; }
pairs() { python3 -I "$SCAN" file "$1" | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["pairs"])'; }

F='```'
echo "A. the scan sees what it exists to stop"
{
  printf '%s\n' "${F}bash" 'NUMBER=42' 'GITHUB_REPO=$(resolve)' "$F" ''
  printf '%s\n' "${F}bash" 'gh issue view "$NUMBER" --repo "$GITHUB_REPO"' "$F" ''                   # line 6
  printf '%s\n' "  ${F}bash" '  if (( N_ROOTS > MAX )); then echo over; fi' "  $F" ''               # line 10, indented, arithmetic
  printf '%s\n' "${F}bash" 'cat <<EOF' 'body $COMMENT_BODY' 'EOF' 'echo "${TAG_DIR}/x" ${#QUEUE[@]}' "$F" ''   # line 14
  printf '%s\n' "${F}bash" 'CWD="${CWD:-$PWD}"' 'for N in "${ISSUE_NUMBERS[@]}"; do echo "$N"; done' "$F"       # line 21
} > "$TMP/bad.md"
OUT=$(reads "$TMP/bad.md")
assert_grep "a read of a name set in an earlier block is reported" '6: NUMBER GITHUB_REPO' "$OUT"
assert_grep "a bare name inside (( )) is a read, in an indented block too" '10: N_ROOTS MAX' "$OUT"
assert_grep "an unquoted here-document, \${NAME}/x and \${#ARR[@]} are reads" '14: COMMENT_BODY TAG_DIR QUEUE' "$OUT"
assert_grep "X=\${X:-default} reads X first; an empty array runs the loop zero times" '21: CWD ISSUE_NUMBERS' "$OUT"
assert_eq "the block that sets the names is not reported (4 blocks reported of 5)" "4" "$(printf '%s\n' "$OUT" | grep -c .)"

# a here-string is not a here-document, and an indented block's here-document ends at its indented end line:
# either mistake swallowed the rest of the block, and the reads in it were not reported
{
  printf '%s\n' "${F}bash" 'if [ "$(jq length <<<"$ISSUE_JSON")" -ge 100 ]; then' '  gh api "repos/$GITHUB_REPO/issues"' 'fi' "$F" ''
  printf '%s\n' "  ${F}bash" "  cat <<'PY'" '  print("$NOT_READ")' '  PY' '  echo "$AFTER_THE_HEREDOC"' "  $F"      # line 7
} > "$TMP/swallow.md"
OUT=$(reads "$TMP/swallow.md")
assert_grep "a read after a here-string is reported" '1: ISSUE_JSON GITHUB_REPO' "$OUT"
assert_grep "a read after a here-document in an indented block is reported" '7: AFTER_THE_HEREDOC' "$OUT"
printf '%s\n' "${F}bash" 'cat <<EOF' '$(for k in "${KEPT[@]}"; do echo "  ok #$k"; done)' 'failed at "$PHASE"' 'EOF' "$F" > "$TMP/heredoc.md"
assert_eq "a quote and a # inside \$( … ) in a here-document do not hide the reads after it" '1: KEPT PHASE' "$(reads "$TMP/heredoc.md")"

# PR #854 review: an assignment that does not stay in the shell of the block is not a value set in the block
{
  printf '%s\n' "${F}bash" 'N=5 bash -c "echo x"' 'echo "$N"' "$F" ''                                     # line 1
  printf '%s\n' "${F}bash" 'OUT=$(M=7; echo "$M")' 'echo "$M $OUT"' "$F" ''                                  # line 6
  printf '%s\n' "${F}bash" 'X=1 Y=2 env | grep X' 'echo "$X$Y"' "$F" ''                                       # line 11
  printf '%s\n' "${F}bash" 'A=1 B=$(date)' 'echo "$A $B"' 'C=x >/dev/null' 'echo "$C"' "$F"                 # line 16: legal
} > "$TMP/scope.md"
OUT=$(reads "$TMP/scope.md")
assert_grep "NAME=value command: the value is the command's only, a later read is reported" '1: N' "$OUT"
assert_grep "an assignment inside \$( … ) does not reach the block's shell" '6: M' "$OUT"
assert_grep "two assignments before a command are both the command's" '11: X Y' "$OUT"
assert_eq "assignments on their own, or before only a redirection, are the block's (3 blocks reported of 4)" "3" "$(printf '%s\n' "$OUT" | grep -c .)"

echo "A2. the legal forms are not reported"
{
  printf '%s\n' "${F}bash" "NUMBER='<N>'; REPO='<OWNER/REPO>'" 'gh issue view "$NUMBER" --repo "$REPO"   # $COMMENTED' \
    "jq -r --arg n \"\$NUMBER\" '.issues[\$n].verdict | \$ENV_LIKE'" \
    'cat <<'"'"'PY'"'"'' 'print("$NOT_EXPANDED")' 'PY' \
    'bash "${CLAUDE_PLUGIN_ROOT}/scripts/x.sh" "$HOME" "${TMPDIR:-/tmp}" "${IDD_CALLER:-}" "${CI:-}" "$PPID" "$ARGUMENTS"' \
    'for h in a b; do echo "$h"; done; while IFS= read -r line; do echo "$line"; done < f' \
    'local_fn() { local a="${1}" b; b=$a; echo "$b $# $@ $? $$"; }' \
    'OUT=$(gh api x) || exit 1; RC=$?; echo "$OUT $RC \$ESCAPED"' \
    'LEN=$(jq length <<<"$OUT"); echo "$LEN"' \
    'IFS=$'"'"'\n'"'"' SORTED=($(sort <<<"$OUT")); COUNT=${#SORTED[@]}; (( COUNT > 3 )) && echo "$COUNT"' \
    'printf -v JOINED "%s" "$OUT"; echo "$JOINED"; i=0; (( i++ )); echo $(( i + COUNT ))' \
    'cat <<EOF' '$(for k in "${SORTED[@]}"; do echo "#$k"; done) $NUMBER' 'EOF' "$F"
} > "$TMP/good.md"
assert_eq "values set in the block, env names, single quotes, quoted here-documents, comments, loop variables" "" "$(reads "$TMP/good.md")"

echo "A3. a bash block with a tool call is counted: Bash cannot run it, so it is labelled text"
# spectra-scenario: skill-block-values / A block that Bash cannot run is labelled bash / what the scan counts
printf '%s\n' "${F}bash" 'Skill(skill="idd-update", args="#$NUMBER")' 'echo "$GITHUB_REPO"' "$F" > "$TMP/pseudo.md"
assert_eq "a block with a tool call is listed with what it reads" 'pseudo 1: NUMBER GITHUB_REPO' "$(reads "$TMP/pseudo.md")"
assert_eq "and counts as one more than its reads" "3" "$(pairs "$TMP/pseudo.md")"
printf '%s\n' "${F}bash" 'AskUserQuestion(question="Go on?")' "$F" > "$TMP/pseudo0.md"
assert_eq "a tool call alone, without a read, counts as one" "1" "$(pairs "$TMP/pseudo0.md")"
printf '%s\n' "${F}text" 'Skill(skill="idd-update", args="#$NUMBER")' "$F" > "$TMP/text.md"
assert_eq "the same block labelled text is not scanned" "0 " "$(pairs "$TMP/text.md") $(reads "$TMP/text.md")"
# anywhere in a line, with or without the parenthesis; a comment that names the tool is no call
while IFS='|' read -r want line; do
  printf '%s\n' "${F}bash" 'EXTRA=7' "$line" "$F" > "$TMP/call.md"
  assert_eq "$line → $want" "$want" "$(pairs "$TMP/call.md")"
done <<'ROWS'
1|[ -n "$EXTRA" ] && AskUserQuestion(question="Those too?")
1|[ -n "$EXTRA" ] && AskUserQuestion "Those too?"
1|ANSWER=AskUserQuestion(question="Go on?")
0|[ -n "$EXTRA" ]   # then AskUserQuestion(…), in the text below
0|echo "ask with AskUserQuestion"
ROWS

echo "A3a. the labels that stand for bash"
while IFS='|' read -r want label; do
  printf '%s\n' "$F$label" 'gh issue close "$NUMBER"' "$F" > "$TMP/label.md"
  assert_eq "a fence labelled '$label' → $want" "$want" "$(pairs "$TMP/label.md")"
done <<'ROWS'
1|sh
1|shell
1|Bash
1|bash {.copy}
1|bash title="close"
0|shell-session
0|text
ROWS

echo "A3b. a function another block defines"
mkdir -p "$TMP/plug/skills/idd-f" "$TMP/plug/scripts/lib"
printf 'from_lib() { echo "lib $1"; }\n' > "$TMP/plug/scripts/lib/f.sh"
{
  printf '%s\n' "${F}bash" 'label_there() { echo "${1}"; }' 'label_there x' 'from_lib() { echo here; }' "$F" ''         # line 1: defines, and calls its own
  printf '%s\n' "${F}bash" 'if label_there "x"; then echo yes; fi' "$F" ''                                          # line 7
  printf '%s\n' "${F}bash" 'OUT=$(label_there x) || ! label_there y' "$F" ''                                        # line 11
  printf '%s\n' "${F}bash" 'echo label_there "label_there x"   # label_there' "$F" ''                               # line 15: the name only
  printf '%s\n' "${F}bash" '. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/f.sh"' 'from_lib a' "$F" ''                         # line 19: from the file it sources
  printf '%s\n' "${F}bash" 'from_lib a' "$F" ''                                                                     # line 24
  printf '%s\n' "${F}bash" 'no_such_function a' "$F" ''                                                              # line 28: no block defines it
  printf '%s\n' "${F}bash" 'case "${X:-}" in' '  yes|label_there) echo p ;;' '  no) (label_there "$Y") ;;' 'esac' "$F"   # line 32: a pattern, then a call
} > "$TMP/plug/skills/idd-f/SKILL.md"
OUT=$(reads "$TMP/plug/skills/idd-f/SKILL.md")
assert_grep "a call after if is reported" '7: label_there()' "$OUT"
assert_grep "a call inside \$( … ) and after ! is reported, once" '11: label_there()' "$OUT"
assert_grep "the function of a file is missing where the block does not source that file" '24: from_lib()' "$OUT"
assert_grep "a call in an arm of a case is reported" '32: X Y label_there()' "$OUT"
printf '%s\n' "${F}bash" 'label_there() { :; }' "$F" '' "${F}bash" 'case a in' '  yes|label_there) echo p ;;' 'esac' "$F" > "$TMP/plug/skills/idd-f/arm.md"
assert_eq "the pattern of the arm is not a call" "" "$(reads "$TMP/plug/skills/idd-f/arm.md")"
assert_eq "its own function, the name as an argument, a sourced function and an unknown command are not reported" "4" "$(printf '%s\n' "$OUT" | grep -c .)"

echo "A3c. the arguments of the skill do not reach a block"
{
  printf '%s\n' "${F}bash" 'for a in "$@"; do echo "$a"; done; echo "$* $# ${1:-}"' "$F" ''                         # line 1
  printf '%s\n' "${F}bash" 'f() {' '  while [ $# -gt 0 ]; do echo "$1 ${2} $* $@"; shift; done' '  if true; then { echo "$1"; }; fi' '}' 'f a b' "$F" ''   # line 5
  printf '%s\n' "${F}bash" 'set -- a b' 'echo "$1 $#"' "$F" ''                                                      # line 13
  printf '%s\n' "${F}bash" 'g() { echo "$1"; }' 'g "${2}"' "$F" ''                                                  # line 18
  printf '%s\n' "${F}bash" "awk '{ print \$1 }' f; echo \"\$? \$\$ \$0 \${#LIST}\"; LIST=x" "$F"               # line 23
} > "$TMP/args.md"
OUT=$(reads "$TMP/args.md")
assert_grep "\$@, \$*, \$# and \${1:-} outside a function are reads" '1: $@ $* $# $1' "$OUT"
assert_grep "one after the function ends is a read" '18: $2' "$OUT"
assert_grep "the text of awk, \$?, \$\$ and \$0 are not" '23: LIST' "$OUT"
assert_eq "inside a function, and after set --, they are the block's own" "3" "$(printf '%s\n' "$OUT" | grep -c .)"

echo "A3d. a fence without a language"
{
  printf '%s\n' "$F" 'python3 "${CLAUDE_PLUGIN_ROOT}/scripts/x.py" "$NUMBER"' "$F" ''                              # line 1
  printf '%s\n' "$F" 'RANGE=$(git log "$BASE_SHA")' "$F" ''                                                        # line 5
  printf '%s\n' "$F" '→ Path: PR (unattended)' 'costs $FIVE' "$F" ''                                               # line 9: output, not shell
  printf '%s\n' "${F}markdown" 'A=$B' "$F"                                                                         # line 14: says what it is
} > "$TMP/nolabel.md"
OUT=$(reads "$TMP/nolabel.md")
assert_eq "one that holds shell is listed and its reads count like those of a bash block" \
  "1: NUMBER|5: BASE_SHA|unlabelled 1|unlabelled 5" "$(printf '%s' "$OUT" | tr '\n' '|')"
assert_eq "… and each counts one more than its reads: it has to get a language" 4 "$(pairs "$TMP/nolabel.md")"
# what makes it shell: its first line of code begins with a command of the shell
while IFS='|' read -r want line; do
  printf '%s\n' "$F" '# a comment first' '' "$line" "$F" > "$TMP/first.md"
  assert_eq "no language, $line → $want" "$want" "$(pairs "$TMP/first.md")"
done <<'ROWS'
2|gh issue close "$NUMBER"
2|  git push origin "$BRANCH"
2|cd "$CWD" && ls
2|[ -z "$NUMBER" ] || echo one
2|if [ -z "$NUMBER" ]; then
2|if ! git diff --quiet "$BASE"; then
2|while read -r N < "$LIST"; do
2|for N in $ISSUES; do
2|export GH_REPO="$REPO"
1|gh issue list
0|✓ closed #$NUMBER
0|if the list holds $NUMBER, go on
0|for each #$N in the list:
0|TaskCreate(name="x", description="$NUMBER")
ROWS
# a here-document that holds fences ends the block early; the line that was meant to close it must not hide the next block
{
  printf '%s\n' "${F}bash" 'cat <<EOF' "${F}markdown" 'x' "$F" 'EOF' "$F" ''
  printf '%s\n' "${F}bash" 'echo "$AFTER_IT"' "$F"                                                                 # line 9
} > "$TMP/nested.md"
assert_grep "a block after one whose here-document holds fences is still scanned" '9: AFTER_IT' "$(reads "$TMP/nested.md")"

echo "A3e. a fence in a quote"
{
  printf '%s\n' "> ${F}bash" '> gh issue close "$NUMBER"' '>' '> cat <<EOF' '> body' '> EOF' '> echo "$GITHUB_REPO"' "> $F" ''   # line 1
  printf '%s\n' ">> ${F}sh" '>> echo "$TAG_DIR"' '> the inner quote ends here, and the fence with it' "${F}bash" 'echo "$AFTER_IT"' "$F" ''   # lines 10, 13
  printf '%s\n' "${F}bash" 'cat <<EOF' "> $F" 'EOF' 'echo "$NOT_CLOSED_BY_IT"' "$F" ''                                 # line 17
  printf '%s\n' "> $F" '> python3 "${CLAUDE_PLUGIN_ROOT}/scripts/x.py" "$CWD"' "> $F" '' "> ${F}text" '> echo "$N"' "> $F"   # line 24
} > "$TMP/quote.md"
assert_eq "the reads of a fence in a quote are found, and the fence ends with its quote" \
  "1: NUMBER GITHUB_REPO|10: TAG_DIR|13: AFTER_IT|17: NOT_CLOSED_BY_IT|24: CWD|unlabelled 24" "$(reads "$TMP/quote.md" | tr '\n' '|' | sed 's/|$//')"
# a line of many quote marks must not keep the scan busy: each `> ` read in two ways doubles the work
python3 -c 'print("> " * 60 + "no fence")' > "$TMP/marks.md"
assert_eq "a line of sixty quote marks is read at once" "exit 0" \
  "$(python3 -I -c 'import subprocess, sys
try: print("exit", subprocess.run(sys.argv[1:], timeout=20, stdout=subprocess.DEVNULL).returncode)
except subprocess.TimeoutExpired: print("still busy after 20 seconds")' python3 "$SCAN" file "$TMP/marks.md")"
# #642: random files with a fixed seed, through scan.py itself. The same file with some of its fences in a quote has to
# give the same report: every fence at its line, with the same reads.
cat > "$TMP/rand.py" <<'PY'
import json, os, random, subprocess, sys
out, scan, seed = sys.argv[1], sys.argv[2], 414
rng, files = random.Random(seed), {}
LABELS = ["bash", "bash", "sh", "shell", "bash {.copy}", "", "", "text", "markdown"]
LINES = ['gh issue view "$%s"', 'echo "> $%s"', '> "$%s"', 'cat <<EOF\nbody $%s\nEOF', "cat <<'EOF'\n$%s\nEOF", '# $%s', '',
         'A=1; echo "$A$%s"', 'f() { echo "$1$%s"; }', 'f x', '  echo "$%s"', 'Skill(skill="x", args="$%s")']
def quoted(line, depth):
    marks = (rng.choice(["> ", "> ", ">"]) if line[:1] != " " else "> " for _ in range(depth))
    return rng.choice(["", "", " ", "  "]) * bool(depth) + "".join(marks) + line
for k in range(300):
    lines = {"plain": [], "quote": []}
    for _ in range(rng.randint(1, 6)):
        indent, depth = rng.choice(["", "", "  ", "    "]), rng.choice([0, 1, 1, 2])
        body = "\n".join(t % ("V%d" % rng.randint(1, 9)) if "%s" in t else t for t in rng.choices(LINES, k=rng.randint(1, 6)))
        block = [indent + ln for ln in ["```" + rng.choice(LABELS), *body.split("\n"), "```"]]
        lines["plain"] += [*block, "", "Some text.", ""]
        lines["quote"] += [*(quoted(ln, depth) for ln in block), "", "Some text.", ""]
    for kind, text in lines.items():
        os.makedirs("%s/%s/idd-%d" % (out, kind, k))
        with open("%s/%s/idd-%d/SKILL.md" % (out, kind, k), "w", encoding="utf-8") as f:
            f.write("\n".join(text))
    files["idd-%d" % k] = "\n".join(lines["quote"])
plain, quote = (json.loads(subprocess.run([sys.executable, "-I", scan, "scan", "%s/%s" % (out, kind)], capture_output=True,
                                          text=True, check=True).stdout) for kind in ("plain", "quote"))
bad = [k for k in files if plain[k] != quote[k]]
print("%d files, more than 300 reads: %s, other reports: %d" % (len(files), sum(r["pairs"] for r in plain.values()) > 300, len(bad)))
if bad:
    print("seed %d, the first one:\n%s\nplain: %s\nquote: %s" % (seed, files[bad[0]], plain[bad[0]], quote[bad[0]]))
PY
assert_eq "300 random files: a quote around a fence changes nothing in the report" "300 files, more than 300 reads: True, other reports: 0" \
  "$(python3 -I "$TMP/rand.py" "$TMP/rand" "$SCAN" 2>&1)"

echo "A4. the check: over the limit fails, at or under passes, every skill is judged"
mkdir -p "$TMP/skills/idd-a" "$TMP/skills/idd-b" "$TMP/skills/idd-verify"
cp "$TMP/bad.md" "$TMP/skills/idd-a/SKILL.md"; cp "$TMP/good.md" "$TMP/skills/idd-b/SKILL.md"; cp "$TMP/bad.md" "$TMP/skills/idd-verify/SKILL.md"
printf 'idd-a\t9\nidd-b\t0\nidd-verify\t9\n' > "$TMP/at.tsv"
OUT=$(python3 -I "$SCAN" check "$TMP/skills" "$TMP/at.tsv"); RC=$?
assert_exit "9 reads against a limit of 9 passes" 0 "$RC"
assert_grep "idd-verify, once exempt, is judged like the others" 'OK      idd-verify' "$OUT"
printf 'idd-a\t8\nidd-b\t0\nidd-verify\t9\n' > "$TMP/over.tsv"
OUT=$(python3 -I "$SCAN" check "$TMP/skills" "$TMP/over.tsv"); RC=$?
assert_exit "9 reads against a limit of 8 fails" 1 "$RC"
assert_grep "the failure names the block and the variables" 'line 6: NUMBER GITHUB_REPO' "$OUT"
printf 'idd-a\t12\nidd-b\t0\nidd-verify\t9\n' > "$TMP/slack.tsv"
OUT=$(python3 -I "$SCAN" check "$TMP/skills" "$TMP/slack.tsv"); RC=$?
assert_exit "under the limit passes" 0 "$RC"
assert_grep "and says which number to lower the limit to" 'lower the limit to 9' "$OUT"
printf 'idd-a\t9\nidd-verify\t9\n' > "$TMP/missing.tsv"
python3 -I "$SCAN" check "$TMP/skills" "$TMP/missing.tsv" >/dev/null; assert_exit "a skill with no line in the limits file fails" 1 "$?"
printf 'idd-a\t9\nidd-b\t0\n' > "$TMP/exempt.tsv"
OUT=$(python3 -I "$SCAN" check "$TMP/skills" "$TMP/exempt.tsv"); assert_exit "idd-verify without a line fails like any other skill" 1 "$?"
assert_grep "… and the message names it" 'FAIL    idd-verify' "$OUT"
mkdir -p "$TMP/tool/idd-t"; cp "$TMP/pseudo0.md" "$TMP/tool/idd-t/SKILL.md"; printf 'idd-t\t0\n' > "$TMP/tool.tsv"
OUT=$(python3 -I "$SCAN" check "$TMP/tool" "$TMP/tool.tsv"); assert_exit "a tool call in a bash block fails a skill at 0" 1 "$?"
assert_grep "… and the message says what to do" 'line 1: a tool call in a bash block: label it text' "$OUT"
cp "$TMP/nolabel.md" "$TMP/tool/idd-t/SKILL.md"; printf 'idd-t\t4\n' > "$TMP/tool.tsv"
OUT=$(python3 -I "$SCAN" check "$TMP/tool" "$TMP/tool.tsv"); assert_exit "two reads in two fences without a language, a limit of 4: passes" 0 "$?"
assert_grep "… and the fence is listed with its line" 'line 5: shell in a fence without a language' "$OUT"
python3 -I "$SCAN" check "$TMP/no-such-dir" "$TMP/at.tsv" >/dev/null 2>&1; assert_exit "a skills directory that cannot be read is exit 2, not a pass" 2 "$?"
python3 -I "$SCAN" check "$TMP/skills" "$TMP/no-such-file" >/dev/null 2>&1; assert_exit "a limits file that cannot be read is exit 2" 2 "$?"
printf 'idd-a nine\n' > "$TMP/garbled.tsv"
python3 -I "$SCAN" check "$TMP/skills" "$TMP/garbled.tsv" >/dev/null 2>&1; assert_exit "a limits line that is not <skill> <number> is exit 2" 2 "$?"

echo "B. the skills"
OUT=$(python3 -I "$SCAN" check "$PLUGIN/skills" "$HERE/limits.tsv" 2>&1); RC=$?
printf '%s\n' "$OUT" | sed 's/^/    /'
assert_exit "no skill is over its limit" 0 "$RC"
assert_grep_re "idd-edit stays at 0" '^idd-edit[[:space:]]+0$' "$(cat "$HERE/limits.tsv")"
assert_grep "GITHUB_REPO is never an environment name" 'False' "$(python3 -I -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import skillblocks; print(skillblocks.is_env("GITHUB_REPO"))' "$PLUGIN/scripts/lib")"
# the folders with a SKILL.md, each judged (OK, LOWER or FAIL) and none only listed
SKILLS=$(for d in "$PLUGIN"/skills/*/; do [ ! -f "$d/SKILL.md" ] || basename "$d"; done | sort | tr '\n' ' ')
JUDGED=$(printf '%s\n' "$OUT" | awk '$1 == "OK" || $1 == "LOWER" || $1 == "FAIL" { print $2 }' | sort | tr '\n' ' ')
assert_eq "no skill is exempt" "$SKILLS" "$JUDGED"

print_summary "cross-block-vars"
