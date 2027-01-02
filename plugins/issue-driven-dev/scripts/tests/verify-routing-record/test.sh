#!/usr/bin/env bash
# verify-routing-record — idd-verify Step 5d hands one record of the round to `idd-route record` (#434).
#
# The block used to be an illustration: four shell functions no file defines, `<count>` placeholders that fail
# `bash -n`, a diff variable nothing sets, a version written in the text, and `2>/dev/null` over idd-route's own
# error. Each round the running model filled the values its own way.
#
# The skill marks the block with `# >>> routing-record` and `# <<< routing-record`; this suite runs that text as
# written, under bash and zsh (the shell of Claude Code's Bash tool), against a stand-in `gh` and a stand-in
# `idd-route` that records its arguments. The values come from scripts/routing-record.py.
#
# Not checked here: GitHub's own rendering of a report. The stand-in `gh` answers the markdown call with HTML
# written by hand in the shape GitHub draws a table.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-verify/SKILL.md"
REF="$PLUGIN/references/agent-routing.md"
HELPER="$PLUGIN/scripts/routing-record.py"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1
BLOCK="$WORK/block.sh"

echo "verify-routing-record: idd-verify Step 5d"

assert_eq "one '# >>> routing-record' line in the skill" 1 "$(grep -c '^# >>> routing-record$' "$SKILL")"
assert_eq "one '# <<< routing-record' line in the skill" 1 "$(grep -c '^# <<< routing-record$' "$SKILL")"
awk '/^# <<< routing-record$/{f=0} f{print} /^# >>> routing-record$/{f=1}' "$SKILL" > "$BLOCK"
require "the block is not empty" test -s "$BLOCK"
require "the block passes bash -n" bash -n "$BLOCK"
require "the helper exists" test -f "$HELPER"

# The names nothing defines, and the line counts, are gone from the skill and from the reference.
for f in "$SKILL" "$REF"; do
  n=$(basename "$(dirname "$f")")/$(basename "$f")
  for name in detect_agent_from_commits count_round_trips parse_complexity_from_diagnosis detect_signals estimate_scope_loc VERIFIED_DIFF; do
    refute "$n does not use $name" grep -qF -- "$name" "$f"
  done
  refute "$n does not count findings with grep -c" grep -qE 'grep -c "?(Blocking|MEDIUM|LOW)' "$f"
  refute "$n does not write a version after idd-verify-" grep -qE 'idd-verify-[0-9]+\.[0-9]+' "$f"
done
refute "the block does not hide the helper's or idd-route's errors" grep -qE 'routing-record\.py.*2>|^ +--stats-file.*2>|idd-route record' "$BLOCK"
require "the reference names the helper" grep -qF 'scripts/routing-record.py' "$REF"

# --- stand-ins ----------------------------------------------------------------
STUB="$WORK/bin"; mkdir -p "$STUB"
cat > "$STUB/gh" <<'GH'
#!/usr/bin/env bash
# The four calls the helper may make; anything else fails loudly.
printf '%s\n' "$*" >> "$GH_LOG"
[ "$1" = api ] || { echo "unknown gh call: $*" >&2; exit 1; }
case " $* " in
  *" markdown "*)
    [ "${GH_MD_FAIL:-0}" = 1 ] && { echo "gh: HTTP 502" >&2; exit 1; }
    cat "$GH_HTML"; exit 0 ;;
  *" user "*) [ "${GH_USER_FAIL:-0}" = 1 ] && { echo "gh: HTTP 502" >&2; exit 1; }; echo "runner"; exit 0 ;;
  *" repos/owner/repo/collaborators/reader/permission "*) echo '{"permission":"read"}'; exit 0 ;;   # #1029
  *" repos/owner/repo/collaborators/"*) echo "gh: HTTP 502" >&2; exit 1 ;;
  *"/issues/42/comments "*)
    case " $* " in *" repos/owner/repo/issues/42/comments "*) ;; *) echo "comments of another repository: $*" >&2; exit 1 ;; esac
    case " $* " in *" --paginate "*) ;; *) echo "comments read without --paginate" >&2; exit 1 ;; esac
    [ "${GH_COMMENTS_FAIL:-0}" = 1 ] && { echo "gh: HTTP 502" >&2; exit 1; }
    cat "$GH_COMMENTS"; exit 0 ;;
