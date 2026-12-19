#!/usr/bin/env bash
# Local session state belongs in the clone's shared excludes, never .gitignore.
# Reuse the canonical marker writer; linked worktrees share this common git dir.
idd_exclude_lines() { # repo marker pattern…
  local repo="$1" marker="$2" common target scripts
  shift 2
  common="$(git -C "$repo" rev-parse --git-common-dir 2>/dev/null)" || return 1
  case "$common" in /*) ;; *) common="$repo/$common" ;; esac
  target="$common/info/exclude"
  if [ -L "$target" ] || [ -L "$common/info" ]; then
    echo "⚠ refusing symlinked runtime exclude target: $target" >&2
    return 1
  fi
  scripts="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || return 1
  bash -e "$scripts/git-ignore-block.sh" --target "$target" \
    --marker "$marker" --direction exclude -- "$@"
}

idd_ignore_runtime_paths() {
  idd_exclude_lines "$1" 'IDD local runtime state' '.claude/worktrees/' '.claude/.idd/tree-lock'
}

# The state of a run (#404, #564): .claude/.idd/state/ below <dir>, which holds the unattended marker, the run state
# and its results. Without a rule the first of them makes the tree look changed, and /idd-all then refuses its own
# marker. A block of its own, so that the rules above stay what their readers expect; nothing is written when git
# ignores the folder already, or outside a git repository. Exit 1 when git still shows the folder afterwards: a
# .gitignore that takes it back in (`!.claude/…`) wins over info/exclude.
idd_ignore_state_dir() {
  git -C "$1" rev-parse --git-dir >/dev/null 2>&1 || return 0
  git -C "$1" check-ignore -q -- .claude/.idd/state/probe 2>/dev/null && return 0
  idd_exclude_lines "$1" 'IDD run state' '**/.claude/.idd/state/' >/dev/null \
    && git -C "$1" check-ignore -q -- .claude/.idd/state/probe 2>/dev/null \
    || { echo "⚠ git does not ignore .claude/.idd/state/ in $1 and a rule in info/exclude does not change that; IDD's own state will show as untracked there" >&2; return 1; }
}

# Run as a command (a SKILL.md block cannot use positional parameters): runtime-ignore.sh state <dir>
if [ "${BASH_SOURCE[0]:-}" = "$0" ]; then
  [ "$#" = 2 ] && [ "$1" = state ] && [ -d "$2" ] || { echo "usage: runtime-ignore.sh state <dir>" >&2; exit 2; }
  idd_ignore_state_dir "$2"
fi
