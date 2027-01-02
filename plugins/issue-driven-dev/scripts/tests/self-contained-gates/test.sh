#!/usr/bin/env bash
# Test: the gates that once passed on an empty variable stop when run as written (#414).
#
# Each block below is cut out of its SKILL.md and run from a file in a NEW shell, the way the
# Bash tool runs it: no NUMBER, no GITHUB_REPO, no array from an earlier block. Run as written
# (placeholders not filled in) the block has to stop with a non-zero exit before its gate line;
# with the placeholders filled in it has to evaluate the gate. Before #414:
#   idd-implement Step 0.37      looped over an empty ISSUE_NUMBERS: zero lookups, exit 0
#   idd-all-chain Step 0.4.1     the same, over ROOT_ISSUES_SORTED
#   idd-all-chain Step 0.4.5     (( N_ROOTS > 10 )) with N_ROOTS empty is false: the cap passed
#   idd-diagnose  Step 0.5       stopped, but only because gh failed on an empty number
#   idd-comment   Step 2.5–4     the scratch directory with the collaborator list was removed when
#                                the call that made it ended; the verify and post blocks could not read it
# and the blocks that look up the commits of an issue, which have to know its repository (#993):
#   idd-close Step 1 and 1.6     an empty GITHUB_REPO would leave out the commits that say owner/repo#N
#   idd-update Step 3, idd-issue Step 4.8   the same; Step 4.8 also read the date of the umbrella from the
#                                repository of the clone
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"
SK="$PLUGIN/skills"

TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# A stand-in plugin root: the real shape check and reader, a lookup that answers "clear" for every issue.
ROOT="$TMP/root"; mkdir -p "$ROOT/scripts/lib" "$TMP/work"
cp "$PLUGIN/scripts/block-values.py" "$PLUGIN/scripts/clarity-gate.py" "$ROOT/scripts/"
cp "$PLUGIN/scripts/issue-ref.py" "$ROOT/scripts/"; cp "$PLUGIN/scripts/lib/issuerefs.py" "$ROOT/scripts/lib/"
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$ROOT/scripts/cloud-close-prep.sh"   # not a cloud session: it prints nothing
cp "$PLUGIN/scripts/lib/clarity.py" "$PLUGIN/scripts/lib/unattended-state.sh" "$ROOT/scripts/lib/"
cat > "$ROOT/scripts/check-existing-work.sh" <<'STUB'
#!/usr/bin/env bash
# args: --cwd DIR REPO N…  → {"issues":{"N":{"verdict":"clear","reason":"stub DIR REPO"}}}
[ "${1:-}" = "--cwd" ] || { echo "stub: no --cwd" >&2; exit 2; }
dir="${2}"; repo="${3}"; shift 3
printf '{"issues":{'; sep=""
for n in "$@"; do printf '%s"%s":{"verdict":"clear","reason":"stub %s %s"}' "$sep" "$n" "$dir" "$repo"; sep=","; done
printf '}}\n'
STUB
cat > "$ROOT/scripts/gh-egress.sh" <<'STUB'
#!/usr/bin/env bash
# records its arguments, one per line, and a copy of the body file
: > "$EGRESS_LOG"; prev=""
for a in "$@"; do printf '%s\n' "$a" >> "$EGRESS_LOG"; [ "$prev" = "--body-file" ] && cp "$a" "$EGRESS_LOG.body"; prev="$a"; done
STUB