esac
echo "unknown gh call: $*" >&2; exit 1
GH
cat > "$STUB/idd-route" <<'ROUTE'
#!/usr/bin/env bash
# One argument a line, so an empty value shows as an empty line.
printf '%s\n' "$@" >> "$ROUTE_LOG"
[ "${ROUTE_FAIL:-0}" = 1 ] && { echo "Error: the stats file is not writable" >&2; exit 1; }
exit 0
ROUTE
chmod +x "$STUB/gh" "$STUB/idd-route"

# --- fixtures -----------------------------------------------------------------
C="$WORK/repo"; git_fixture_init "$C" -b main
echo base > "$C/base.txt"; git -C "$C" add -A; git -C "$C" commit -q -m base
V="$WORK/round"; mkdir -p "$V"
# Two files. Four changed lines in the first (one removed line reads `-- old`, one added line reads `++ new`,
# which a pattern on the first two characters does not count), two in the second: 6.
cat > "$V/diff.patch" <<'DIFF'
diff --git a/one.sql b/one.sql
index 1111111..2222222 100644
--- a/one.sql
+++ b/one.sql
@@ -1,4 +1,4 @@
 select 1;
--- old
-select 2;
+++ new
+select 3;
 select 4;
diff --git a/two.txt b/two.txt
index 3333333..4444444 100644
--- a/two.txt
+++ b/two.txt
@@ -1 +1 @@
-a
+b
DIFF
printf '## Verify: #42\n' > "$V/master.md"
# What GitHub draws for a report with six findings. A paragraph and a table of another kind also say Blocking,
# MEDIUM and LOW: counting lines with those words gives other numbers.
write_html() { # <file> <rows of the findings table>
  cat > "$1" <<HTML
<h2>Verify: #42</h2>
<p><strong>FAIL</strong> — 1 blocking, 1 in-scope fix, 2 follow-up, 1 rejected</p>
<p>Blocking the merge is row 1. A MEDIUM row and a LOW row follow. Blocking, again.</p>
<table><thead><tr><th>#</th><th>Severity</th><th>Finding</th><th>Source</th><th>Action</th></tr></thead>
<tbody>
$2
</tbody></table>
<table><thead><tr><th>Lens</th><th>Result</th></tr></thead><tbody><tr><td>logic</td><td>no LOW finding left out</td></tr></tbody></table>
HTML
}
row() { printf '<tr><td>%s</td><td>%s</td><td>%s</td><td>agents:logic</td><td>%s</td></tr>\n' "$1" "$2" "finding $1" "$3"; }
ROWS="$(row 1 P1 Blocking)$(row 2 P2 Follow-up)$(row 3 'LOW (one reviewer says MEDIUM)' 'In-scope fix')$(row 4 HIGH Follow-up)$(row 5 HIGH Rejected)$(row 6 INFO 'Needs decision')"
write_html "$WORK/report.html" "$ROWS"

DIAG='## Diagnosis\n\n### Type\nbug\n\n### Complexity\nPlan — two files and a decision\n\n### Risks\nnone'
comments() { # <file> <jq array of extra comment objects>
  jq -cn --arg d "$(printf "$DIAG")" --argjson more "$2" '
    [{body: "first words", author_association: "NONE", login: "visitor"},
     {body: $d, author_association: "OWNER", login: "maintainer"},
     {body: "<!-- idd:comment type=verify -->\n## Verify: #42\n\nround one", author_association: "OWNER", login: "maintainer"},
     {body: "## Verify (via PR #50)\n**Result**: FAIL", author_association: "OWNER", login: "maintainer"},
     {body: "## Verify plan\n\nnot a report", author_association: "OWNER", login: "maintainer"},
     {body: "## Verify: #42\n\nposted by a visitor", author_association: "NONE", login: "visitor"},
     {body: "## Verify (via PR #51)\nposted by a visitor", author_association: "CONTRIBUTOR", login: "someone"},
     {body: "We should verify this.\n\n## Verify: #42 is how a report starts", author_association: "OWNER", login: "maintainer"},
     {body: "## Diagnosis\n\n### Complexity\nSimple", author_association: "MEMBER", login: "reader"},
     {body: "## Verify: #420\n\nanother issue", author_association: "OWNER", login: "maintainer"}] + $more' > "$1"
}
comments "$WORK/comments.json" '[{"body":"## Verify: #42\n\nround three","author_association":"OWNER","login":"maintainer"}]'
VERSION=$(jq -r .version "$PLUGIN/.claude-plugin/plugin.json")

