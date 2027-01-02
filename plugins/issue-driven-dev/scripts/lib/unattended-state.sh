#!/usr/bin/env bash
# unattended-state.sh — the reliable in-harness unattended signal (#123).
#
# WHY A STATE FILE: Claude Code's Bash tool spawns a fresh shell per call, so
# "idd-all exports IDD_ALL_UNATTENDED=1 for its sub-skills" cannot work as a
# literal env var hand-off. And a TTY heuristic ([ ! -t 0 ]) is ALWAYS true
# inside the harness (#222) — useless as an attended/unattended discriminator.
# The orchestrator therefore marks unattended mode in a state file; detectors
# consult it (plus the env var, kept as a compat layer for real subprocesses
# like harness-devtools' plugin-update, which idd-all launches with the variable
# prefixed on the command line).
#
# Contract (references/unattended-contract.md is the normative doc):
#   mark_unattended <repo_root> <by>     write the flag (idd-all Phase 0.5). Makes git ignore the state folder first
#                                        (lib/runtime-ignore.sh, #564). Where .claude/ cannot be written (a sandbox),
#                                        or git shows the state folder whatever info/exclude says,
#                                        the flag goes to <git dir>/idd-unattended.json, and is_unattended reads it
#                                        there (#404). Exit 1 and one line when neither can be written: the detectors
#                                        then take the session for attended
#   clear_unattended <repo_root>         remove it (Phase 6 + all abort paths)
#   is_unattended <repo_root>            exit 0 iff active AND fresh (<24h)
#                                        stale file → exit 1 + warning + auto-clear
#   is_unattended_for <folder>           the same question for a skill that works in <folder> (its --cwd, else the current
#                                        folder) and may have been started from another one: exit 0 when is_unattended
#                                        holds for <folder>, the top of its repository, the current folder, or the top of
#                                        that one (#422)
#   idd_in_run <yes|no> <folder>         whether the skill that runs this block was called by the /idd-all run of this
#                                        session, whose questions are printed (#918). <yes|no>: whether its arguments hold
#                                        the UNATTENDED MODE directive. Exit 0 with both, the directive and a list that is
#                                        open. 1: no run called it, ask as always. 3: no directive, and a list is open. Either
#                                        a run that was broken off left it (Esc, an error), or the run that goes on lost the
#                                        directive on the way; nothing here tells the two apart, so nothing is ended, and the
#                                        lines on stderr say what to do: the block stops there and opens no question window.
#                                        2: neither yes nor no was given
#   idd_end_leftover <folder>            a run was broken off, and whoever calls this knows it: end its question list and remove
#                                        the marker it left here, so that a skill asks as it always did
#   record_not_sent <repo_root> <what> <why>   one line for a post an unattended run did not send because it needs a
#                                        person (#483; references/unattended-contract.md § Not sent). <what> names the
#                                        action and its target, never the text of the post
#   list_not_sent <repo_root>            print those lines (`Not sent: <what> — <why>`), nothing when there are none
#   The list lives as long as the flag: mark_unattended empties it, clear_unattended removes it.
_IDD_UNATTENDED_LIB="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)"   # zsh: $0 is the sourced file
STATE_REL=".claude/.idd/state/unattended.json"
NOT_SENT_REL=".claude/.idd/state/not-sent.log"

# The second place of the flag: the git directory of this working tree (a linked worktree has its own). Nothing is
# printed outside a git repository.
_idd_unattended_fallback() { # repo_root
  local gd; gd="$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null)" && [ -n "$gd" ] && printf '%s/idd-unattended.json' "$gd"
}

mark_unattended() { # repo_root by
  local root="$1" by="${2:-idd-all}" flag other
  other="$(_idd_unattended_fallback "$root")"
  flag="$(printf '{"active":true,"by":"%s","started_at":"%s"}' "$by" "$(date -u +%Y-%m-%dT%H:%M:%SZ)")"
  { bash "$_IDD_UNATTENDED_LIB/runtime-ignore.sh" state "$root" || [ -z "$other" ]; } \
    && { mkdir -p "$root/.claude/.idd/state" && rm -f "$root/$NOT_SENT_REL" \
    && printf '%s\n' "$flag" > "$root/$STATE_REL"; } 2>/dev/null && { rm -f ${other:+"$other"}; return 0; }
  if [ -n "$other" ] && { printf '%s\n' "$flag" > "$other"; } 2>/dev/null; then
    rm -f "$root/$STATE_REL" "$root/$NOT_SENT_REL" 2>/dev/null   # of an earlier run, where it can be removed
    echo "→ .claude/.idd/state/ cannot be used here; the unattended marker is in the git directory ($other)" >&2
    return 0
  fi
  echo "⚠ the unattended marker could not be written ($root/$STATE_REL): a skill that reads it takes this run for attended and may ask a question" >&2
  return 1
}

