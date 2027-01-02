#!/usr/bin/env bash
# Test: no shell reads the text of a pull request that idd-implement or a person opens (#1027).
#
# WHY THIS EXISTS
#
# idd-implement Step 5.5 and the template of references/pr-flow.md had the summary written straight into an unquoted
# here-document. The shell ran the code spans and $( … ) in it, and the pull request came without those words. #892 had
# repaired the same in idd-all Phase 5 (tested in tests/cloud-session).
#
# Both blocks are cut out of the text and run as they are written, in a new shell each time: real git with a local bare
# origin, a stand-in gh, and a stand-in gh-egress.sh that keeps the title and the body it was given. Every row runs in
# the bash on PATH and in zsh, and in the /bin/bash 3.2 of macOS where it is there. Without a bash 3.2, one check at the
# end holds the form that 3.2 cannot read out of the two blocks.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
TMP=$(git_fixture_mktemp) || exit 1
IMPL="$PLUGIN/skills/idd-implement/SKILL.md"; FLOW="$PLUGIN/references/pr-flow.md"
unset CLAUDE_CODE_REMOTE

mkdir -p "$TMP/bin" "$TMP/plugin/scripts"
cp "$PLUGIN/scripts/block-values.py" "$TMP/plugin/scripts/"
cat > "$TMP/plugin/scripts/gh-egress.sh" <<'STUB'
#!/usr/bin/env bash
# keeps what it was given: the other arguments on one line, the title, and the body byte for byte
d="$CASE/sent"; mkdir "$d" || exit 9
line="${1}"; shift
while [ $# -gt 0 ]; do
  case "${1}" in
    --title) printf '%s' "${2}" > "$d/title" ;;
    --body) printf '%s\n' "${2}" > "$d/body" ;;
    --body-file) cp "${2}" "$d/body" ;;
    *) line="$line ${1} ${2}" ;;
  esac
  shift 2
done
printf '%s\n' "$line" > "$d/args"
[ ! -e "$CASE/refuse" ] || { echo "REFUSED" >&2; exit 11; }
echo "opened"
STUB
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
# the title of issue N is the file title-N of the case; the default branch is main. What is not there cannot be read, and
# gh prints the error body on stdout then
echo "gh $*" >> "$CASE/gh.log"
lost() { echo '{"message":"Not Found"}'; echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
case "$*" in
  "api repos/o/r --jq .default_branch") [ ! -e "$CASE/no-default" ] || lost; echo main ;;
  "api repos/o/r/issues/"*" --jq .title") n="${2##*/}"; [ -f "$CASE/title-$n" ] || lost; cat "$CASE/title-$n" ;;
  "pr list "*) [ ! -f "$CASE/open-pr" ] || cat "$CASE/open-pr" ;;
  *) echo "the stand-in gh does not know: $*" >&2; exit 1 ;;
esac
STUB
chmod 755 "$TMP/bin/gh"

cat > "$TMP/fill.py" <<'PY'
# fill.py <file> <text inside the block> <out> [<mark> <value> …]: the first bash block of the file that holds the text,
# with each mark, which has to be there once, replaced. @PATH as a value is the text of that file.
import re, sys
source, needle, out = sys.argv[1:4]
found = [b for b in re.findall(r"(?ms)^```bash\n(.*?)^```", open(source, encoding="utf-8").read()) if needle in b]
if not found:
    sys.exit("no bash block holds " + needle)
block, marks = found[0], sys.argv[4:]
for mark, value in zip(marks[::2], marks[1::2]):
    if block.count(mark) != 1:
        sys.exit("the block does not hold this once: " + mark)
    block = block.replace(mark, open(value[1:], encoding="utf-8").read().rstrip("\n") if value.startswith("@") else value)
open(out, "w", encoding="utf-8").write(block)
PY

# What a model, a person or the author of an issue may write. Each line has something a shell would run, replace or end at.
cat > "$TMP/summary.md" <<'TEXT'
- `touch ran1` replaces "$(touch ran2)", ${HOME} and $PATH; it doesn't touch \`x\` or C:\new\ (one parenthesis
 # like a comment, '\'' and $'x' and !! and %s and a [b] * ? ~