# run_block <shell> — runs the block as written. AGENT and SIGNALS are what the running session sets.
run_block() {
  local f=""; [ "$1" = zsh ] && f=-f
  : > "$WORK/gh.log"; : > "$WORK/route.log"
  ( cd "$C" && PATH="$STUB:$PATH" GH_LOG="$WORK/gh.log" ROUTE_LOG="$WORK/route.log" GH_HTML="${HTML:-$WORK/report.html}" \
      GH_COMMENTS="${COMMENTS:-$WORK/comments.json}" GH_MD_FAIL="${MD_FAIL:-0}" GH_COMMENTS_FAIL="${COMMENTS_FAIL:-0}" \
      ROUTE_FAIL="${ROUTE_FAIL:-0}" VERIFY_DIR="${DIR-$V}" NUMBER="${ISSUE-42}" GITHUB_REPO=owner/repo \
      ROUTE_AGENT="${AGENT-Claude-Opus-5-5}" ROUTE_SIGNALS="${SIGNALS-single_handler,multi_file}" CLAUDE_PLUGIN_ROOT="$PLUGIN" \
      "$1" $f "$BLOCK" ) > "$WORK/out.txt" 2> "$WORK/err.txt"
}
# value <flag> — the argument after <flag> in what idd-route was given ("(absent)" when the flag is not there)
value() { awk -v f="$1" 'p{print; found=1; exit} $0==f{p=1} END{if(!found) print "(absent)"}' "$WORK/route.log"; }
said() { cat "$WORK/out.txt" "$WORK/err.txt"; }

SHELLS="bash zsh"
require "zsh is installed (the block is checked under bash and zsh)" command -v zsh
command -v zsh >/dev/null 2>&1 || SHELLS="bash"

for sh in $SHELLS; do
  # spec-example: idd-verify-routing-record / what one round records
  run_block "$sh"
  assert_exit "$sh: the block exits 0" 0 $?
  refute_grep "$sh: no command is missing" "command not found" "$(said)"
  assert_eq "$sh: idd-route is given the record subcommand" record "$(sed -n 1p "$WORK/route.log")"
  assert_eq "$sh: agent, lower case, the version with a dot" claude-opus-5.5 "$(value --agent)"
  assert_eq "$sh: complexity from the latest trusted Diagnosis" Plan "$(value --complexity)"
  assert_eq "$sh: round trips = the verify reports and pointers on the issue" 3 "$(value --round-trips)"
  assert_eq "$sh: files of the round's diff" 2 "$(value --scope-files)"
  assert_eq "$sh: changed lines of the round's diff" 6 "$(value --scope-loc)"
  assert_eq "$sh: blocking = the rows whose Action is Blocking" 1 "$(value --verify-blocking)"
  assert_eq "$sh: medium = the other rows at MEDIUM, P2 or above (a cell takes its most severe word)" 3 "$(value --verify-medium)"
  assert_eq "$sh: low = the other rows at LOW, P3 or INFO" 1 "$(value --verify-low)"
  assert_eq "$sh: followups = the rows whose Action is Follow-up" 2 "$(value --followups)"
  assert_eq "$sh: signals as given" single_handler,multi_file "$(value --signals)"
  assert_eq "$sh: the issue" 42 "$(value --issue)"
  assert_eq "$sh: its repository" owner/repo "$(value --issue-repo)"
  assert_eq "$sh: the outcome of a verify round" in_review "$(value --outcome)"
  assert_eq "$sh: recorded-by holds the plugin's version" "idd-verify-$VERSION" "$(value --recorded-by)"
  assert_eq "$sh: the stats file of the working tree" "$(cd "$C" && git rev-parse --show-toplevel)/.claude/.idd/routing-stats.jsonl" "$(value --stats-file)"
  refute "$sh: no argument is empty" grep -qx '' "$WORK/route.log"

  # spec-example: idd-verify-routing-record / a value that cannot be read
  AGENT="" run_block "$sh"
  assert_exit "$sh: no agent → the block still exits 0" 0 $?
  assert_eq   "$sh: ...and idd-route is not called" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and one line says why" "routing outcome not recorded: no agent was given" "$(said)"
  ROUTE_FAIL=1 run_block "$sh"
  assert_exit "$sh: idd-route fails → the block still exits 0" 0 $?
  assert_grep "$sh: ...its own message is shown" "the stats file is not writable" "$(said)"
  assert_grep "$sh: ...and one line says the record was not written" "routing outcome not recorded: idd-route record exited 1" "$(said)"

  printf '{"issue": 42, "root": "/somewhere/main"}' > "$C/.git/idd-clone-mark"
  run_block "$sh"
  assert_eq   "$sh: in a standalone clone idd-route is not called" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and one line says so" "routing outcome not recorded: this run is in a standalone clone" "$(said)"
  rm -f "$C/.git/idd-clone-mark"
