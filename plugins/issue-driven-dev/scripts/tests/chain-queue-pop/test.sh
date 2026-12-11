#!/usr/bin/env bash
# test.sh — idd-all-chain Phase 1 takes the front of the queue the same way in
# bash and zsh (PsychQuant/issue-driven-development#606)
#
# The loop read the next issue with `${QUEUE[0]}`. zsh arrays start at 1, so in
# zsh — the shell of Claude Code's Bash tool — CURRENT was empty on every
# iteration while the pop still removed the front element: no queued issue was
# ever processed. The two lines between `# >>> queue-pop` and `# <<< queue-pop`
# in skills/idd-all-chain/SKILL.md are run here as written, in both shells.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL="$HERE/../../../skills/idd-all-chain/SKILL.md"

. "$HERE/../../lib/assert-helpers.sh"

W="$(mktemp -d)" || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT

awk '
  /^[[:space:]]*# <<< queue-pop[[:space:]]*$/ { exit }
  inblk { print }
  /^[[:space:]]*# >>> queue-pop[[:space:]]*$/ { inblk = 1 }
' "$SKILL" > "$W/pop.sh"
assert_true "block found between the queue-pop markers" '[ -s "$W/pop.sh" ]'
assert_true "the block sets CURRENT and pops QUEUE" \
  'grep -q "CURRENT=" "$W/pop.sh" && grep -q "QUEUE=(" "$W/pop.sh"'
assert_true "the block no longer reads \${QUEUE[0]} outside a comment" \
  '! grep -v "^[[:space:]]*#" "$W/pop.sh" | grep -qF "QUEUE[0]"'

# drain <shell> <queue items...> → the order the loop processes them in, then the
# queue length at the end: "a b c|0". The loop shape is the SKILL's own.
drain() {
  local sh="$1"; shift
  "$sh" -c '
    __F=$1; shift
    QUEUE=("$@")
    SEEN=""
    GUARD=0
    while [ ${#QUEUE[@]} -gt 0 ] && [ $GUARD -lt 20 ]; do
      GUARD=$((GUARD + 1))
      . "$__F"
      SEEN="$SEEN${SEEN:+ }[$CURRENT]"
    done
    printf "%s|%s" "$SEEN" "${#QUEUE[@]}"
  ' _ "$W/pop.sh" "$@" 2>&1
}

require "zsh is installed (the loop runs in the user's shell, usually zsh)" command -v zsh

for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || continue
  assert_eq "$sh: three queued issues are each processed once, in order" "[12] [7] [30]|0" "$(drain "$sh" 12 7 30)"
  assert_eq "$sh: a one-issue queue processes that issue"                "[5]|0"            "$(drain "$sh" 5)"
  assert_eq "$sh: two issues"                                            "[5] [6]|0"        "$(drain "$sh" 5 6)"

  # A spawn pushed to the front (DFS) or the back (BFS) between pops is the next / last one taken.
  out="$("$sh" -c '
    __F=$1; QUEUE=(3 9)
    . "$__F"; A=$CURRENT
    QUEUE=(41 "${QUEUE[@]}")
    . "$__F"; B=$CURRENT
    QUEUE+=(42)
    . "$__F"; C=$CURRENT
    . "$__F"; D=$CURRENT
    printf "%s %s %s %s|%s" "$A" "$B" "$C" "$D" "${#QUEUE[@]}"
  ' _ "$W/pop.sh" 2>&1)"
  assert_eq "$sh: front push is taken next, back push last" "3 41 9 42|0" "$out"
done

print_summary "chain-queue-pop"
