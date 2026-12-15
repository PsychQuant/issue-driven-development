#!/usr/bin/env bash
# close-routing-outcome — idd-close Step 4.5 decides the routing outcome from the
# pull request's `state` (#601). The block used to read `gh pr view --json merged`,
# a field gh does not have: gh failed, the error went to /dev/null, and every
# merged pull request was recorded as `abandoned`.
#
# The skill marks the block with `# >>> routing-outcome` and `# <<< routing-outcome`;
# this suite runs that text as written, under bash and zsh, the
# shell of Claude Code's Bash tool, against a stand-in `gh` that refuses unknown
# --json fields the way gh does, and a stand-in `idd-route` that records its call.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL="$HERE/../../../skills/idd-close/SKILL.md"
. "$HERE/../../lib/assert-helpers.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
BLOCK="$WORK/block.sh"

echo "close-routing-outcome: idd-close Step 4.5"

assert_eq "one '# >>> routing-outcome' line in the skill" 1 "$(grep -c '^# >>> routing-outcome$' "$SKILL")"
assert_eq "one '# <<< routing-outcome' line in the skill" 1 "$(grep -c '^# <<< routing-outcome$' "$SKILL")"
awk '/^# <<< routing-outcome$/{f=0} f{print} /^# >>> routing-outcome$/{f=1}' "$SKILL" > "$BLOCK"
require "the block is not empty" test -s "$BLOCK"
refute  "the block does not ask gh for a 'merged' field" grep -qE -- '--json[ =]+merged( |$)' "$BLOCK"

# --- stand-ins ----------------------------------------------------------------
STUB="$WORK/bin"; mkdir -p "$STUB"
cat > "$STUB/gh" <<'GH'
#!/usr/bin/env bash
# gh pr view N --repo R --json FIELDS -q EXPR. The field list is the part of
# `gh pr view --json` this block may use; anything else fails as gh does.
printf '%s\n' "$*" >> "$GH_LOG"
fields=""; prev=""
for a in "$@"; do [ "$prev" = "--json" ] && fields="$a"; prev="$a"; done
case "$fields" in
  state|mergedAt|mergeCommit|number|url) ;;
  *) echo "Unknown JSON field: \"$fields\"" >&2; exit 1 ;;
esac
case "${GH_PR_STATE:-}" in
  fail) echo "gh: could not resolve to a PullRequest" >&2; exit 1 ;;
  *) printf '%s\n' "$GH_PR_STATE" ;;
esac
GH
cat > "$STUB/idd-route" <<'ROUTE'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$ROUTE_LOG"
ROUTE
chmod +x "$STUB/gh" "$STUB/idd-route"

# run <shell> <pr-number> <gh state> — runs the block; ROUTE_LOG holds what idd-route was given
run() {
  local f=""; [ "$1" = zsh ] && f=-f   # zsh -f: without it zsh reads ~/.zshenv, which can put the real gh before the stub
  : > "$WORK/gh.log"; : > "$WORK/route.log"
  ( cd "$WORK" && PATH="$STUB:$PATH" GH_LOG="$WORK/gh.log" ROUTE_LOG="$WORK/route.log" GH_PR_STATE="$3" \
      PR_NUMBER="$2" NUMBER=42 GITHUB_REPO=owner/repo "$1" $f "$BLOCK" ) > "$WORK/out.txt" 2> "$WORK/err.txt"
}
outcome() { sed -n 's/.*--outcome \([a-z_]*\).*/\1/p' "$WORK/route.log"; }

# zsh is required, as in the other suites that run skill blocks (tests.yml installs it).
SHELLS="bash zsh"
require "zsh is installed (the block is checked under bash and zsh)" command -v zsh
command -v zsh >/dev/null 2>&1 || SHELLS="bash"

for sh in $SHELLS; do
  run "$sh" 7 MERGED
  assert_eq   "$sh: a merged pull request is recorded as merged" merged "$(outcome)"
  assert_grep "$sh: ...for the issue and its repository" "--issue 42 --issue-repo owner/repo" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and gh was asked for the state of that pull request" "pr view 7 --repo owner/repo --json state" "$(cat "$WORK/gh.log")"

  run "$sh" 7 CLOSED
  assert_eq   "$sh: a pull request closed without a merge is recorded as abandoned" abandoned "$(outcome)"
  run "$sh" 7 OPEN
  assert_eq   "$sh: an open pull request is recorded as abandoned" abandoned "$(outcome)"

  run "$sh" 7 fail
  assert_eq   "$sh: gh fails → no outcome is written" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and one line says why" "routing outcome not recorded: the state of PR #7 could not be read" "$(cat "$WORK/err.txt")"
  run "$sh" 7 ""
  assert_eq   "$sh: gh prints nothing → no outcome is written" "" "$(cat "$WORK/route.log")"
  run "$sh" 7 "true"
  assert_eq   "$sh: gh prints a word that is not a state → no outcome is written" "" "$(cat "$WORK/route.log")"

  run "$sh" "" MERGED
  assert_eq   "$sh: no pull request → abandoned, as before" abandoned "$(outcome)"
  assert_eq   "$sh: ...and gh is not asked" "" "$(cat "$WORK/gh.log")"
done

# idd-route not installed → the step does nothing and does not fail
if PATH="/usr/bin:/bin" command -v idd-route >/dev/null 2>&1; then
  echo "  (idd-route is installed in /usr/bin or /bin: the not-installed case is not run here)"
else
  : > "$WORK/gh.log"
  mkdir -p "$WORK/only-gh"; cp "$STUB/gh" "$WORK/only-gh/gh"
  ( cd "$WORK" && PATH="$WORK/only-gh:/usr/bin:/bin" GH_LOG="$WORK/gh.log" GH_PR_STATE=MERGED PR_NUMBER=7 NUMBER=42 GITHUB_REPO=owner/repo bash "$BLOCK" ) >/dev/null 2>&1
  assert_exit "without idd-route the block exits 0" 0 $?
  assert_eq   "...and gh is not asked" "" "$(cat "$WORK/gh.log")"
fi

# the reference that shows the same step must not show the field gh does not have
REF="$HERE/../../../references/agent-routing.md"
refute "references/agent-routing.md does not ask gh for a 'merged' field" grep -qE -- '--json[ =]+merged( |$)' "$REF"

print_summary