done

# --- the helper's refusals (one shell is enough: the block is one call of it) ---
none() { # <name> <reason the line must hold>
  assert_eq   "$1 → idd-route is not called" "" "$(cat "$WORK/route.log")"
  assert_eq   "...and one line says so" 1 "$(said | grep -c '^routing outcome not recorded: ')"
  assert_grep "...and the line says why" "$2" "$(said | grep '^routing outcome not recorded: ')"
}
for a in '<agent>' 'claude opus' '-x' 'claude;rm'; do
  AGENT="$a" run_block bash; none "agent '$a'" "the agent '"
done
AGENT="CODEX-xhigh" run_block bash
assert_eq "an agent without a version is only put in lower case" codex-xhigh "$(value --agent)"
AGENT="claude-opus-4-5-20251101" run_block bash
assert_eq "a dated model id: only the two version digits take the dot" claude-opus-4.5-20251101 "$(value --agent)"
AGENT="claude-fable-5" run_block bash
assert_eq "a one-number version is unchanged" claude-fable-5 "$(value --agent)"

SIGNALS="" run_block bash
assert_eq "no signals → the record is written" Plan "$(value --complexity)"
assert_eq "...without a --signals flag" "(absent)" "$(value --signals)"
for s in 'single handler' 'a,,b' 'Single_Handler' '<signals>' 'a,'; do
  SIGNALS="$s" run_block bash; none "signals '$s'" "the signals '"
done

ISSUE="" run_block bash;   none "no issue number" "the issue ''"
ISSUE="4x" run_block bash; none "an issue that is not a number" "the issue '4x'"
DIR="" run_block bash;     none "no round directory" "the round's directory"
DIR="$WORK/gone" run_block bash; none "a round directory that is gone" "the round's directory"

E="$WORK/empty-round"; mkdir -p "$E"; printf '## Verify: #42\n' > "$E/master.md"
DIR="$E" run_block bash;   none "no diff.patch in the round" "diff.patch"
: > "$E/diff.patch"
DIR="$E" run_block bash;   none "a diff.patch without a file" "diff.patch names no file"
cp "$V/diff.patch" "$E/diff.patch"; rm -f "$E/master.md"
DIR="$E" run_block bash;   none "no report in the round" "master.md"

COMMENTS_FAIL=1 run_block bash; none "the comments cannot be read" "the comments of #42 could not be read"
printf 'not json' > "$WORK/bad.json"
COMMENTS="$WORK/bad.json" run_block bash; none "the comments are not JSON" "the comments of #42 could not be read"
MD_FAIL=1 run_block bash;       none "GitHub does not render the report" "GitHub did not render the report"