clear_unattended() { # repo_root
  local other; other="$(_idd_unattended_fallback "$1")"
  rm -f "$1/$STATE_REL" "$1/$NOT_SENT_REL" ${other:+"$other"}
}

record_not_sent() { # repo_root what why
  local root="$1" what why
  what="$(printf '%s' "${2:-}" | tr '\n\r' '  ')"; why="$(printf '%s' "${3:-}" | tr '\n\r' '  ')"
  [ -n "$what" ] || { echo "record_not_sent: say which post (action and target)" >&2; return 2; }
  mkdir -p "$root/.claude/.idd/state" || return 1
  printf 'Not sent: %s — %s\n' "$what" "${why:-no reason given}" >> "$root/$NOT_SENT_REL"
}

list_not_sent() { # repo_root
  [ ! -f "$1/$NOT_SENT_REL" ] || cat "$1/$NOT_SENT_REL"
}

is_unattended() { # repo_root
  local root="$1" f
  # env var wins immediately (compat layer — real subprocess hand-off)
  [ "${IDD_ALL_UNATTENDED:-}" = "1" ] && return 0
  # Each place is judged by itself: a fresh flag in one is not hidden, or removed, by an old one in the other.
  for f in "$root/$STATE_REL" "$(_idd_unattended_fallback "$root")"; do
    [ -n "$f" ] && [ -f "$f" ] && _idd_flag_is_fresh "$f" && return 0
  done
  return 1
}

is_unattended_for() { # folder
  local d
  for d in "$1" "$PWD"; do
    is_unattended "$d" && return 0
    d="$(git -C "$d" rev-parse --show-toplevel 2>/dev/null)" && [ -n "$d" ] && is_unattended "$d" && return 0
  done
  return 1
}

idd_in_run() { # yes|no folder
  local rq="$_IDD_UNATTENDED_LIB/../run-questions.py" rc
  case "${1:-}" in
    yes) python3 -I "$rq" active --directive yes > /dev/null 2>&1; return $(( $? != 0 )) ;;
    no) ;;
    *) echo "idd_in_run: say yes or no: do the arguments of this skill hold the UNATTENDED MODE directive?" >&2; return 2 ;;
  esac
  python3 -I "$rq" active --directive no > /dev/null; rc=$?
  [ "$rc" = 1 ] || return 1   # 4: no run; a list that cannot be read silences nobody
  cat >&2 <<IDD_IN_RUN
→ stop here: ask nothing, and open no question window (#918). Then one of these:
  - a step of that /idd-all run called this skill: the line was lost on the way. Run this block again with DIRECTIVE='yes'
  - a person called this skill, and that run was broken off: end what it left, then run this block again with DIRECTIVE='no':
    . "$_IDD_UNATTENDED_LIB/unattended-state.sh" && idd_end_leftover '${2:-$PWD}'
  - you cannot tell: say so to the person, and go on when they answered
IDD_IN_RUN
  return 3
}

idd_end_leftover() { # folder
  local d
  python3 -I "$_IDD_UNATTENDED_LIB/../run-questions.py" end || return
  for d in "${1:-$PWD}" "$(git -C "${1:-$PWD}" rev-parse --show-toplevel 2>/dev/null)"; do
    [ -z "$d" ] || { grep -q '"by":"idd-all"' "$d/$STATE_REL" "$(_idd_unattended_fallback "$d")" 2>/dev/null && clear_unattended "$d"; }
  done
  return 0
}

_idd_flag_is_fresh() { # file → exit 0 when fresh; a stale or corrupt one is removed, alone
  local f="$1"
  # TTL guard: a crashed orchestrator must not leave attended sessions
  # permanently mis-detected. started_at older than 24h = stale → warn + clear.
  local started now age
  started=$(python3 -c '
import json,sys,datetime
try:
    d=json.load(open(sys.argv[1]))
    t=datetime.datetime.strptime(d["started_at"], "%Y-%m-%dT%H:%M:%SZ")
    print(int(t.replace(tzinfo=datetime.timezone.utc).timestamp()))
except Exception:
    print(0)
' "$f" 2>/dev/null || echo 0)
  now=$(date +%s)
  age=$(( now - started ))
  if [ "$started" -eq 0 ] || [ "$age" -gt 86400 ]; then
    echo "⚠ stale/corrupt unattended flag ($f, age ${age}s) — clearing; treating session as ATTENDED." >&2
    rm -f "$f"
    return 1
  fi
  return 0
}
