#!/bin/bash
# skill-arg-parsing — the flag-parsing blocks of idd-all, idd-all-chain and idd-clarify read every argument
# under both bash and zsh (#598). Claude Code's Bash tool runs zsh, whose arrays start at 1: an index loop from 0
# never reads the last argument there.
#
# Each skill marks its parsing block with `# >>> arg-parse` and `# <<< arg-parse`; the suite runs that block
# under each shell with the arguments of the spec Examples and compares what it parsed.
#
# spec-example: idd-pr-hitl-modes / idd-all reads the last argument in both shells
# spec-example: idd-all-chain / idd-all-chain reads the last argument in both shells
# spec-example: idd-clarify / idd-clarify reads the last argument in both shells

HERE=$(cd "$(dirname "$0")" && pwd)
SKILLS=$(cd "$HERE/../../../skills" && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "  ✓ $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  ✗ $1"; [ -n "${2:-}" ] && printf '      %s\n' "$2"; }

# extract <skill> → $WORK/<skill>.sh, the lines strictly between the two markers; a missing or doubled marker fails
extract() {
  local f="$SKILLS/$1/SKILL.md" out="$WORK/$1.sh"
  local starts ends
  starts=$(grep -c '^# >>> arg-parse$' "$f" 2>/dev/null); ends=$(grep -c '^# <<< arg-parse$' "$f" 2>/dev/null)
  if [ "$starts" != 1 ] || [ "$ends" != 1 ]; then
    bad "$1: exactly one '# >>> arg-parse' and one '# <<< arg-parse' line in SKILL.md (found $starts and $ends)"
    return 1
  fi
  awk '/^# <<< arg-parse$/{f=0} f{print} /^# >>> arg-parse$/{f=1}' "$f" > "$out"
  [ -s "$out" ] || { bad "$1: the arg-parse block is empty"; return 1; }
}

# shrun <shell> <script> <$0> <args...> — run a script under one shell.
# #638: zsh starts with -f (no user startup files) and with KSH_ARRAYS off. A ~/.zshenv that turns KSH_ARRAYS on
# makes zsh arrays start at 0; an index loop from 0 then reads every argument, and the zsh half of this suite
# would pass on the very loop #598 removed. /etc/zshenv is still read under -f, so the option is also turned off
# by name before the script.
shrun() {
  local sh="$1" script="$2"; shift 2
  case "$sh" in
    zsh) zsh -f -c "unsetopt KSH_ARRAYS
$script" "$@" ;;
    *)   "$sh" -c "$script" "$@" ;;
  esac
}

# run <shell> <skill> <print-expression> <args...> — run the block, then print the parsed values on one line
run() {
  local sh="$1" skill="$2" show="$3"; shift 3
  # the block sees only the skill's arguments as "$@"; the file and the print expression are taken off first
  shrun "$sh" 'abort() { echo "ABORT: $*"; exit 9; }
__F=$1; __S=$2; shift 2
. "$__F"
eval "$__S"' _ "$WORK/$skill.sh" "$show" "$@" 2>&1
}

# check <skill> <print-expression> <expected> <args...> — same result under bash and zsh
check() {
  local skill="$1" show="$2" want="$3"; shift 3
  local sh got
  for sh in bash zsh; do
    got=$(run "$sh" "$skill" "$show" "$@" | tail -1)
    if [ "$got" = "$want" ]; then ok "$skill under $sh: $* → $want"
    else bad "$skill under $sh: $*" "expected: $want"$'\n'"      got:      $got"; fi
  done
}

command -v zsh >/dev/null 2>&1 || { echo "skill-arg-parsing: zsh is not installed — cannot check the zsh half"; exit 1; }