# Complexity: only the three tiers idd-route takes; whatever idd_parse_complexity refuses is not a tier.
cx() { # <first line of ### Complexity, or "-" for no section> → writes $WORK/cx.json
  local d='## Diagnosis\n\n### Complexity\n'"$1"'\n'
  [ "$1" = "-" ] && d='## Diagnosis\n\n### Type\nbug\n'
  jq -cn --arg d "$(printf "$d")" '[{body: $d, author_association: "OWNER", login: "maintainer"},
    {body: "## Verify: #42\n\nround one", author_association: "OWNER", login: "maintainer"}]' > "$WORK/cx.json"
}
cx 'Simple'; COMMENTS="$WORK/cx.json" run_block bash
assert_eq "Complexity Simple is recorded" Simple "$(value --complexity)"
assert_eq "...one report on the issue is round trip 1" 1 "$(value --round-trips)"
cx '**Spectra**（Layer 2）'; COMMENTS="$WORK/cx.json" run_block bash
assert_eq "Complexity with decoration and a note is recorded by its tier" Spectra "$(value --complexity)"
cx 'SDD-warranted'; COMMENTS="$WORK/cx.json" run_block bash; none "a tier idd-route does not take" "Complexity"
cx 'Plan when triggered'; COMMENTS="$WORK/cx.json" run_block bash; none "a parked Complexity" "Complexity"
cx 'medium'; COMMENTS="$WORK/cx.json" run_block bash; none "a Complexity that is not a tier" "Complexity"
cx '-'; COMMENTS="$WORK/cx.json" run_block bash; none "a Diagnosis without Complexity" "Complexity"
jq -cn '[{body: "## Verify: #42", author_association: "OWNER", login: "maintainer"}]' > "$WORK/cx.json"
COMMENTS="$WORK/cx.json" run_block bash; none "no Diagnosis on the issue" "no trusted Diagnosis"
jq -cn --arg d "$(printf "$DIAG")" '[{body: $d, author_association: "NONE", login: "visitor"},
  {body: "## Verify: #42", author_association: "OWNER", login: "maintainer"}]' > "$WORK/cx.json"
COMMENTS="$WORK/cx.json" run_block bash; none "a Diagnosis by someone who cannot write" "no trusted Diagnosis"
jq '.[0] += {author_association: "MEMBER", login: "reader"}' "$WORK/cx.json" > "$WORK/cx2.json"
COMMENTS="$WORK/cx2.json" run_block bash; none "a Diagnosis by a member who can only read" "no trusted Diagnosis"
jq '.[0] += {author_association: "MEMBER", login: "broken"}' "$WORK/cx.json" > "$WORK/cx2.json"
COMMENTS="$WORK/cx2.json" run_block bash; none "whether its author can write cannot be read" "whether the author of a Diagnosis can write could not be read"
jq -cn --arg d "$(printf "$DIAG")" '[{body: $d, author_association: "OWNER", login: "maintainer"}]' > "$WORK/cx.json"
COMMENTS="$WORK/cx.json" run_block bash; none "no verify report on the issue" "no verify report"
jq -cn --arg d "$(printf "$DIAG")" '[{body: $d, author_association: "OWNER", login: "maintainer"},
  {body: "## Verify: #42", author_association: "NONE", login: "visitor"}]' > "$WORK/cx.json"
COMMENTS="$WORK/cx.json" run_block bash; none "the only verify report is by someone who cannot write" "no verify report"
assert_eq "...and the login of the running account was looked up once" 1 "$(grep -c '^api user ' "$WORK/gh.log")"
# The account running the pipeline counts whatever its association (the stand-in gh says it is `runner`).
jq -cn --arg d "$(printf "$DIAG")" '[{body: $d, author_association: "NONE", login: "Runner"},
  {body: "## Verify: #42", author_association: "NONE", login: "runner"},
  {body: "## Verify: #42", author_association: "NONE", login: "visitor"}]' > "$WORK/cx.json"
