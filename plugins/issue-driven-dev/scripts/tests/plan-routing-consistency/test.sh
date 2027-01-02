#!/usr/bin/env bash
# Test: idd-plan's account of idd-all's Plan routing matches idd-all (#317).
#
# WHY THIS EXISTS
#
# #292 moved Plan-tier routing so that ATTENDED /idd-all called /idd-plan (since #918 every run does; a sub-run of a chain does not) (the
# EnterPlanMode gate lives there, not in /idd-implement). idd-all was updated;
# idd-plan's "與 idd-all 的整合" section was not, and it stated the old rule as
# a UNIVERSAL: "idd-all 不該走 Plan path". Its unattended half was right — the
# error was writing one branch's conclusion without its condition. A reader
# taking idd-plan as the source concluded the opposite of what runs.
#
# Same failure the repo's own doctrine warns about: a blanket judgement plus
# examples is two specifications that will not be edited together. Enumerate.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"
. "$(cd "$HERE/../../lib" && pwd)/git-fixture-helpers.sh"
# The scan and the throwaway repos below run git; neither may act on a repository
# or config inherited from the caller. git exports GIT_DIR to hooks, `rebase -x`,
# `bisect run` and `!` aliases in a linked worktree, and GIT_INDEX_FILE to a
# pre-commit hook in any worktree (#335 verify). git_fixture_setup clears them.
# The scan of the real checkout is the one thing here that has to honour the
# user's own ignore rules, so it runs under `as_user`.
USER_XDG="${XDG_CONFIG_HOME-}"
git_fixture_setup
as_user() ( # command… → run where git reads the user's own configuration, but no inherited GIT_* variable
  git_fixture_clear_environment
  if [ -n "$USER_XDG" ]; then export XDG_CONFIG_HOME="$USER_XDG"; else unset XDG_CONFIG_HOME; fi
  "$@"
)