# #638: every zsh this suite starts would read a startup file that turns KSH_ARRAYS on, if it read startup files.
# The three checks below show that the file does what a user's ~/.zshenv could do, that shrun is not affected by
# it, and that the index loop #598 removed is then seen to lose the last argument.
echo "── the zsh half does not depend on the user's startup files (#638)"
mkdir -p "$WORK/zdot"
printf 'setopt KSH_ARRAYS\n' > "$WORK/zdot/.zshenv"
export ZDOTDIR="$WORK/zdot"
KSH_Q='[[ -o ksharrays ]] && echo on || echo off'
OLD_LOOP='ARGS=("$@"); LAST=""; for ((i=0; i<${#ARGS[@]}; i++)); do LAST=${ARGS[$i]}; done; echo "last=$LAST"'
GOT=$(zsh -c "$KSH_Q" 2>&1)
if [ "$GOT" = on ]; then ok "a zsh started the plain way reads the startup file: KSH_ARRAYS is on"
else bad "a zsh started the plain way reads the startup file: KSH_ARRAYS is on" "got: $GOT"; fi
GOT=$(shrun zsh "$KSH_Q" _ 2>&1)
if [ "$GOT" = off ]; then ok "the suite's zsh has KSH_ARRAYS off with that startup file in place"
else bad "the suite's zsh has KSH_ARRAYS off with that startup file in place" "got: $GOT"; fi
GOT=$(zsh -c "$OLD_LOOP" _ '#5' --review 2>&1)
if [ "$GOT" = "last=--review" ]; then ok "with the startup file, a plain zsh reads the last argument through the old index loop (the defect is hidden)"
else bad "with the startup file, a plain zsh reads the last argument through the old index loop (the defect is hidden)" "got: $GOT"; fi
GOT=$(shrun zsh "$OLD_LOOP" _ '#5' --review 2>&1)
if [ "$GOT" = "last=#5" ]; then ok "the suite's zsh shows the old index loop losing the last argument"
else bad "the suite's zsh shows the old index loop losing the last argument" "got: $GOT"; fi

echo "── idd-all Step 0.2"
if extract idd-all; then
  SHOW='echo "review=$REVIEW_FLAG stop=$STOP_FLAG pr=$PR_FLAG cwd=$CWD_FLAG"'
  check idd-all "$SHOW" "review=--review stop= pr= cwd=" '#5' --review
  check idd-all "$SHOW" "review= stop=early pr= cwd=" '#5' --stop=early
  check idd-all "$SHOW" "review= stop=exhaustive-all pr=--pr cwd=" '#5' --stop exhaustive-all --pr
  check idd-all "$SHOW" "review= stop= pr= cwd=/tmp/x" '#5' --cwd=/tmp/x
  check idd-all "$SHOW" "review=--review stop= pr=--no-pr cwd=/tmp/y" --cwd /tmp/y '#5' --no-pr --review
  check idd-all "$SHOW" "ABORT: --stop needs a value: early, exhaustive-blocking or exhaustive-all" '#5' --stop --review
  check idd-all "$SHOW" "ABORT: Conflicting flags: '--pr' and '--no-pr' both passed. Pick one." '#5' --pr --no-pr
  # #598 round 1: the flags that choose the mode, read when they come last; --stop twice, in either spelling
  SHOW2='echo "chain=$IN_CHAIN pr=$PR_FLAG stop=$STOP_FLAG"'
  check idd-all "$SHOW2" "chain=1 pr= stop=" '#5' --in-chain
  check idd-all "$SHOW2" "chain= pr=--no-pr stop=" '#5' --no-pr
  STOP_TWICE="ABORT: --stop was given more than once; give one of early, exhaustive-blocking or exhaustive-all"
  check idd-all "$SHOW2" "$STOP_TWICE" '#5' --stop=early --stop early
  check idd-all "$SHOW2" "$STOP_TWICE" '#5' --stop early --stop=early
  # #638: two refusals the spec keeps. Before these rows, taking either branch out of Step 0.2 left the suite passing.
  # --in-chain with --pr, in both orders (each order is refused by its own branch of the block)
  check idd-all "$SHOW2" "ABORT: Conflicting flags: '--in-chain' and '--pr' cannot be combined. --in-chain implies (direct-commit, unattended); pick one." '#5' --in-chain --pr
  check idd-all "$SHOW2" "ABORT: Conflicting flags: '--in-chain' and '--pr' cannot be combined. Pick one." '#5' --pr --in-chain
  # a --stop value outside the three
  check idd-all "$SHOW2" "ABORT: --stop must be early, exhaustive-blocking or exhaustive-all (got 'invalid')" '#5' --stop=invalid
  check idd-all "$SHOW2" "ABORT: --stop must be early, exhaustive-blocking or exhaustive-all (got 'invalid')" '#5' --stop invalid
  # #914: --one-pr: the first issue is the main one, the others go to Step 0.7; without the flag that value is none
  # spectra-scenario: idd-all-issue-group / Which calls start a group / what Step 0.2 makes of a call
  SHOW3='echo "pr=$PR_FLAG main=$GROUP_MAIN group=$GROUP_ISSUES"'
  check idd-all "$SHOW3" "pr=--pr main=80 group=82 8" '#80' '#82' '#8' --one-pr
  check idd-all "$SHOW3" "pr=--pr main=80 group=82" --one-pr '#80' '#82' '#80' '#82' --pr
  check idd-all "$SHOW3" "pr= main=80 group=none" '#80' '#82'
  check idd-all "$SHOW3" "pr= main=5 group=none" '#5'
  check idd-all "$SHOW3" "ABORT: --one-pr needs two or more different issues (#N #M)" '#80' '#80' --one-pr
  ONE_PR_ALONE="ABORT: --one-pr puts several issues into one pull request: it does not go with --no-pr or --in-chain"
  check idd-all "$SHOW3" "$ONE_PR_ALONE" '#80' '#82' --one-pr --no-pr
  check idd-all "$SHOW3" "$ONE_PR_ALONE" '#80' '#82' --in-chain --one-pr
  check idd-all "$SHOW3" "ABORT: unknown flag '--one-prs' — to put the named issues into one pull request, pass --one-pr" '#80' '#82' --one-prs
