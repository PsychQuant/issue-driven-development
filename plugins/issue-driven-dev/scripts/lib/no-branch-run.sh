#!/usr/bin/env bash
# no-branch-run.sh — a pull-request run of /idd-all that has no branch, because the Diagnosis said meeting when the branch
# setup looked (#662).
#
# The branch checked out then is the user's, whatever its name is: `idd/7-x` can be left from an earlier run, with changes
# that are not committed. No later step can tell that from git, and shell variables do not outlive a Bash call. So the
# branch setup leaves a file in the git directory of the working tree (a linked worktree has its own): there it is in no
# `git status` and needs no ignore rule. It stays until the next run of the issue in that working tree begins.
#
#   idd_no_branch_set   <cwd> <N>    the branch setup made no branch for #N. Exit 1 when that could not be written
#   idd_no_branch_clear <cwd> <N>    a run of #N begins. Exit 1 when an earlier file could not be removed
#   idd_no_branch_run   <cwd> <N>    0 this run has no branch · 1 it is like any other · 2 cannot be told: stop
_idd_no_branch_file() { # cwd N → the path of the file, and one line on stderr when there is none
  local gd
  case "${2-}" in ''|*[!0-9]*) echo "no-branch-run: the issue number is '${2-}'" >&2; return 2 ;; esac
  [ -n "${1-}" ] && gd="$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null)" && [ -n "$gd" ] \
    || { echo "no-branch-run: CWD is '${1-}', not a git working tree — take it from the last line '→ Working in:'" >&2; return 2; }
  printf '%s/idd-all-no-branch-%s\n' "$gd" "$2"
}
idd_no_branch_set() {
  local f; f="$(_idd_no_branch_file "${1-}" "${2-}")" || return 1
  { : > "$f"; } 2>/dev/null || { echo "no-branch-run: $f could not be written" >&2; return 1; }
}
idd_no_branch_clear() {
  local f; f="$(_idd_no_branch_file "${1-}" "${2-}")" || return 1
  rm -f "$f" 2>/dev/null && [ ! -e "$f" ] || { echo "no-branch-run: $f of an earlier run could not be removed" >&2; return 1; }
}
idd_no_branch_run() {
  local f; f="$(_idd_no_branch_file "${1-}" "${2-}")" || return 2
  [ -e "$f" ]
}