COMMENTS="$WORK/cx.json" run_block bash
assert_eq "a report by the account running the pipeline is counted, a visitor's is not" 1 "$(value --round-trips)"
assert_eq "...and the login was looked up once for the Diagnosis and the reports together" 1 "$(grep -c '^api user ' "$WORK/gh.log")"
# When the login of the running account cannot be read, a comment by an author who cannot write cannot be judged:
# nothing is recorded (a maintainer's older report alone would have made the count one round short).
jq -cn --arg d "$(printf "$DIAG")" '[{body: $d, author_association: "OWNER", login: "maintainer"},
  {body: "## Verify: #42", author_association: "OWNER", login: "maintainer"},
  {body: "## Verify: #42", author_association: "NONE", login: "runner"}]' > "$WORK/cx.json"
GH_USER_FAIL=1 COMMENTS="$WORK/cx.json" run_block bash; none "the login of the running account cannot be read" "login"

# Findings: a table the helper cannot count is not counted as zero.
tbl() { write_html "$WORK/t.html" "$1"; HTML="$WORK/t.html" run_block bash; }
tbl "$(row 1 P1 Blocking)$(row 2 P2 Deferred)";      none "an Action outside the closed list" "the Action 'Deferred'"
tbl "$(row 1 P1 Blocking)$(row 2 soon Follow-up)";   none "a Severity that does not read" "the Severity 'soon'"
tbl "$(row 1 P1 Blocking)<tr><td>2</td><td>P2</td><td>Follow-up</td></tr>"; none "a row with missing cells" "cells"
tbl "$(row 1 'not rated' Blocking)$(row 2 'n/a' Rejected)"
assert_eq "a Blocking row counts whatever its Severity says" 1 "$(value --verify-blocking)"
assert_eq "...and a Rejected row is in no count" "0 0 0" "$(value --verify-medium) $(value --verify-low) $(value --followups)"
cat > "$WORK/t.html" <<'HTML'
<h2>Verify: #42</h2><p><strong>PASS</strong> — 0 blocking, 0 in-scope fix, 0 follow-up</p><p>Blocking: none. LOW risk.</p>
HTML
HTML="$WORK/t.html" run_block bash
assert_eq "a report without a findings table records zeros" "0 0 0 0" "$(value --verify-blocking) $(value --verify-medium) $(value --verify-low) $(value --followups)"
cat > "$WORK/t.html" <<'HTML'
<table><thead><tr><th>#</th><th>Finding</th><th>Action</th></tr></thead><tbody><tr><td>1</td><td>x</td><td>Follow-up</td></tr></tbody></table>
HTML
HTML="$WORK/t.html" run_block bash; none "a findings table without a Severity column" "no Severity column"

# usage
python3 "$HELPER" --issue 42 >/dev/null 2>&1; assert_exit "the helper without its required flags exits 64" 64 $?
python3 "$HELPER" --no-such-flag x >/dev/null 2>&1; assert_exit "an unknown flag exits 64" 64 $?

# idd-route not installed → the block does nothing and does not fail
mkdir -p "$WORK/only-gh"; cp "$STUB/gh" "$WORK/only-gh/gh"
BARE="$WORK/only-gh:$(dirname "$(command -v python3)"):$(dirname "$(command -v git)"):/usr/bin:/bin"
if PATH="$BARE" command -v idd-route >/dev/null 2>&1; then
  echo "  (idd-route is installed beside python3, git or in /usr/bin or /bin: the not-installed case is not run here)"
else
  : > "$WORK/gh.log"
  ( cd "$C" && PATH="$BARE" GH_LOG="$WORK/gh.log" VERIFY_DIR="$V" NUMBER=42 GITHUB_REPO=owner/repo \
      ROUTE_AGENT=codex-xhigh CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$BLOCK" ) >/dev/null 2>&1
  assert_exit "without idd-route the block exits 0" 0 $?
  assert_eq   "...and gh is not asked" "" "$(cat "$WORK/gh.log")"
fi

print_summary verify-routing-record
