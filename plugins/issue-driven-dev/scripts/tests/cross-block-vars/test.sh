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
#   B. holds every skill to the number of reads in limits.tsv (idd-edit and idd-discuss at 0).
#      A skill over its number fails. The skills scan.py marks EXEMPT are listed, not judged.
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
for v in r["pseudo"]: print("pseudo %d: %s" % (v["line"], " ".join(v["vars"])))'; }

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
    'bash "${CLAUDE_PLUGIN_ROOT}/scripts/x.sh" "$HOME" "${TMPDIR:-/tmp}" "${IDD_CALLER:-}" "$PPID" "$ARGUMENTS"' \
    'for h in a b; do echo "$h"; done; while IFS= read -r line; do echo "$line"; done < f' \
    'local_fn() { local a="${1}" b; b=$a; echo "$b $# $@ $? $$"; }' \
    'OUT=$(gh api x) || exit 1; RC=$?; echo "$OUT $RC \$ESCAPED"' \
    'LEN=$(jq length <<<"$OUT"); echo "$LEN"' \
    'IFS=$'"'"'\n'"'"' SORTED=($(sort <<<"$OUT")); COUNT=${#SORTED[@]}; (( COUNT > 3 )) && echo "$COUNT"' \
    'printf -v JOINED "%s" "$OUT"; echo "$JOINED"; i=0; (( i++ )); echo $(( i + COUNT ))' \
    'cat <<EOF' '$(for k in "${SORTED[@]}"; do echo "#$k"; done) $NUMBER' 'EOF' "$F"
} > "$TMP/good.md"
assert_eq "values set in the block, env names, single quotes, quoted here-documents, comments, loop variables" "" "$(reads "$TMP/good.md")"

echo "A3. pseudo-code blocks are listed, not counted"
printf '%s\n' "${F}bash" 'Skill(skill="idd-update", args="#$NUMBER")' 'echo "$GITHUB_REPO"' "$F" > "$TMP/pseudo.md"
assert_eq "a block with a tool call is listed with what it reads" 'pseudo 1: NUMBER GITHUB_REPO' "$(reads "$TMP/pseudo.md")"
assert_eq "and adds nothing to the count" "0" "$(python3 -I "$SCAN" file "$TMP/pseudo.md" | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["pairs"])')"

echo "A4. the check: over the limit fails, at or under passes, an exempt skill is listed"
mkdir -p "$TMP/skills/idd-a" "$TMP/skills/idd-b" "$TMP/skills/idd-verify"
cp "$TMP/bad.md" "$TMP/skills/idd-a/SKILL.md"; cp "$TMP/good.md" "$TMP/skills/idd-b/SKILL.md"; cp "$TMP/bad.md" "$TMP/skills/idd-verify/SKILL.md"
printf 'idd-a\t9\nidd-b\t0\n' > "$TMP/at.tsv"
OUT=$(python3 -I "$SCAN" check "$TMP/skills" "$TMP/at.tsv"); RC=$?
assert_exit "9 reads against a limit of 9 passes" 0 "$RC"
assert_grep "the exempt skill is listed with its count and is not judged" 'LISTED  idd-verify' "$OUT"
printf 'idd-a\t8\nidd-b\t0\n' > "$TMP/over.tsv"
OUT=$(python3 -I "$SCAN" check "$TMP/skills" "$TMP/over.tsv"); RC=$?
assert_exit "9 reads against a limit of 8 fails" 1 "$RC"
assert_grep "the failure names the block and the variables" 'line 6: NUMBER GITHUB_REPO' "$OUT"
printf 'idd-a\t12\nidd-b\t0\n' > "$TMP/slack.tsv"
OUT=$(python3 -I "$SCAN" check "$TMP/skills" "$TMP/slack.tsv"); RC=$?
assert_exit "under the limit passes" 0 "$RC"
assert_grep "and says which number to lower the limit to" 'lower the limit to 9' "$OUT"
printf 'idd-a\t9\n' > "$TMP/missing.tsv"
python3 -I "$SCAN" check "$TMP/skills" "$TMP/missing.tsv" >/dev/null; assert_exit "a skill with no line in the limits file fails" 1 "$?"
printf 'idd-a\t9\nidd-b\t0\nidd-verify\t99\n' > "$TMP/exempt.tsv"
python3 -I "$SCAN" check "$TMP/skills" "$TMP/exempt.tsv" >/dev/null; assert_exit "an exempt skill with a limit fails (it is one or the other)" 1 "$?"
python3 -I "$SCAN" check "$TMP/no-such-dir" "$TMP/at.tsv" >/dev/null 2>&1; assert_exit "a skills directory that cannot be read is exit 2, not a pass" 2 "$?"
python3 -I "$SCAN" check "$TMP/skills" "$TMP/no-such-file" >/dev/null 2>&1; assert_exit "a limits file that cannot be read is exit 2" 2 "$?"
printf 'idd-a nine\n' > "$TMP/garbled.tsv"
python3 -I "$SCAN" check "$TMP/skills" "$TMP/garbled.tsv" >/dev/null 2>&1; assert_exit "a limits line that is not <skill> <number> is exit 2" 2 "$?"

echo "B. the skills"
OUT=$(python3 -I "$SCAN" check "$PLUGIN/skills" "$HERE/limits.tsv" 2>&1); RC=$?
printf '%s\n' "$OUT" | sed 's/^/    /'
assert_exit "no skill is over its limit" 0 "$RC"
assert_grep_re "idd-edit stays at 0" '^idd-edit[[:space:]]+0$' "$(cat "$HERE/limits.tsv")"
assert_grep "GITHUB_REPO is never an environment name" 'False' "$(python3 -I -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import scan; print(scan.is_env("GITHUB_REPO"))' "$HERE")"
EXEMPT=$(python3 -I -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import scan; print(" ".join(sorted(scan.EXEMPT)))' "$HERE")
assert_eq "the exempt list is these five skills and no other" "idd-all idd-issue idd-list idd-update idd-verify" "$EXEMPT"

print_summary "cross-block-vars"