# One cleanup for everything this suite creates, registered before the first
# thing is created (#451). The earlier traps removed the temp dirs on HUP/INT/TERM
# and then RETURNED: after run-all-tests.sh timed the suite out with TERM the
# script kept running, and the canaries it plants in the real docs/ and
# openspec/specs/ were in no trap at all — one left behind is a restatement the
# next run reports. A signal now exits (the EXIT trap does the cleaning), and
# every canary is registered before it is written.
# >>> cleanup-trap
PC_DIR="" GI_REPO="" NL_DIR="" UNREADABLE_DIR="" SC_DIR=""
SCOPE_CANARIES=()
cleanup() {
  local d c
  for d in "$PC_DIR" "$GI_REPO" "$NL_DIR" "$UNREADABLE_DIR" "$SC_DIR"; do
    [ -n "$d" ] && rm -rf "$d"
  done
  for c in ${SCOPE_CANARIES[@]+"${SCOPE_CANARIES[@]}"}; do
    [ -n "$c" ] && rm -f "$c"
  done
  # the children below run this block without the helper
  if type git_fixture_cleanup >/dev/null 2>&1; then git_fixture_cleanup; fi
  return 0
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
# <<< cleanup-trap

PLAN=$(cat "$PLUGIN/skills/idd-plan/SKILL.md")
ALL=$(cat "$PLUGIN/skills/idd-all/SKILL.md")

# The normative side first. If idd-all ever stops routing Plan to
# /idd-plan, the reader-side assertions below are pinning fiction — so they are
# asserted against the source, not assumed.
assert_grep "idd-all routes the Plan tier of a run to /idd-plan (#918)" \
  'run → Phase 3p: `/idd-plan`' "$ALL"
assert_grep "idd-all skips the plan only in a chain, or when there is one" \
  '`--in-chain`，或已經有計畫的 → Phase 3a: idd-implement' "$ALL"

# The reader side.
refute_grep "idd-plan no longer states the blanket 'idd-all must not take the Plan path'" \
  "idd-all 不該走 Plan path**。Plan tier 的核心價值" "$PLAN"
assert_grep "idd-plan splits a run and a sub-run of a chain" "的 run | \`--in-chain\` 的 sub-run" "$PLAN"
assert_grep "idd-plan says when the plan is skipped" "跳過計畫只發生在" "$PLAN"
assert_grep "idd-plan defers to idd-all as the normative source" \
  "normative source 是" "$PLAN"

# ── One fact, one place: restating idd-all's Plan routing is the violation ──
#
# #317 (c) asks 「檢查是否還有第三處複述 idd-all 的 Plan routing」. It has now been
# answered wrongly TWICE, each time by grepping for a string:
#
#   round 1: grepped `Phase 3p` — the implementation LABEL. docs/workflows.md
#            stated the opposite CLAIM without ever using the token.
#   round 2: grepped the two literal Chinese phrases from THAT violation. A live
#            spec (openspec/specs/idd-pr-hitl-modes/spec.md) said the opposite in
#            ENGLISH, and two more files inside the scanned dirs were cleared
#            solely because they used different words.
#
# Both answer "where is this string", not "who makes this claim" — and the second
# was worse than the first, because it looked specific. So the rule is no longer
# about wording at all:
#
#   A file that pairs Plan tier with a mode word AND a routing-mechanism token is
#   making a routing claim. It must either BE the normative source, or defer to
#   it. Restating the mechanism — correctly or not — is what the criterion
#   forbids, because a correct copy is one edit away from a wrong one.
#
# That is checkable without remembering any previous violation, and it catches a
# restatement written in a language nobody anticipated.
# Exempt: CHANGELOG (a log of what was true then) and archived change proposals
# (snapshots of a past decision). Rewriting either to match today would falsify a
# record. A LIVE spec is NOT in that category — openspec/specs/ is current, and
# that is exactly where round 2's surviving violation sat.
# Exempt: CHANGELOG (a log of what was true then) and archived change proposals
# (snapshots of a past decision). Rewriting either to match today would falsify a
# record. A LIVE spec is NOT in that category — openspec/specs/ is current, and
# that is exactly where round 2's surviving violation sat.
# The EXACT path, not a suffix. `case "$f" in *"$NORMATIVE")` matched anything
# ending with it, so `docs/copied/skills/idd-all/SKILL.md` was exempt too — a
# copy of the source is not the source.
NORMATIVE='skills/idd-all/SKILL.md'
# ROUTING tokens only. Bare skill names (`idd-implement`, `/idd-plan`) are not in
# the set: they appear in ordinary prose everywhere, and a file that merely names
# both skills is not restating routing. The first cut included them and flagged a
# path catalogue and a design-rationale note — false positives that would have
# taught the next reader to widen the exemption list instead of the rule.
# ALL FOUR vocabularies are matched lowercased below, so they are written
# lowercase here. The previous cut folded case for the Plan token only, while
# the commit message claimed the detector was case-insensitive -- and three of
# the four kept matching literally. `Hybrid`, `Attended`, `EnterPlanMode` in a
# heading: each escaped a different one of them.
# A routing claim does not have to name a PHASE. Saying "attended goes to
# /idd-plan, headless calls idd-implement" is the whole claim minus the internal
# numbering, and it escaped four rounds of this detector. Bare skill names stay
# out of the list (they appear in ordinary prose everywhere); what counts is
# both skills named as the two branches of one decision, which the awk checks
# separately below.
MECHANISM='enterplanmode|phase 3a|phase 3p'
# `noninteractive` / `headless` / `without a user` are the same claim in other
# words; leaving them out is the round-2 mistake (grep the wording you remember)
# in miniature. `hybrid` is here because docs/workflows.md:106 used it as its
# mode word and sailed through four rounds of this detector: it is the repo's
# own name for "attended for Plan tier, unattended otherwise", i.e. precisely a
# routing claim that depends on the interaction axis.
MODE_WORD='unattended|attended|hybrid|/loop|autopilot|noninteractive|non-interactive|headless|without a user|no user'
DEFER='dispatch table|normative source|不複述|見 .skills/idd-all'
# A deference pointer that DENIES being one is not a pointer. `defer` is a plain
# substring test, so the sentence "this is not the normative source" exempted
# every claim within ten lines of it -- an escape hatch made of the exact words
# the rule asks for. Any line matching DEFER is discarded if it also matches
# this.
DEFER_NEG='not the normative|不是 normative|非 normative|is not a dispatch table'

# The claim has to actually be MADE, not merely have its vocabulary scattered
# across a long document: a routing-mechanism line with a mode word near it.
# File-level pairing was too coarse (a catalogue describing many paths mentions
# `unattended` for a different one); same-line everywhere was too tight (the
# violation that started this had `**Mode**:Unattended` two lines above).
#
# A TABLE ROW is self-contained, so for `|`-rows the mode word must be on that
# same row: adjacent rows are unrelated topics, and the ±5 window read a skill
# catalogue's neighbouring entry as context for this one.
ROOT="$(cd "$PLUGIN/../.." && pwd)"
restating_files() {   # $1 = tree to scan
  # -i on the OUTER enumeration too. Lowercasing inside the awk was not enough:
  # this grep decides which files reach it at all, and it was case-sensitive, so
  # `PLAN TIER` never got that far. Two places had to agree and only one was
  # changed — which is exactly the shape of defect this suite exists to catch.
  # The token list is exactly as wide as the tokens in it. An earlier comment
  # here claimed the rule "catches a restatement written in a language nobody
  # anticipated" — it cannot, and a Chinese restatement (the language most of
  # this repo is written in) never reached the awk at all. The claim is dropped
  # and the forms this repo actually uses are listed. Widening this list is the
  # maintenance cost of the approach, and it is stated rather than hidden.
  #
  # A git work tree is enumerated through git, not the disk (#335): ignored
  # files (.spectra/ snapshots, .claude/worktrees/ checkouts) are not the repo's
  # text. `--untracked` keeps files that are untracked but not ignored — the
  # scope canaries below are exactly that. The positive controls scan a plain
  # temp dir, which has no toplevel and keeps the filesystem walk.
  local tokens='Plan[ -]tier|Plan path|Plan 層|Plan 層級|計畫層級|計劃層級|Plan 路徑'
  local top dir="${1%/}" giterr
  # A tree that HAS a .git but which git refuses to read must not fall through to
  # the disk walk (#451). That happens for real — a checkout owned by another uid
  # gives "detected dubious ownership" — and with stderr discarded the scan went
  # back to `grep -r`, ignored files and all, without a word: #335 again, silently.
  # The refusal is printed on STDOUT as a finding, because every caller reads
  # stdout (most through `$(… || true)`), so the suite goes red WITH the reason.
  if top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null); then :; else
    top=""
    if [ -e "$dir/.git" ]; then
      giterr=$(git -C "$dir" rev-parse --show-toplevel 2>&1 >/dev/null | head -1)
      printf '%s\n' "SCAN-ERROR: $dir has a .git but git cannot read it (${giterr:-no message}) — not falling back to a disk scan, which would include ignored files (#335, #451)"
      return 2
    fi
  fi
  # File names stay NUL-separated from the enumeration to the loop (#451). Split
  # on newlines, a name containing one arrives in pieces, and a piece shaped like
  # `name=value` is an awk ASSIGNMENT operand: awk then has no file operand, reads
  # stdin — the rest of this list — and every later file goes unscanned.
  if [ -n "$top" ] && [ "$top" = "$(cd "$dir" && pwd -P)" ]; then
    # -z: unquoted names (quotePath forced on, so the control below sees the
    # quoting whatever the user's config says). --no-color: color.ui=always would
    # wrap every name in escape codes. No -I: a .gitattributes `binary` / `-diff`
    # must not hide a tracked file. Ignore rules are the standard ones — .gitignore,
    # .git/info/exclude and the user's excludes file — as `git status` sees them.
    git -C "$dir" -c core.quotePath=true grep --no-color -lziE --untracked -e "$tokens" -- '*.md' 2>/dev/null \
      | while IFS= read -r -d '' p; do printf '%s/%s\0' "$dir" "$p"; done
  else
    # --null, not -Z: BSD grep reads -Z as --decompress.
    grep -rliE --null --include='*.md' -- "$tokens" "$1" 2>/dev/null
  fi \
    | while IFS= read -r -d '' f; do
        case "$f" in */CHANGELOG.md|*/openspec/changes/archive/*) continue ;; esac
        [ "$f" = "$ROOT/plugins/issue-driven-dev/$NORMATIVE" ] && continue   # the source may state it
        # awk reads an operand of the form name=value as an assignment. Every
        # caller passes an absolute tree, and a path that starts with `/` cannot
        # be one; a relative path is given `./` so the same holds for it.
        case "$f" in /*) af="$f" ;; *) af="./$f" ;; esac
        # Deference is checked PER CLAIM, in the same window as the claim --
        # NOT per file. A file-level `grep && continue` is a blanket amnesty:
        # adding one deference pointer anywhere exempts every other restatement
        # in the same document. That is not hypothetical -- it happened here.
        # docs/workflows.md:570 restates the routing and says the OPPOSITE of
        # line 407, which this same round had just fixed; the detector FOUND it
        # and the file-level exemption threw it away, because 407 now carries a
        # pointer. The fix created the amnesty that hid the violation.
        # The name goes through the environment: the awk of macOS refuses a -v value that holds a newline.
        F_NAME="$f" awk -v mech="$MECHANISM" -v mode="$MODE_WORD" -v defer="$DEFER" \
            -v deferneg="$DEFER_NEG" '
          BEGIN { f = ENVIRON["F_NAME"] }
          { line[NR] = $0 }
          END {
            for (n = 1; n <= NR; n++) {
              # The Plan token and the mechanism token do NOT have to share a
              # line. Requiring that missed every claim spread over a short
              # paragraph -- and a paragraph is how prose actually states this.
              # Case-insensitive too: `Plan Tier` and `PLAN TIER` escaped a
              # case-sensitive match.
              if (tolower(line[n]) !~ /plan[ -]tier|plan path|plan 層|計畫層級|計劃層級|plan 路徑/) continue
              plo = (n - 5 < 1 ? 1 : n - 5); phi = (n + 5 > NR ? NR : n + 5)
              has_mech = 0
              for (m = plo; m <= phi; m++) if (tolower(line[m]) ~ mech) has_mech = 1
              # ...or the two skills named as the two branches of one decision.
              # That is a routing claim without a phase token, and it is how the
              # escape found in round 13 was written.
              #
              # Mutation note: deleting only the inner `if` line leaves the
              # `if (!has_mech) for (...)` header binding to whatever statement
              # follows, which produces a valid but scrambled program rather
              # than the absence of this rule -- and the suite stayed green on
              # it. Removing the whole three-line block does drop the control.
              # A mutation that leaves a dangling control structure tests
              # nothing; verified the clean way.
              if (!has_mech)
                for (m = plo; m <= phi; m++)
                  if (tolower(line[m]) ~ /idd-plan/ && tolower(line[m]) ~ /idd-implement/) has_mech = 1
              if (!has_mech) continue
              # A version-history row (first cell is a version) is a release
              # log embedded in a table -- same category as CHANGELOG.md, and
              # exempt for the same reason: it records what was true then, and
              # editing it to match today would falsify the record.
              # A DOTTED version. `v[0-9]` alone exempted `| v1 | ... |`, which
              # is not a version-history row, it is a table cell that happens to
              # start with a v — and a restatement could hide behind it.
              if (line[n] ~ /^[ \t]*\|[ \t]*v[0-9]+\.[0-9]/) continue
              if (line[n] ~ /^[ \t]*\|/) { lo = n; hi = n }        # table row: same row only
              else { lo = (n - 5 < 1 ? 1 : n - 5); hi = (n + 5 > NR ? NR : n + 5) }
              # The DEFERENCE window is wider than the CLAIM window, on purpose.
              # A claim is made on a line (or a table row); a deference pointer
              # legitimately introduces a whole block -- a table caption covers
              # its rows. Same-row deference would force the pointer into every
              # row. Still per-claim, not per-file: ten lines, not the document.
              dlo = (n - 10 < 1 ? 1 : n - 10); dhi = (n + 10 > NR ? NR : n + 10)
              deferred = 0
              for (m = dlo; m <= dhi; m++)
                if (tolower(line[m]) ~ defer && tolower(line[m]) !~ deferneg) deferred = 1
              if (deferred) continue
              for (m = lo; m <= hi; m++)
                if (tolower(line[m]) ~ mode) { print f ":" n; exit }
            }
          }' "$af" </dev/null   # </dev/null: awk never reads the rest of the list as its input
      done
}

BAD=$(as_user restating_files "$ROOT" || true)
require "no file restates idd-all's Plan routing without deferring to it" \
  bash -c '[ -z "$0" ] || { printf "%s\n" "$0"; exit 1; }' "$BAD"

# ── Positive control, over THE DETECTOR ──
#
# The previous control planted a canary and then checked that the ENUMERATION
# listed the file. It never ran the detector, so when the detector's needle was
# replaced with a string that matches nothing, the suite stayed green — proven by
# mutation. A control that exercises a different function than the assertion is
# not a control. This one plants a restatement and requires the DETECTOR to name
# it, and plants a deferring file and requires the detector to stay silent.
PC_DIR=$(git_fixture_mktemp) || exit 1
cat > "$PC_DIR/restates.md" <<'CANARY'
Under unattended mode a Plan tier issue still reaches EnterPlanMode via Phase 3a.
CANARY
# SPREAD ACROSS LINES, because that is how prose states it and because a
# single-line control cannot tell whether the window works at all. Every control
# here previously put Plan, mode and mechanism on one line, so shrinking the
# window to zero would have left them all green -- the guard had no test weight
# with respect to its own window parameter.
cat > "$PC_DIR/restates-spread.md" <<'CANARY'
Plan tier behaviour:

When no user is present, the run is noninteractive.

Phase 3a invokes idd-implement directly, so EnterPlanMode never fires.
CANARY
cat > "$PC_DIR/defers.md" <<'CANARY'
Plan tier routing under unattended mode: see the dispatch table in skills/idd-all/SKILL.md.
CANARY
# A restatement inside an ordinary table row must still be caught -- the
# version-history exemption above is narrow, and this proves it did not widen
# into "tables are exempt".
cat > "$PC_DIR/restates-table.md" <<'CANARY'
| mode | behaviour |
|---|---|
| unattended | Plan tier still reaches EnterPlanMode via Phase 3a |
CANARY
SEEN_TABLE=$(restating_files "$PC_DIR" | grep -c 'restates-table.md' || true)
# Case. A case-sensitive `Plan tier` match let `Plan Tier` and `PLAN TIER`
# through, and no control used either spelling, so lowering the token had no
# test weight — the parameter was unguarded by its own controls.
cat > "$PC_DIR/restates-case.md" <<'CANARY'
PLAN TIER, unattended: EnterPlanMode still fires via Phase 3a.
CANARY
SEEN_CASE=$(restating_files "$PC_DIR" | grep -c 'restates-case.md' || true)
# ── four controls for four escapes an outside reviewer reproduced ──
#
# Each one is a COMPLETE restatement of idd-all's Plan routing that the detector
# read and then discarded. None of them is exotic; three use this repo's own
# vocabulary.
#
# (a) No mechanism TOKEN. `MECHANISM` lists EnterPlanMode / Phase 3a / Phase 3p,
#     and bare skill names were deliberately excluded because they appear in
#     ordinary prose. But naming BOTH skills as the two branches of one decision
#     IS the routing claim -- that is the whole of it, minus the internal
#     phase numbers.
cat > "$PC_DIR/restates-noskillname.md" <<'CANARY'
Plan tier: attended dispatches to `/idd-plan`; headless calls `idd-implement` directly.
CANARY
# (b) Chinese. The outer enumeration greps `Plan tier|Plan path` only, so a
#     restatement in the language most of this repo is written in never reaches
#     the awk at all. The comment above used to claim this catches "a
#     restatement written in a language nobody anticipated"; it does not, and
#     could not -- a token list catches the tokens in it. The claim is narrowed
#     and the repo's own forms are added.
cat > "$PC_DIR/restates-cjk.md" <<'CANARY'
Plan 層級在有人值守時進入 EnterPlanMode，unattended 則直接走 Phase 3a。
CANARY
# (c) Path-suffix exemption. `case "$f" in *"$NORMATIVE")` matches any file whose
#     path ENDS with the normative one, so a copy under docs/ is exempt.
mkdir -p "$PC_DIR/copied/skills/idd-all"
cat > "$PC_DIR/copied/skills/idd-all/SKILL.md" <<'CANARY'
Plan tier under unattended mode is downgraded: Phase 3a, no EnterPlanMode.
CANARY
# (d) Version-row exemption. `| v[0-9]` skipped any row whose first cell starts
#     with a v and a digit -- so `| v1 | <restatement> |` hid in plain sight. A
#     real version-history row carries a dotted version.
cat > "$PC_DIR/restates-vrow.md" <<'CANARY'
| tier | behaviour |
|---|---|
| v1 | Plan tier unattended still reaches EnterPlanMode via Phase 3p |
CANARY
SEEN_NOSKILL=$(restating_files "$PC_DIR" | grep -c 'restates-noskillname.md' || true)
SEEN_CJK=$(restating_files "$PC_DIR" | grep -c 'restates-cjk.md' || true)
SEEN_COPY=$(restating_files "$PC_DIR" | grep -c 'copied/skills/idd-all' || true)
SEEN_VROW=$(restating_files "$PC_DIR" | grep -c 'restates-vrow.md' || true)
require "positive control: a routing claim naming both skills, no phase token" \
  bash -c '[ "$0" -ge 1 ]' "$SEEN_NOSKILL"
require "positive control: a restatement in Chinese is caught" \
  bash -c '[ "$0" -ge 1 ]' "$SEEN_CJK"
require "positive control: a COPY of the normative file is not exempt" \
  bash -c '[ "$0" -ge 1 ]' "$SEEN_COPY"
require "positive control: a bare 'v1' table cell does not buy version-history amnesty" \
  bash -c '[ "$0" -ge 1 ]' "$SEEN_VROW"
# NEGATIVE control for (d): a real version-history row must still be exempt, or
# the fix would have bought its greens by deleting the exemption.
cat > "$PC_DIR/real-version-history.md" <<'CANARY'
| version | change |
|---|---|
| v2.36.0 | Plan tier routed through EnterPlanMode under unattended mode |
CANARY
QUIET_VH=$(restating_files "$PC_DIR" | grep -c 'real-version-history.md' || true)
require "negative control: a dotted version row is still treated as history" \
  bash -c '[ "$0" -eq 0 ]' "$QUIET_VH"

SEEN_SPREAD=$(restating_files "$PC_DIR" | grep -c 'restates-spread.md' || true)
SEEN=$(restating_files "$PC_DIR" | grep -c 'restates.md' || true)
QUIET=$(restating_files "$PC_DIR" | grep -c 'defers.md' || true)
require "positive control: the detector names a planted restatement" \
  bash -c '[ "$0" -ge 1 ]' "$SEEN"
require "negative control: the detector stays silent on a file that defers" \
  bash -c '[ "$0" -eq 0 ]' "$QUIET"
require "positive control: an upper-case Plan token is caught" \
  bash -c '[ "$0" -ge 1 ]' "$SEEN_CASE"
require "positive control: a claim SPREAD over several lines is caught" \
  bash -c '[ "$0" -ge 1 ]' "$SEEN_SPREAD"
require "positive control: a restatement in an ordinary table row is still caught" \
  bash -c '[ "$0" -ge 1 ]' "$SEEN_TABLE"

# THE CONTROL FOR PER-CLAIM DEFERENCE. Without it this mechanism has no test
# weight: reverting to a file-level `grep && continue` leaves the suite green,
# because the violation it used to hide was fixed in the same commit. That is
# the shape this whole round keeps producing — a guard whose subject was
# removed, so nothing proves the guard works.
#
# The planted file DEFERS in one place and RESTATES in another, far apart. A
# file-level exemption clears it; a per-claim one must not. This is exactly what
# happened to docs/workflows.md: line 407 gained a pointer, and line 570 kept
# saying the opposite, hidden by the amnesty.
{
  printf 'Plan tier routing: see the dispatch table in skills/idd-all/SKILL.md.\n'
  for i in $(seq 1 40); do printf 'filler line %s\n' "$i"; done
  printf 'Under unattended mode a Plan tier issue still reaches EnterPlanMode via Phase 3a.\n'
} > "$PC_DIR/defers-then-restates.md"
SEEN_FAR=$(restating_files "$PC_DIR" | grep -c 'defers-then-restates.md' || true)
require "positive control: a deference elsewhere in the file does NOT amnesty a distant restatement" \
  bash -c '[ "$0" -ge 1 ]' "$SEEN_FAR"

# ── a file name with a newline in it does not end the scan (#451) ──
#
# The name below splits, on a newline, into `…/a-first` and `mode=zzz.md`. The
# second piece is an awk assignment operand: awk got no file, read the rest of
# the file list from stdin as its input, and `zz-after.md` was never opened.
# Both enumerations had the defect, so both are planted: a plain directory (the
# disk walk) and a throwaway repository (git grep).
NL_DIR=$(git_fixture_mktemp) || exit 1
NL_RESTATEMENT='Under unattended mode a Plan tier issue still reaches EnterPlanMode via Phase 3a.'
NL_NAME=$'a-first\nmode=zzz.md'
mkdir -p "$NL_DIR/plain" "$NL_DIR/repo"
for d in "$NL_DIR/plain" "$NL_DIR/repo"; do
  printf '%s\n' "$NL_RESTATEMENT" > "$d/$NL_NAME"
  printf '%s\n' "$NL_RESTATEMENT" > "$d/zz-after.md"
done
require "#451 fixture: the file with a newline in its name exists" test -f "$NL_DIR/plain/$NL_NAME"
git_fixture_init "$NL_DIR/repo"
for kind in plain repo; do
  NL_OUT=$(restating_files "$NL_DIR/$kind" || true)
  assert_eq "#451 ($kind): the file AFTER a newline-named file is still scanned" \
    "1" "$(printf '%s\n' "$NL_OUT" | grep -c 'zz-after.md:1$' || true)"
  assert_eq "#451 ($kind): the newline-named file itself is reported" \
    "1" "$(printf '%s\n' "$NL_OUT" | grep -c '^mode=zzz.md:1$' || true)"
  refute_grep "#451 ($kind): no scan error" "SCAN-ERROR" "$NL_OUT"
done
# awk's input is never the file list: with stdin closed off, a detector that
# still tried to read it would print nothing rather than hang on the terminal.
assert_eq "#451: the detector reads its file, not stdin" \
  "1" "$(restating_files "$NL_DIR/plain" < /dev/null | grep -c 'zz-after.md:1$' || true)"

# ── a .git that git cannot read is an error, not a disk scan (#451) ──
#
# "Owned by another uid" cannot be staged without a second user, but the branch
# it takes can: a `.git` file that points nowhere makes the same call —
# `git rev-parse --show-toplevel` — fail in a tree that plainly has a `.git`.
UNREADABLE_DIR=$(git_fixture_mktemp) || exit 1
printf 'gitdir: %s/no-such-git-dir\n' "$UNREADABLE_DIR" > "$UNREADABLE_DIR/.git"
printf '%s\n' "$NL_RESTATEMENT" > "$UNREADABLE_DIR/would-be-found-on-disk.md"
git_reads() { git -C "$1" rev-parse --show-toplevel >/dev/null 2>&1; }
refute "#451 fixture: git really cannot read that tree" git_reads "$UNREADABLE_DIR"
UNREADABLE_OUT=$(restating_files "$UNREADABLE_DIR"); UNREADABLE_RC=$?
assert_exit "#451: an unreadable .git makes the scan return 2" 2 "$UNREADABLE_RC"
assert_grep "#451: …and says so, naming the tree" "SCAN-ERROR: $UNREADABLE_DIR has a .git but git cannot read it" "$UNREADABLE_OUT"
refute_grep "#451: …and did not fall back to the disk walk" "would-be-found-on-disk.md" "$UNREADABLE_OUT"
# The scan's main assertion fails on that output — the reason reaches the report.
if bash -c '[ -z "$0" ]' "$UNREADABLE_OUT"; then
  fail "#451: the scan error is a finding (the main assertion would go red)" "the output was empty"
else
  pass "#451: the scan error is a finding (the main assertion would go red)"
fi
# The real tree is readable — stated, so a red run names the cause first.
if [ -e "$ROOT/.git" ]; then
  require "#451: git can read the repository being scanned" as_user git_reads "$ROOT"
fi

# ── a signal cleans up and STOPS (#451) ──
#
# The trap block is cut out of this file and run in a child that registers a
# temp dir and a scope canary the same way the suite does, then sends itself
# TERM. Exit status 143, nothing left behind, and the line after the kill never
# runs — the old trap returned and the script carried on.
SC_DIR=$(git_fixture_mktemp) || exit 1
{
  printf 'set -u\n'
  sed -n '/^# >>> cleanup-trap$/,/^# <<< cleanup-trap$/p' "${BASH_SOURCE[0]}"
  cat <<'CHILD'
PC_DIR="$1/child-tmp"; mkdir -p "$PC_DIR"
SC="$1/child-canary.md"; SCOPE_CANARIES+=("$SC"); : > "$SC"
echo READY
kill -s "$2" $$
sleep 5
echo REACHED
CHILD
} > "$SC_DIR/child.sh"
# The child is started with the three signals at their default (#823). A signal that was ignored when a bash process
# started can be neither trapped nor reset by that process, and the suite hands its own dispositions down: started as
# a background job of a script without job control it has INT ignored, under nohup HUP, and the INT or HUP case then
# failed although the trap was right. sigrun.py sets the dispositions in Python, which can, and then runs the command,
# as the idd-ci-gate suite does (#545). Each case runs twice: as the suite was started, and with INT and HUP ignored
# around the same start, so that a start that loses the reset fails here and not only on a caller that ignores them.
cat > "$SC_DIR/sigrun.py" <<'PY'
import os, signal, sys
for s in (signal.SIGINT, signal.SIGHUP, signal.SIGTERM):
    signal.signal(s, signal.SIG_IGN if sys.argv[1] == "ign" and s != signal.SIGTERM else signal.SIG_DFL)
os.execvp(sys.argv[2], sys.argv[2:])
PY
CHILD_START=(python3 "$SC_DIR/sigrun.py" dfl bash "$SC_DIR/child.sh")
for started in "" "ignored at the start: "; do
  for sig in TERM INT HUP; do
    case "$sig" in TERM) want=143 ;; INT) want=130 ;; HUP) want=129 ;; esac
    if [ -z "$started" ]; then "${CHILD_START[@]}" "$SC_DIR" "$sig" > "$SC_DIR/child.out" 2>&1; CHILD_RC=$?
    else python3 "$SC_DIR/sigrun.py" ign "${CHILD_START[@]}" "$SC_DIR" "$sig" > "$SC_DIR/child.out" 2>&1; CHILD_RC=$?; fi
    assert_exit "#451: $started$sig stops the script (exit $want)" "$want" "$CHILD_RC"
    assert_output_grep "#451: $started$sig — the child got as far as the kill" READY "$SC_DIR/child.out"
    refute_output_grep "#451: $started$sig — nothing after the signal ran" REACHED "$SC_DIR/child.out"
    assert_file_absent "#451: $started$sig — the temp dir is removed" "$SC_DIR/child-tmp"
    assert_file_absent "#451: $started$sig — the scope canary is removed" "$SC_DIR/child-canary.md"
  done
done
# …and a normal exit cleans up too.
{
  printf 'set -u\n'
  sed -n '/^# >>> cleanup-trap$/,/^# <<< cleanup-trap$/p' "${BASH_SOURCE[0]}"
  printf '%s\n' 'PC_DIR="$1/child-tmp"; mkdir -p "$PC_DIR"' 'SC="$1/child-canary.md"; SCOPE_CANARIES+=("$SC"); : > "$SC"' 'exit 7'
} > "$SC_DIR/child-exit.sh"
bash "$SC_DIR/child-exit.sh" "$SC_DIR" >/dev/null 2>&1
assert_exit "#451: a normal exit keeps its own status" 7 $?
assert_file_absent "#451: a normal exit removes the temp dir" "$SC_DIR/child-tmp"
assert_file_absent "#451: a normal exit removes the scope canary" "$SC_DIR/child-canary.md"
# an empty canary list is not an error under `set -u` (bash 3.2 included)
{
  printf 'set -u\n'
  sed -n '/^# >>> cleanup-trap$/,/^# <<< cleanup-trap$/p' "${BASH_SOURCE[0]}"
  printf '%s\n' 'exit 0'
} > "$SC_DIR/child-empty.sh"
bash "$SC_DIR/child-empty.sh" > "$SC_DIR/child-empty.out" 2>&1
assert_exit "#451: cleanup with nothing registered exits 0" 0 $?
assert_eq "#451: …and prints nothing" "" "$(cat "$SC_DIR/child-empty.out")"

# ── the exempted source must not contradict ITSELF ──
#
# `$NORMATIVE` is skipped above, and rightly: the source is entitled to state
# its own routing. But "skip the file" and "the file is correct" are different
# claims, and the detector was making the second one on the strength of the
# first. Inside that file, L578 says the attended Plan gate is
# `idd-implement`'s native behaviour, while L547 of the SAME file records that
# the gate is NOT in idd-implement -- it lives in `/idd-plan` -- and the
# dispatch table routes attended Plan to Phase 3p. That is the #292/#317 claim
# verbatim, surviving inside the one file nothing was allowed to look at.
#
# So the source gets its own, narrower rule: it may say anything about routing,
# except attribute EnterPlanMode to idd-implement. That is not a style
# preference -- the file itself documents why the attribution is false.
NORMATIVE_FILE="$PLUGIN/skills/idd-all/SKILL.md"
require "the normative source exists where the exemption expects it" \
  test -f "$NORMATIVE_FILE"
# The pattern is the ATTRIBUTION, not co-occurrence. Several lines legitimately
# name both tokens while saying the correct thing ("Plan -> /idd-plan, which owns
# the gate and then chains to idd-implement"); a co-occurrence test flags all of
# them, and a rule that cries wolf on the correct lines gets deleted.
#
# Scope, stated rather than implied: this pins ONE false attribution -- the one
# that actually survived three rounds inside the exempted file. It is not a
# proof that the file is internally consistent, and no grep over prose could be.
# Written down so the next reader does not mistake a green run for that.
#
# The rule used to be one regex, `idd-implement.{0,40}(native|的[^。]{0,20}閘門|自然 fire)`.
# mawk 1.3.4 — the default awk on Ubuntu, CI's included — cannot compile it
# ("REcompile() - panic: values still on machine stack", exit 100), the `|| true`
# after it swallowed that, and SELF_CONTRA was always empty: a violation planted
# in the source left the suite green (#451). It is now written with index() and
# substr() only — no interval expression, no multi-byte bracket — and run under
# LC_ALL=C so mawk, gawk and BSD awk all count the same thing, bytes:
#   win  = 120 bytes after `idd-implement` in which the attribution must start
#          (40 characters of CJK; wider than 40 for ASCII, which only catches more)
#   gate = 60 bytes between 的 and 閘門 (20 characters), never across a 。
# The awk's exit status is asserted, so a program an awk cannot run is a failure.
self_contra() {   # $1 = file → "file:line: text" for each line that attributes EnterPlanMode to idd-implement
  LC_ALL=C awk -v win=120 -v gate=60 '
    function attributed(l,    rest, i, w, tail, off, j, k, seg, g) {
      rest = l
      while ((i = index(rest, "idd-implement")) > 0) {
        rest = substr(rest, i + length("idd-implement"))
        w = substr(rest, 1, win)
        if (index(w, "native") || index(w, "自然 fire")) return 1
        tail = rest; off = 0
        while ((j = index(tail, "的")) > 0 && off + j <= win) {
          off += j + length("的") - 1
          tail = substr(tail, j + length("的"))
          k = index(tail, "。")
          seg = (k ? substr(tail, 1, k - 1) : tail)
          g = index(seg, "閘門")
          if (g && g - 1 <= gate) return 1
        }
      }
      return 0
    }
    { l = tolower($0) }
    # the refuted claim being QUOTED in a correction note is not the claim
    l ~ /修正紀錄|推翻|原本|過去把|not in .idd-implement|不在 .idd-implement/ { next }
    index(l, "enterplanmode") && attributed(l) { print FILENAME ":" NR ": " $0 }
  ' "$1" </dev/null
}
SELF_CONTRA=$(self_contra "$NORMATIVE_FILE"); SELF_CONTRA_RC=$?
assert_exit "the self-contradiction check ran (awk exit 0)" 0 "$SELF_CONTRA_RC"
require "the normative source never attributes EnterPlanMode to idd-implement" \
  bash -c '[ -z "$0" ] || { printf "%s\n" "$0"; exit 1; }' "$SELF_CONTRA"

# POSITIVE CONTROL for that rule (#451). Without one, an awk that prints nothing
# for any reason — cannot compile, wrong file, a pattern that matches nothing —
# is indistinguishable from a clean source. Each line below is a file of its own,
# so a hit or a miss is attributable to exactly one sentence.
sc_hits() {   # $1 = one line of text → number of lines the rule reports for it
  printf '%s\n' "$1" > "$SC_DIR/sc-case.md"
  self_contra "$SC_DIR/sc-case.md" | grep -c . || true
}
assert_eq "self-contra control: the planted English attribution is caught" "1" \
  "$(sc_hits 'Attended Plan tier: EnterPlanMode fires as idd-implement native behaviour.')"
assert_eq "self-contra control: mixed case is caught" "1" \
  "$(sc_hits 'ENTERPLANMODE is IDD-IMPLEMENT Native behaviour.')"
assert_eq "self-contra control: the Chinese gate attribution is caught" "1" \
  "$(sc_hits 'Attended 模式下 EnterPlanMode 是 `idd-implement` 的原生閘門。')"
assert_eq "self-contra control: the 自然 fire attribution is caught" "1" \
  "$(sc_hits 'EnterPlanMode 會在 idd-implement 裡自然 fire。')"
assert_eq "self-contra control: a second idd-implement on the line is checked too" "1" \
  "$(sc_hits 'idd-implement 之後是 verify；EnterPlanMode 則是 idd-implement 的 native 行為。')"
# …and the lines that say the CORRECT thing stay quiet, or the rule cries wolf.
assert_eq "self-contra control: naming both while routing correctly is quiet" "0" \
  "$(sc_hits 'Plan -> /idd-plan, which owns the EnterPlanMode gate and then chains to idd-implement.')"
assert_eq "self-contra control: a correction note quoting the old claim is quiet" "0" \
  "$(sc_hits '修正紀錄：過去把 EnterPlanMode 寫成 idd-implement 的 native 行為，已改。')"
assert_eq "self-contra control: 'not in idd-implement' is quiet" "0" \
  "$(sc_hits 'The EnterPlanMode gate is not in `idd-implement`; it is native to /idd-plan.')"
assert_eq "self-contra control: a gate in the NEXT sentence is not attributed" "0" \
  "$(sc_hits 'EnterPlanMode：先跑 idd-implement 的流程。閘門在 /idd-plan。')"
assert_eq "self-contra control: an attribution word far beyond the window is quiet" "0" \
  "$(sc_hits "EnterPlanMode. idd-implement $(printf 'x%.0s' $(seq 1 130)) native")"
assert_eq "self-contra control: no EnterPlanMode on the line, no finding" "0" \
  "$(sc_hits 'TDD is idd-implement native behaviour.')"

# ── the scan sees what the repo has, not what the disk has (#335) ──
#
# `$ROOT` on a working machine also holds files git ignores: spectra's
# `.spectra/snapshots/` (frozen copies of old specs) and idd-worktree.sh's
# `.claude/worktrees/idd-<N>/` (a whole second checkout, normative source
# included). Scanned from disk, each one is a restatement nobody committed —
# green on a clean checkout, red on every machine that ran spectra. Ignored
# files must stay out; untracked ones that are not ignored must stay in, or the
# scope canaries below could no longer be planted. Checked in a throwaway repo,
# never by planting files in the real one.
GI_REPO=$(git_fixture_mktemp) || exit 1
git_fixture_init "$GI_REPO"
(
  printf '.spectra/\n' > "$GI_REPO/.gitignore" &&
  mkdir -p "$GI_REPO/.spectra/snapshots/old/specs" "$GI_REPO/notes" &&
  RESTATEMENT='Under unattended mode a Plan tier issue still reaches EnterPlanMode via Phase 3a.' &&
  printf '%s\n' "$RESTATEMENT" > "$GI_REPO/.spectra/snapshots/old/specs/gi-ignored.md" &&
  printf '%s\n' "$RESTATEMENT" > "$GI_REPO/notes/gi-loose.md" &&
  printf '%s\n' "$RESTATEMENT" > "$GI_REPO/gi-committed.md" &&
  # the git branch's own -i and -z: an upper-case claim, and a non-ASCII name
  printf '%s\n' 'PLAN TIER, unattended: EnterPlanMode still fires via Phase 3a.' > "$GI_REPO/notes/gi-upper.md" &&
  printf '%s\n' "$RESTATEMENT" > "$GI_REPO/notes/計畫-gi.md" &&
  git -C "$GI_REPO" add .gitignore gi-committed.md &&
  git -C "$GI_REPO" commit -q -m init
) || fail "#335: throwaway repo set up" "git add/commit in $GI_REPO failed"
require "#335: the throwaway repo has a commit" git -C "$GI_REPO" cat-file -e HEAD
GI_SEEN=$(restating_files "$GI_REPO" || true)
assert_eq "#335: a restatement in a gitignored path is not reported" \
  "0" "$(printf '%s\n' "$GI_SEEN" | grep -c 'gi-ignored.md' || true)"
assert_eq "#335: an untracked, not-ignored restatement is still reported" \
  "1" "$(printf '%s\n' "$GI_SEEN" | grep -c 'notes/gi-loose.md' || true)"
assert_eq "#335: a committed restatement is still reported" \
  "1" "$(printf '%s\n' "$GI_SEEN" | grep -c 'gi-committed.md' || true)"
assert_eq "#335: an upper-case restatement is reported (git grep -i)" \
  "1" "$(printf '%s\n' "$GI_SEEN" | grep -c 'notes/gi-upper.md' || true)"
assert_eq "#335: a non-ASCII file name is reported as written (git grep -z)" \
  "1" "$(printf '%s\n' "$GI_SEEN" | grep -cF "$GI_REPO/notes/計畫-gi.md" || true)"

# ── the scan SCOPE has to have weight ──
#
# `ROOT` is the repo root so that `docs/` and `openspec/` are covered -- and
# reverting it to `$PLUGIN` (which drops both) turned NOTHING red, because every
# planted control lived under the plugin. Round 2's surviving violation was in
# `openspec/specs/`; round 12's was in `docs/`. A scope with no control is a
# scope that will be narrowed by the next person who finds it noisy.
for SCOPE_DIR in "$ROOT/docs" "$ROOT/openspec/specs"; do
  if [ ! -d "$SCOPE_DIR" ]; then
    fail "scope control: $SCOPE_DIR exists" "the scan claims to cover it"
    continue
  fi
  SC="$SCOPE_DIR/.plan-routing-scope-canary.$$-${RANDOM}.md"
  SCOPE_CANARIES+=("$SC")   # registered BEFORE it exists, so a signal mid-loop removes it (#451)
  printf '%s\n' \
    '# canary' \
    '- **Mode**: Unattended' \
    '- Plan tier routes through EnterPlanMode' > "$SC"
  # The scan honors the user's ignore rules; if they hide the canary path, the
  # control cannot say anything — report that instead of a false red.
  if as_user git -C "$ROOT" check-ignore -q "$SC" 2>/dev/null; then
    echo "  SKIP scope control: ${SCOPE_DIR#$ROOT/} — the canary path is ignored by local excludes ($(as_user git -C "$ROOT" check-ignore -v "$SC" | cut -f1))"
  elif as_user restating_files "$ROOT" | grep -q 'plan-routing-scope-canary'; then
    pass "scope control: a restatement planted in ${SCOPE_DIR#$ROOT/} is detected"
  else
    fail "scope control: a restatement planted in ${SCOPE_DIR#$ROOT/} is detected" \
         "the scan does not actually reach ${SCOPE_DIR#$ROOT/}"
  fi
  rm -f "$SC"
done

print_summary "plan-routing-consistency"
exit $?