EOF
- 修正 100% of `$N`, {braces} and <angle brackets>
$(touch ran3
`
TEXT
{ cat "$TMP/summary.md"; echo IDD_PR_TEXT; echo "the line above ends a here-document elsewhere"; } > "$TMP/summary-file.md"
printf '%s\n' '**PASS**: `touch ran4` and $(touch ran5), see it'"'"'s comment' > "$TMP/verification.md"
printf '%s\n' '#8 `touch ran6` $(touch ran7)' > "$TMP/related.md"
TITLE34='Crash in `touch ran8` of $(touch ran9), "x" isn'"'"'t ${HOME} or C:\new\t (half'

SHELLS="bash"
[ -x /bin/bash ] && [ "$(/bin/bash -c 'printf %s "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"')" = 3.2 ] && SHELLS="bash /bin/bash"
[ "$SHELLS" = bash ] && echo "SKIP: /bin/bash is not bash 3.2 here; the rows for bash run with the bash on PATH ($(bash -c 'echo "$BASH_VERSION"'))" >&2
command -v zsh > /dev/null 2>&1 && SHELLS="$SHELLS zsh"

SEQ=0
new() { # branch → a case: $CASE, its origin $O with one commit on main, and the clone $C on that branch with a commit more
  SEQ=$((SEQ + 1)); export CASE="$TMP/case $SEQ"; C="$CASE/clone"; O="$CASE/origin.git"   # a space in every path
  mkdir -p "$CASE/elsewhere"
  git_fixture_init "$O" --bare -b main; git_fixture_init "$C" -b main
  git -C "$C" commit -q --allow-empty -m "base"; git -C "$C" remote add origin "$O"; git -C "$C" push -q origin main
  [ "$1" = main ] || git -C "$C" checkout -q --no-track -b "$1"
  git -C "$C" commit -q --allow-empty -m "feat: x (#34)"
  printf '%s\n' "$TITLE34" > "$CASE/title-34"; printf 'EOF\n' > "$CASE/title-36"; printf 'IDD_PR_TEXT `touch ran0`\n' > "$CASE/title-38"
  cp "$TMP/summary-file.md" "$CASE/summary.md"
}
run() { # block directory → $RC, $OUT (both streams)
  local f=""; [ "$SH_" != zsh ] || f=-f   # without it zsh reads ~/.zshenv, which can put the real gh before the stand-in
  OUT=$(cd "$2" && env -u NUMBER -u ISSUES -u CWD -u SUMMARY_FILE -u PR_TITLE PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$TMP/plugin" \
    "$SH_" $f "$1" 2>&1); RC=$?
}
# the values of Step 5.5, each of which a row may change
defaults() { V_CALLER=no; V_PATH=pr; V_ISSUES=34; V_FILE="$CASE/summary.md"; }
impl() { # Step 5.5 with these values, run in a folder that is not the clone
  python3 -I "$TMP/fill.py" "$IMPL" 'PR_BY_CALLER=""' "$CASE/block.sh" 'PR_BY_CALLER=""' "PR_BY_CALLER=\"$V_CALLER\"" \
    'PATH_CHOICE=""' "PATH_CHOICE=\"$V_PATH\"" "'<N …>'" "'$V_ISSUES'" "'<OWNER/REPO>'" "'o/r'" "'<CWD>'" "'$C'" \
    "'<FILE>'" "'$V_FILE'" "'<SCRUB>'" "'warn'" 2> "$CASE/fill" || { RC="not filled in"; OUT=$(cat "$CASE/fill"); return; }
  run "$CASE/block.sh" "$CASE/elsewhere"
}
flow() { # the template of pr-flow.md: summary verification related, run in the clone, as the text says
  python3 -I "$TMP/fill.py" "$FLOW" 'pr-create --title' "$CASE/block.sh" '{from issue title + diagnosis Strategy}' "$1" \
    '{verify report summary — link to the verify comment of the issue}' "$2" '{follow-up issues, if any}' "$3" 2> "$CASE/fill" \
    || { RC="not filled in"; OUT=$(cat "$CASE/fill"); return; }
  N=34 BRANCH=$(git -C "$C" branch --show-current) GITHUB_REPO=o/r DEFAULT_BRANCH=main COMMIT_COUNT=1 SCRUB_LEVEL=warn
  export N BRANCH GITHUB_REPO DEFAULT_BRANCH COMMIT_COUNT SCRUB_LEVEL
  run "$CASE/block.sh" "$C"; unset N BRANCH GITHUB_REPO DEFAULT_BRANCH COMMIT_COUNT SCRUB_LEVEL
}
ran() { find "$CASE" -name 'ran[0-9]*' | wc -l | tr -d ' '; }
on_origin() { git -C "$O" for-each-ref --format='%(refname)' | tr '\n' ' '; }   # every ref, a tag too
MAIN="refs/heads/main "
sent() { if [ -e "$CASE/sent/$1" ]; then cat "$CASE/sent/$1"; else echo "nothing was sent"; fi; }
stopped() { # label text-of-the-reason: it stopped with that reason, before any push, and no pull request was opened
  assert_eq "$1: stops, nothing pushed, no pull request" "1|$MAIN|nothing was sent" "$RC|$(on_origin)|$(sent args)"
  assert_grep "… and says why" "$2" "$OUT"
}

cat > "$TMP/body.py" <<'PY'
# body.py <impl|flow> <refs> <cluster rows file or -> <text files …>: the body a pull request has to have
import sys
kind, refs, rows = sys.argv[1:4]
texts = [open(p, encoding="utf-8").read().rstrip("\n") for p in sys.argv[4:]]
cluster = "" if rows == "-" else (
    "## Cluster\n\nThis PR addresses:\n" + open(rows, encoding="utf-8").read() +
    "\n(Full closing summary remains per-issue; manual /idd-close after merge writes\n"
    "the closing comment for each issue in the cluster.)\n\n")
head = "Refs %s\n\n%s## Summary\n%s\n\n" % (refs, cluster, texts[0])
gate = "run /idd-close to finalize this issue (manual gate + closing summary; no auto-close trailer)"
never = "**Do NOT add a GitHub close trailer** (Closes/Fixes/Resolves) — IDD discipline requires"
if kind == "impl":
    out = head + ("## Checklist\n- [x] Diagnose\n- [x] Implement (1 commits)\n- [ ] Verify (run /idd-verify %s)\n"
                  "- [x] **Verify-gated**: post-verify PASS = ready to merge → after merge, %s\n\n---\n"
                  "Generated by /idd-implement on PR path. %s manual /idd-close after merge to enforce checklist gate + closing summary.\n"
                  % (refs, gate, never))
else:
    out = head + ("## Verification\n%s\n\n## Checklist\n- [x] Diagnose\n- [x] Implement (1 commits)\n- [x] Verify\n"
                  "- [x] **Verify-gated**: verify PASS — ready to merge → after merge, %s\n\n## Related\n%s\n\n---\n"
                  "Generated by IDD. %s /idd-close after merge (by hand, or by /idd-all's close stage) to enforce checklist gate + closing summary.\n"
                  % (texts[1], gate, texts[2], never))
sys.stdout.write(out)
PY
body_is() { # label, then the arguments of body.py
  local l="$1"; shift
  python3 -I "$TMP/body.py" "$@" > "$CASE/want"
  sent body > "$CASE/got"
  if cmp -s "$CASE/want" "$CASE/got"; then pass "$l"; else fail "$l" "$(diff "$CASE/want" "$CASE/got")"; fi
}

for SH_ in $SHELLS; do
  echo "$SH_: the texts"
  # spectra-scenario: gh-egress-call-sites / A summary and an issue title hold what a shell would run / the texts reach the pull request as they were written
  new idd/34-x; defaults; impl
  assert_eq "$SH_, Step 5.5, a summary and a title full of code: the pull request is opened ($OUT)" 0 "$RC"
  assert_eq "$SH_, … nothing in them ran" 0 "$(ran)"
  assert_eq "$SH_, … the title is that of the issue" "$TITLE34" "$(sent title)"
  body_is "$SH_, … the body holds the summary character for character, and the other lines as before" impl "#34" - "$CASE/summary.md"
  assert_eq "$SH_, … against main, from the branch, at the level that was filled in" \
    "pr-create --base main --head idd/34-x --repo o/r --scrub-attested warn" "$(sent args)"
  new idd/34-x; flow "@$TMP/summary.md" "@$TMP/verification.md" "@$TMP/related.md"
  assert_eq "$SH_, pr-flow.md, three texts full of code: the pull request is opened ($OUT)" 0 "$RC"
  assert_eq "$SH_, … nothing in them ran" 0 "$(ran)"
  assert_eq "$SH_, … the title is that of the issue" "$TITLE34" "$(sent title)"
  body_is "$SH_, … the body holds the three texts character for character" flow "#34" - "$TMP/summary.md" "$TMP/verification.md" "$TMP/related.md"
  assert_eq "$SH_, … the branch is on origin" "refs/heads/idd/34-x $MAIN" "$(on_origin)"

  echo "$SH_: a text nobody wrote"
  # spectra-scenario: gh-egress-call-sites / A text that nobody wrote / a text that is missing stops before the push
  new idd/34-x; python3 -I "$TMP/fill.py" "$IMPL" 'PR_BY_CALLER=""' "$CASE/block.sh"; run "$CASE/block.sh" "$CASE/elsewhere"
  stopped "$SH_, Step 5.5 as it is written" "set PR_BY_CALLER to yes or no"
  assert_file_absent "$SH_, … and GitHub is not asked anything" "$CASE/gh.log"
  new idd/34-x; defaults; V_FILE="<FILE>"; impl; stopped "$SH_, Step 5.5, the summary left as '<FILE>'" "file was not filled in"
  new idd/34-x; defaults; V_FILE="$CASE/no-such-file"; impl; stopped "$SH_, Step 5.5, a file that is not there" "file is not a file that exists"
  new idd/34-x; defaults; : > "$CASE/summary.md"; impl; stopped "$SH_, Step 5.5, an empty file" "file is an empty file"
  new idd/34-x; defaults; printf ' \n\t\n\n' > "$CASE/summary.md"; impl; stopped "$SH_, Step 5.5, a file of blanks" "is blank"
  new idd/34-x; defaults; printf '{from issue title + Implementation Plan}\n' > "$CASE/summary.md"; impl
  stopped "$SH_, Step 5.5, a file with the text of a template" "template"
  new idd/34-x; flow "{from issue title + diagnosis Strategy}" "@$TMP/verification.md" "@$TMP/related.md"
  stopped "$SH_, pr-flow.md, the summary as it is in the template" "summary"
  new idd/34-x; flow "@$TMP/summary.md" "{verify report summary — link to the verify comment of the issue}" "@$TMP/related.md"
  stopped "$SH_, pr-flow.md, the verification as it is in the template" "verification"
  new idd/34-x; flow "@$TMP/summary.md" "@$TMP/verification.md" "{follow-up issues, if any}"
  stopped "$SH_, pr-flow.md, the related issues as they are in the template" "related"
  new idd/34-x; flow "  " "@$TMP/verification.md" "@$TMP/related.md"; stopped "$SH_, pr-flow.md, a summary of blanks" "summary"

  echo "$SH_: the issues"
  # spectra-scenario: gh-egress-call-sites / A cluster of three issues / the title and the first lines of the pull request
  new idd/cluster-sanitizer; defaults; V_ISSUES="34 36 38"; impl
  assert_eq "$SH_, three issues: one pull request ($OUT)" 0 "$RC"
  assert_eq "$SH_, … nothing in the titles ran" 0 "$(ran)"
  assert_eq "$SH_, … its title names them" "cluster: sanitizer (#34 #36 #38)" "$(sent title)"
  { printf -- '- Refs #34 — %s\n' "$TITLE34"; printf -- '- Refs #36 — EOF\n- Refs #38 — IDD_PR_TEXT `touch ran0`\n'; } > "$CASE/rows"
  body_is "$SH_, … its body names all in the first line, and has a Refs line with the title of each" impl "#34 #36 #38" "$CASE/rows" "$CASE/summary.md"
  new idd/34-x; defaults; V_ISSUES="34 34"; impl
  assert_eq "$SH_, the same issue twice is one issue" "0|$TITLE34" "$RC|$(sent title)"
  new idd/cluster-sanitizer; defaults; V_ISSUES="34 36 40"; impl; stopped "$SH_, the title of one of them cannot be read" "the title of #40"
  new idd/34-x; defaults; V_ISSUES="#34"; impl; stopped "$SH_, an issue with its #" "issues has an entry"

  echo "$SH_: the branch and the push"
  # spectra-scenario: gh-egress-call-sites / The push is refused / which branch Step 5.5 pushes and when it stops
  new idd/34-x; defaults; git -C "$C" tag idd/34-x main; impl
  assert_eq "$SH_, a tag with the name of the branch: the branch is pushed, the tag is not ($OUT)" \
    "0|refs/heads/idd/34-x $MAIN|$(git -C "$C" rev-parse refs/heads/idd/34-x)" "$RC|$(on_origin)|$(git -C "$O" rev-parse refs/heads/idd/34-x)"
  new main; defaults; impl; stopped "$SH_, on the default branch" "needs a feature branch"
  assert_eq "$SH_, … which did not move on origin" "$(git -C "$C" rev-parse main~1)" "$(git -C "$O" rev-parse main)"
  for b in +main refs/heads/main; do
    new "$b"; defaults; impl; stopped "$SH_, on a branch with the name $b" "needs a feature branch"
    assert_eq "$SH_, … and main did not move on origin" "$(git -C "$C" rev-parse refs/heads/main)" "$(git -C "$O" rev-parse main)"
  done
  new idd/34-x; defaults; git -C "$C" checkout -q --detach; impl; stopped "$SH_, on a commit without a branch" "needs a feature branch"
  new idd/34-x; defaults; : > "$CASE/no-default"; impl; stopped "$SH_, the default branch cannot be read" "the default branch of o/r"
  new idd/34-x; defaults; git -C "$C" push -q origin main:refs/heads/idd/34-x
  git -C "$C" checkout -q --detach main; git -C "$C" commit -q --allow-empty -m "somebody else"; git -C "$C" push -q origin HEAD:refs/heads/idd/34-x
  THEIRS=$(git -C "$C" rev-parse HEAD); git -C "$C" checkout -q idd/34-x; impl
  assert_eq "$SH_, origin refuses the push: stops, no pull request, their commit stays" "1|nothing was sent|$THEIRS" \
    "$RC|$(sent args)|$(git -C "$O" rev-parse refs/heads/idd/34-x)"
  assert_grep "$SH_, … and it says so" "git push failed" "$OUT"
  flow "@$TMP/summary.md" "@$TMP/verification.md" "@$TMP/related.md"
  assert_eq "$SH_, pr-flow.md, origin refuses the push: stops, no pull request" "1|nothing was sent" "$RC|$(sent args)"
  new idd/34-x; defaults; echo 7 > "$CASE/open-pr"; impl
  assert_eq "$SH_, a pull request is open: ends with 0, nothing pushed, none opened" "0|$MAIN|nothing was sent" "$RC|$(on_origin)|$(sent args)"
  new idd/34-x; defaults; : > "$CASE/refuse"; impl
  assert_eq "$SH_, gh-egress.sh refuses the text: its exit code is that of the block" 11 "$RC"
  for v in yes:pr no:no-pr; do
    new idd/34-x; defaults; V_CALLER="${v%%:*}"; V_PATH="${v##*:}"; impl
    assert_eq "$SH_, --pr-by-caller $V_CALLER, path $V_PATH: ends with 0, nothing pushed" "0|$MAIN|nothing was sent" "$RC|$(on_origin)|$(sent args)"
    assert_file_absent "$SH_, … and GitHub is not asked anything" "$CASE/gh.log"
  done
  new idd/34-x; defaults; V_PATH=""; impl; stopped "$SH_, the path left empty" "set PATH_CHOICE to pr or no-pr"
  assert_eq "$SH_, no file is left behind" "" "$(ls "$TMPDIR")"
done

echo "the other here-documents"
cat > "$TMP/scan.py" <<'PY'
# Every line with a {…} for the model to fill in, inside an unquoted here-document of a skill, a reference or a rule
import glob, os, re, sys
for path in sorted(p for d in ("skills/*/SKILL.md", "references/*.md", "rules/*.md") for p in glob.glob(os.path.join(sys.argv[1], d))):
    lines = open(path, encoding="utf-8").read().split("\n")
    end = None
    for number, line in enumerate(lines, 1):
        if end is not None:
            if line.strip() == end:
                end = None
            elif re.search(r'(?<!\$)\{[^}"]*[^}]', line):
                print("%s:%d: %s" % (os.path.relpath(path, sys.argv[1]), number, line.strip()[:120]))
            continue
        m = re.search(r"(?<!<)<<-?\s*([A-Za-z_]\w*)", line)
        if m and m.group(1) in [x.strip() for x in lines[number:]]:
            end = m.group(1)
PY
mkdir -p "$TMP/scan/references"
printf 'X=$(cat <<EOF\n${A} and {what the model writes}\nEOF\n)\n' > "$TMP/scan/references/a.md"
assert_eq "the scan sees a text to fill in" "references/a.md:2: \${A} and {what the model writes}" "$(python3 -I "$TMP/scan.py" "$TMP/scan")"
assert_eq "no unquoted here-document has a text to fill in" "" "$(python3 -I "$TMP/scan.py" "$PLUGIN")"

echo "the form bash 3.2 cannot read"
python3 -I "$TMP/fill.py" "$IMPL" 'PR_BY_CALLER=""' "$TMP/impl.sh" && python3 -I "$TMP/fill.py" "$FLOW" 'pr-create --title' "$TMP/flow.sh"
assert_exit "the two blocks are there" 0 $?
for b in impl flow; do
  refute_output_grep "$b: no here-document inside a command substitution" '$(cat <<' "$TMP/$b.sh"
done

print_summary "pr-text-no-expansion"