fi

# spec-example: idd-pr-hitl-modes / keep or delete by flag and config
echo "── idd-all Step 0.2: the merged branch (#644)"
# extract_marked <skill> <marker> → $WORK/<skill>-<marker>.sh, the lines strictly between `# >>> <marker>` and `# <<< <marker>`
extract_marked() {
  local f="$SKILLS/$1/SKILL.md" out="$WORK/$1-$2.sh"
  local starts ends
  starts=$(grep -c "^# >>> $2\$" "$f" 2>/dev/null); ends=$(grep -c "^# <<< $2\$" "$f" 2>/dev/null)
  if [ "$starts" != 1 ] || [ "$ends" != 1 ]; then
    bad "$1: exactly one '# >>> $2' and one '# <<< $2' line in SKILL.md (found $starts and $ends)"
    return 1
  fi
  awk -v a="# >>> $2" -v b="# <<< $2" '$0 == b {f=0} f {print} $0 == a {f=1}' "$f" > "$out"
  [ -s "$out" ] || { bad "$1: the $2 block is empty"; return 1; }
}
# check_mb <config JSON, or - for no config file> <expected last line> <text the warning names, or - for no warning> <args...>
check_mb() {
  local cfg="$1" want="$2" warn="$3"; shift 3
  local sh out got path=""
  if [ "$cfg" != - ]; then path="$WORK/cfg.json"; printf '%s' "$cfg" > "$path"; fi
  for sh in bash zsh; do
    out=$(run "$sh" idd-all "CONFIG_PATH='$path'; . '$WORK/idd-all-merged-branch.sh'; echo \"mb=\$MERGED_BRANCH review=\$REVIEW_FLAG\"" "$@")
    got=$(printf '%s\n' "$out" | tail -1)
    if [ "$got" = "$want" ]; then ok "merged branch under $sh: $* with config $cfg → $want"
    else bad "merged branch under $sh: $* with config $cfg" "expected: $want"$'\n'"      got:      $got"; fi
    if [ "$warn" = - ]; then
      case "$out" in *"⚠"*) bad "merged branch under $sh: $* with config $cfg: no warning expected" "$out" ;;
                     *) ok "merged branch under $sh: $* with config $cfg: no warning" ;; esac
    else
      case "$out" in *"⚠"*"$warn"*) ok "merged branch under $sh: config $cfg: the warning names $warn" ;;
                     *) bad "merged branch under $sh: config $cfg: a warning that names $warn" "$out" ;; esac
    fi
  done
}
if extract idd-all && extract_marked idd-all merged-branch; then
  check_mb - "mb=delete review=" - '#5'
  check_mb '{"pr_policy": "always"}' "mb=delete review=" - '#5'
  check_mb '{"merged_branch": "delete"}' "mb=delete review=" - '#5'
  check_mb '{"merged_branch": "keep"}' "mb=keep review=" - '#5'
  check_mb '{"merged_branch": "Keep"}' "mb=keep review=" '"Keep"' '#5'
  check_mb '{"merged_branch": "no"}' "mb=keep review=" '"no"' '#5'
  check_mb '{"merged_branch": false}' "mb=keep review=" 'false' '#5'
  check_mb '{"merged_branch": 0}' "mb=keep review=" '0' '#5'
  check_mb '{"merged_branch": {"a": 1}}' "mb=keep review=" '{"a":1}' '#5'
  check_mb - "mb=keep review=" - '#5' --keep-branch
  check_mb '{"merged_branch": "delete"}' "mb=keep review=" - '#5' --keep-branch
  check_mb - "mb=keep review=--review" - --keep-branch '#5' --review
  # verify r1 of #644: a config file that is not exactly one JSON object keeps the branch, with a warning
  check_mb '' "mb=keep review=" 'one JSON object' '#5'
  check_mb '   ' "mb=keep review=" 'one JSON object' '#5'
  check_mb '{"merged_branch": "delete"} {"pr_policy": "always"}' "mb=keep review=" 'one JSON object' '#5'
  check_mb '[]' "mb=keep review=" 'one JSON object' '#5'
  check_mb '{"merged_branch": "keep"' "mb=keep review=" 'unreadable' '#5'
  # … and a flag that begins with --keep and is not --keep-branch stops the run: a typo must not end in a deletion
  for near in --keep-branches --keep-branch=yes --keep; do
    check idd-all 'echo "keep=$KEEP_BRANCH"' "ABORT: unknown flag '$near' — to keep the run's branch after the merge, pass --keep-branch" '#5' "$near"
  done
  # … and the block stops by itself: with no abort defined before it, exit 64 (verify r2 #6 of #644)
  for near in --keep-branches --keep-branch=yes --keep; do
    for sh in bash zsh; do
      OUT=$(shrun "$sh" '__F=$1; shift; . "$__F"; echo "reached keep=$KEEP_BRANCH"' _ "$WORK/idd-all.sh" '#5' "$near" 2>&1); RC=$?
      case "$RC:$OUT" in
        *reached*) bad "idd-all under $sh, no abort defined before the block: $near stops" "exit $RC: $OUT" ;;
        64:*--keep-branch*) ok "idd-all under $sh, no abort defined before the block: $near stops with 64 and names --keep-branch" ;;
        *) bad "idd-all under $sh, no abort defined before the block: $near stops with 64 and names --keep-branch" "exit $RC: $OUT" ;;
      esac
    done
  done
  check idd-all 'echo "keep=$KEEP_BRANCH"' "keep=1" '#5' --keep-branch
  # #629: a mistyped flag is not ignored: the person believes the run goes on without the seat
  check idd-all 'echo "accept=$ACCEPT_NO_XM"' "accept=1" '#5' --accept-no-cross-model
  check idd-all 'echo "accept=$ACCEPT_NO_XM"' "accept=" '#5'
  # the same two rows with a config file that has no such field
  check_mb '{"pr_policy": "always"}' "mb=keep review=" - '#5' --keep-branch
  check_mb '{"pr_policy": "always"}' "mb=keep review=--review" - --keep-branch '#5' --review
  # the notice the run prints, and a config file that is not JSON (not in the Example: it falls on the keeping side)
  NOTICE=$(run bash idd-all "CONFIG_PATH=''; . '$WORK/idd-all-merged-branch.sh'" '#5' --keep-branch)
  case "$NOTICE" in *"→ Merged branch: keep — flag=--keep-branch"*) ok "the notice names the value and where it came from" ;;
                    *) bad "the notice names the value and where it came from" "$NOTICE" ;; esac
  check_mb '{not json' "mb=keep review=" 'unreadable' '#5'