# block <SKILL.md> <needle> → the first fenced bash block that contains the needle, written to $TMP/block.sh
block() {
  awk -v needle="$2" '/^[[:space:]]*```bash[[:space:]]*$/ { buf = ""; on = 1; next }
       on && /^[[:space:]]*```[[:space:]]*$/ { if (index(buf, needle)) { printf "%s", buf; found = 1; exit } on = 0; next }
       on { buf = buf $0 "\n" }
       END { exit found ? 0 : 1 }' "$1" > "$TMP/block.sh"
}
# run_block <shell> [sed expression…] → $OUT (both streams), $RC. gh is a function: it prints $GH_BODY.
run_block() {
  local sh="$1" e args=(); shift
  for e in "$@"; do args+=(-e "$e"); done
  { printf '%s\n' 'gh() { : > "$GH_CALLED"; cat "$GH_BODY"; return "${GH_RC:-0}"; }'
    [ -z "${PRE:-}" ] || printf '%s\n' "$PRE"   # lines put before the block: a stand-in for a command
    if [ "$#" -gt 0 ]; then sed "${args[@]}" "$TMP/block.sh"; else cat "$TMP/block.sh"; fi; } > "$TMP/run.sh"
  OUT=$(cd "$TMP/work" && env -u NUMBER -u GITHUB_REPO -u CWD -u ISSUE_NUMBERS -u ROOT_ISSUES_SORTED -u N_ROOTS \
        -u TAG_DIR -u COMMENT_BODY -u SCRUB_LEVEL -u MENTION_ATTESTED \
        CLAUDE_PLUGIN_ROOT="$ROOT" GH_BODY="${GHB:-$TMP/body}" GH_RC="${GHRC:-0}" EGRESS_LOG="$TMP/egress.log" GH_CALLED="$TMP/gh-called" TMPDIR="$TMP/scratch" "$sh" "$TMP/run.sh" 2>&1); RC=$?
}
printf 'An issue body with no clarity block.\n' > "$TMP/body"
mkdir -p "$TMP/scratch"
printf '%s\n' '[{"login":"alice","name":"A"},{"login":"bob","name":null}]' > "$TMP/collab.json"
printf 'Thanks @alice, see the note below.\n' > "$TMP/comment-ok.md"
printf 'Thanks @mallory.\n' > "$TMP/comment-stranger.md"
printf 'No mention here.\n' > "$TMP/comment-plain.md"
printf 'Thanks @alice.\n\n\n' > "$TMP/comment-trailing.md"
mkdir -p "$TMP/it's here"; printf 'Plain, from a folder whose name has a quote.\n' > "$TMP/it's here/comment.md"
: > "$TMP/comment-empty.md"
FILL_N="s|'<N>'|'42'|g"; FILL_REPO="s|'<OWNER/REPO>'|'o/r'|g"; FILL_CWD="s|'<CWD>'|'$TMP/work'|g"

# spec-example: skill-block-values / the six blocks in a new shell
# spec-example: skill-block-values / what is posted
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || { echo "SKIP: $sh is not installed" >&2; continue; }

  echo "A. idd-diagnose Step 0.5 ($sh)"
  require "A0 the block was found" block "$SK/idd-diagnose/SKILL.md" "clarity-gate.py"
  run_block "$sh"
  assert_true "A1 as written → stops (exit $RC)" "[ $RC -ne 0 ]"
  refute_grep "A2 … without a verdict of proceed" "VERDICT=proceed" "$OUT"
  assert_grep "A3 … and says a value was not filled in" "not filled in" "$OUT"
  run_block "$sh" "$FILL_N" "$FILL_REPO" "$FILL_CWD"
  assert_exit "A4 filled in → the gate is evaluated and goes on" 0 "$RC"
  assert_grep "A5 … for that issue" "clarity #42: VERDICT=proceed" "$OUT"

  echo "B. idd-implement Step 0.37 ($sh)"
  require "B0 the block was found" block "$SK/idd-implement/SKILL.md" "check-existing-work.sh"
  run_block "$sh"
  assert_true "B1 as written → stops (exit $RC)" "[ $RC -ne 0 ]"
  refute_grep "B2 … and prints no verdict" "verdict=" "$OUT"
  run_block "$sh" "s|'<N …>'|'5 6'|g" "$FILL_REPO" "$FILL_CWD"
  assert_exit "B3 filled in → the lookup runs" 0 "$RC"
  assert_grep "B4 … for the first issue" "#5 verdict=clear" "$OUT"
  assert_grep "B5 … and the second" "#6 verdict=clear" "$OUT"
  assert_grep "B6 … with the directory and repo of the block" "stub $TMP/work o/r" "$OUT"
  run_block "$sh" "s|'<N …>'|''|g" "$FILL_REPO" "$FILL_CWD"
  assert_true "B7 an empty list → stops, it is not a check that found nothing (exit $RC)" "[ $RC -ne 0 ]"

  echo "C. idd-all-chain Step 0.4.1 ($sh)"
  require "C0 the block was found" block "$SK/idd-all-chain/SKILL.md" "check-existing-work.sh"
  run_block "$sh"
  assert_true "C1 as written → stops (exit $RC)" "[ $RC -ne 0 ]"
  refute_grep "C2 … and prints no verdict" "verdict=" "$OUT"
  run_block "$sh" "s|'<N …>'|'3 9'|g" "$FILL_REPO" "$FILL_CWD"
  assert_exit "C3 filled in → the lookup runs" 0 "$RC"
  assert_grep "C4 … for every root" "#9 verdict=clear" "$OUT"

  echo "D. idd-all-chain Step 0.4.5 ($sh)"
  require "D0 the block was found" block "$SK/idd-all-chain/SKILL.md" "CHAIN_MAX_ISSUES=10"
  run_block "$sh"
  assert_true "D1 as written → stops (exit $RC)" "[ $RC -ne 0 ]"
  assert_grep "D2 … because a value was not filled in, not because of the cap" "not filled in" "$OUT"
  run_block "$sh" "s|'<N …>'|'1 2 3 4 5 6 7 8 9 10 11'|g"
  assert_true "D3 eleven roots → refused (exit $RC)" "[ $RC -ne 0 ]"
  assert_grep "D4 … with the count" "11 roots exceeds" "$OUT"
  assert_grep "D5 … and the roots listed for the batch path" "#1 #2 #3" "$OUT"
  run_block "$sh" "s|'<N …>'|'1 2 3 4 5 6 7 8 9 10'|g"
  assert_exit "D6 ten roots → passes" 0 "$RC"
  run_block "$sh" "s|'<N …>'|'7'|g"
  assert_exit "D7 one root → passes" 0 "$RC"

  echo "E. idd-comment Step 2.5: the collaborator list ($sh)"
  GHB="$TMP/collab.json"
  require "E0 the block was found" block "$SK/idd-comment/SKILL.md" "Step 2 — 抓清單"
  run_block "$sh"
  assert_true "E1 as written → stops (exit $RC)" "[ $RC -ne 0 ]"
  run_block "$sh" "$FILL_REPO"
  assert_exit "E2 filled in → 0" 0 "$RC"
  assert_grep "E3 … and the list is printed, where whoever resolves a mention can read it" "alice" "$OUT"

  echo "F. idd-comment Step 3.5–4: verify the mentions and post, in one call ($sh)"
  require "F0 the block was found" block "$SK/idd-comment/SKILL.md" "MENTION_ATTESTED="
  assert_grep "F0b the same block posts" 'gh-egress.sh" comment' "$(cat "$TMP/block.sh")"
  rm -f "$TMP/egress.log" "$TMP/egress.log.body"
  run_block "$sh"
  assert_true "F1 as written → stops (exit $RC)" "[ $RC -ne 0 ]"
  assert_grep "F2 … because a value was not filled in" "not filled in" "$OUT"
  assert_file_absent "F3 … and nothing was posted" "$TMP/egress.log"
  post() { run_block "$sh" "$FILL_N" "$FILL_REPO" "s|'<SCRUB>'|'warn'|g" "s|'<FILE>'|'$1'|g"; }
  post "$TMP/comment-ok.md"
  assert_exit "F4 filled in, a mention of a collaborator → posted" 0 "$RC"
  LOG=$(cat "$TMP/egress.log" 2>/dev/null | tr '\n' ' ')
  assert_grep "F5 … to that issue and repo" "comment 42 --repo o/r" "$LOG"
  assert_grep "F6 … with the level of the block" "--scrub-attested warn" "$LOG"
  assert_grep "F7 … with the verified login attested" "--mention-attested=alice" "$LOG"
  assert_eq "F8 … and the body that was written to the file" "Thanks @alice, see the note below." "$(cat "$TMP/egress.log.body" 2>/dev/null)"
  assert_eq "F9 the scratch directory is gone when the call ends" "" "$(ls "$TMP/scratch")"
  rm -f "$TMP/egress.log" "$TMP/egress.log.body"
  post "$TMP/comment-plain.md"
  assert_exit "F10 no mention → posted" 0 "$RC"
  refute_grep "F11 … without the mention flag" "--mention-attested" "$(cat "$TMP/egress.log" 2>/dev/null)"
  rm -f "$TMP/egress.log" "$TMP/gh-called"; GHB="$TMP/no-such-list"
  post "$TMP/comment-plain.md"
  assert_exit "F11b no mention and a list that cannot be read → still posted" 0 "$RC"
  assert_file_absent "F11c … the list is not fetched when there is nothing to verify" "$TMP/gh-called"
  GHB="$TMP/collab.json"
  run_block "$sh" "$FILL_N" "$FILL_REPO" "s|'<FILE>'|'$TMP/comment-plain.md'|g"
  assert_true "F11d the privacy level left as the placeholder → stops (exit $RC)" "[ $RC -ne 0 ]"
  assert_grep "F11e … by the shape check, before anything else" "scrub was not filled in" "$OUT"
  rm -f "$TMP/egress.log" "$TMP/egress.log.body"
  post "$TMP/comment-stranger.md"
  assert_true "F12 a mention of someone not in the list → stops (exit $RC)" "[ $RC -ne 0 ]"
  assert_file_absent "F13 … and nothing was posted" "$TMP/egress.log"
  post "$TMP/comment-empty.md"
  assert_true "F14 an empty body file → stops (exit $RC)" "[ $RC -ne 0 ]"
  assert_file_absent "F15 … and nothing was posted" "$TMP/egress.log"
  post "$TMP/no-such-file.md"
  assert_true "F16 a body file that is not there → stops (exit $RC)" "[ $RC -ne 0 ]"
  GHB="$TMP/no-such-list"
  post "$TMP/comment-ok.md"
  assert_true "F17 the collaborator list cannot be read → a mention is not verified, stops (exit $RC)" "[ $RC -ne 0 ]"
  assert_file_absent "F18 … and nothing was posted" "$TMP/egress.log"
  # PR #854 review: a list read only in part (one page, then a failure) verifies nothing
  GHB="$TMP/collab.json"; GHRC=1
  post "$TMP/comment-ok.md"
  assert_true "F19 the list's read fails after a page that names the account → stops (exit $RC)" "[ $RC -ne 0 ]"
  assert_file_absent "F20 … and nothing was posted" "$TMP/egress.log"
  unset GHRC
  # the file is posted as it was written, byte for byte, or not at all
  post "$TMP/comment-trailing.md"
  assert_exit "F21 a body that ends in blank lines → posted" 0 "$RC"
  assert_true "F22 … byte for byte, its last line ends included" "cmp -s '$TMP/comment-trailing.md' '$TMP/egress.log.body'"
  rm -f "$TMP/egress.log" "$TMP/egress.log.body"
  PRE='cp() { head -c 5 "$1" > "$2"; return 1; }'
  post "$TMP/comment-ok.md"
  assert_true "F23 the copy into the scratch directory fails part of the way → stops (exit $RC)" "[ $RC -ne 0 ]"
  assert_file_absent "F24 … and nothing was posted" "$TMP/egress.log"
  unset PRE
  # a value that holds a single quote is written with '\'' inside the quotes (references/self-contained-blocks.md)
  run_block "$sh" "$FILL_N" "$FILL_REPO" "s|'<SCRUB>'|'warn'|g" "s|'<FILE>'|'$TMP/it'\\\\''s here/comment.md'|g"
  assert_exit "F25 a file path with a single quote, written as the reference says → posted" 0 "$RC"
  assert_grep "F26 … the file that was meant" "from a folder whose name has a quote" "$(cat "$TMP/egress.log.body" 2>/dev/null)"
  rm -f "$TMP/egress.log" "$TMP/egress.log.body"
  unset GHB

  # git is a function here: it writes down what it was called with
  PRE="git() { printf '%s\n' \"\$*\" >> '$TMP/git.log'; }"
  WANT=$(python3 -I "$PLUGIN/scripts/issue-ref.py" --repo o/r 42 2>/dev/null)   # finds #42 and o/r#42
  # commits <letter> <label> <skill> <a line of the block> [the line the block is cut off after]
  commits() {
    echo "$1. $2: the commits of the issue ($sh)"
    require "${1}0 the block was found" block "$SK/$3/SKILL.md" "$4"
    if [ -n "${5:-}" ]; then   # what follows is pseudo-code
      awk -v end="$5" '{ print } $0 == end { exit }' "$TMP/block.sh" > "$TMP/cut.sh" && mv "$TMP/cut.sh" "$TMP/block.sh"
    fi
    rm -f "$TMP/git.log"
    run_block "$sh"
    assert_true "${1}1 as written → stops (exit $RC)" "[ $RC -ne 0 ]"
    assert_grep "${1}2 … because a value was not filled in" "repo was not filled in" "$OUT"
    assert_file_absent "${1}3 … and no history was searched" "$TMP/git.log"
    run_block "$sh" "$FILL_N" "s|'<OWNER/REPO>'|'ghe.example.com/o/r'|g"
    assert_grep "${1}4 with a host in front of the repository → stops and says so" "repo is not owner/name" "$OUT"
    assert_file_absent "${1}5 … and no history was searched" "$TMP/git.log"
    run_block "$sh" "$FILL_N" "$FILL_REPO"
    assert_exit "${1}6 filled in → runs" 0 "$RC"
    assert_grep "${1}7 … and searches for #42 and o/r#42" "--grep=${WANT:-no pattern}" "$(cat "$TMP/git.log" 2>/dev/null)"
  }
  commits G "idd-close Step 1" idd-close 'the commits of #$NUMBER were not checked'
  commits H "idd-close Step 1.6" idd-close '# >>> issue-commits' '# <<< issue-commits'
  commits I "idd-update Step 3" idd-update 'scripts/issue-ref.py"'
  commits J "idd-issue Step 4.8" idd-issue 'scripts/issue-ref.py"'
  PRE="$PRE"$'\n'"gh() { printf '%s\n' \"\$*\" > '$TMP/gh.log'; return \"\$GH_RC\"; }"   # an answer without a date
  for GHRC in 1 0; do
    rm -f "$TMP/git.log" "$TMP/gh.log"
    run_block "$sh" "$FILL_N" "$FILL_REPO"
    assert_grep "J8 the date is read from the repository of the issue" "issue view 42 --repo o/r" "$(cat "$TMP/gh.log" 2>/dev/null)"
    assert_true "J9 no date (gh exits $GHRC) → stops (exit $RC)" "[ $RC -ne 0 ]"
    assert_file_absent "J10 … and no history was searched" "$TMP/git.log"
  done
  unset PRE GHRC
done

print_summary "self-contained-gates"