fi

echo "── idd-all-chain Step 0.1"
if extract idd-all-chain; then
  SHOW='echo "roots=${ROOT_ISSUES_SORTED[*]} traversal=$TRAVERSAL review=$REVIEW_FLAG cwd=$CWD_FLAG lowest=$LOWEST_ROOT"'
  check idd-all-chain "$SHOW" "roots=7 12 traversal=bfs review= cwd= lowest=7" '#12' '#7' --bfs
  check idd-all-chain "$SHOW" "roots=3 traversal=dfs review=--review cwd= lowest=3" '#3' --review
  check idd-all-chain "$SHOW" "roots=3 9 traversal=dfs review= cwd=/tmp/x lowest=3" '#3' --cwd /tmp/x '#9'
  # spec-example: idd-all-chain / the flag of a chain reaches its sub-runs
  SUB=$(sed -n 's/^  Skill(skill="issue-driven-dev:idd-all", args=\(".*"\))$/\1/p' "$SKILLS/idd-all-chain/SKILL.md")
  PASSED="CURRENT=3 CWD=/c; printf '%s' $SUB"
  check idd-all-chain "$PASSED" "#3 --in-chain --cwd /c --accept-no-cross-model" '#3' --accept-no-cross-model
  check idd-all-chain "$PASSED" "#3 --in-chain --cwd /c --review --accept-no-cross-model" --accept-no-cross-model '#3' --review
  check idd-all-chain "$PASSED" "#3 --in-chain --cwd /c" '#3'
fi

echo "── idd-clarify Step 1"
if extract idd-clarify; then
  # spec-example: idd-clarify / the argument block stops by itself
  # #437: the block stops by itself, with no abort defined before it
  for sh in bash zsh; do
    for bad_args in '' '#12abc'; do
      OUT=$(shrun "$sh" '__F=$1; shift; . "$__F"; echo "reached number=$NUMBER"' _ "$WORK/idd-clarify.sh" ${bad_args:+"$bad_args"} 2>&1); RC=$?
      case "$RC:$OUT" in
        64:*reached*) bad "idd-clarify under $sh: '$bad_args' stops with 64" "$OUT" ;;
        64:ABORT:*) ok "idd-clarify under $sh, no abort defined before the block: '$bad_args' stops with 64" ;;
        *) bad "idd-clarify under $sh, no abort defined before the block: '$bad_args' stops with 64" "exit $RC: $OUT" ;;
      esac
    done
  done
  SHOW='echo "n=$NUMBER action=$STATUS_ACTION row=$STATUS_ROW_IDX reason=$STATUS_REASON cwd=$CWD_FLAG"'
  check idd-clarify "$SHOW" "n=8 action=resolved row=2 reason=checked cwd=" '#8' --status resolved=2,checked
  check idd-clarify "$SHOW" "n=8 action= row= reason= cwd=/tmp/x" --cwd=/tmp/x '#8'
  check idd-clarify "$SHOW" "n=8 action=dismissed row=3 reason= cwd=" '#8' --status dismissed=3
  check idd-clarify "$SHOW" "n=8 action= row= reason= cwd=/tmp/x" '#8' --cwd /tmp/x     # #598 round 1: --cwd <value>
  # a value that would be read as an issue number if --cwd did not take it: the value is taken, not read again
  check idd-clarify "$SHOW" "n=8 action= row= reason= cwd=#scratch" '#8' --cwd '#scratch'
  # spectra-scenario: idd-clarify / Several rows in one call / every --status reaches the helper
  # #422: every --status is kept, in the order given; one without a value is kept too, so the helper refuses it
  ALL='printf "%s" "${#STATUS_ARGS[@]}"; for a in "${STATUS_ARGS[@]}"; do printf "|%s" "$a"; done; echo'
  check idd-clarify "$ALL" "4|--status|resolved=1,a b|--status|dismissed=3" '#8' --status 'resolved=1,a b' --status dismissed=3
  check idd-clarify "$ALL" "2|--status|" '#8' --status
  check idd-clarify "$ALL" "0" '#8'
fi

echo
echo "PASS: $PASS"
echo "FAIL: $FAIL"
[ "$FAIL" -eq 0 ]
