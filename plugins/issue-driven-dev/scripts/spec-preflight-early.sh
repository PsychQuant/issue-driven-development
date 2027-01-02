#!/usr/bin/env bash
# spec-preflight-early.sh — can idd-implement write a spec change in this clone? Asked in Phase 0 of /idd-all, before
# a marker, a branch or a Diagnosis is made (#646, #501). Without it the answer came from idd-implement, after the
# diagnosis.
#
# Usage: spec-preflight-early.sh --cwd <clone> --repo <owner/repo> --interaction <attended|unattended> [--issue <N>]... [--queue yes]
#
# --queue yes: rest mode, before it knows its issues. Some may need no spec, so the answer is a line and never a stop.
#
# It asks the same `spec-change.py preflight` as idd-implement Step 0.6 and writes nothing. One line on stdout that
# begins `→ Spec preflight:`. A stop on `linked-worktree` prints more lines after it (#880): the command that makes a
# standalone clone, where the clone goes and how to put it somewhere else (or where the clone the issue has already is),
# and how to run again with --cwd. The clone is
# not made here: it would be written into the main folder, and a run cannot see that it was told to leave that alone.
#
# Exit (closed list; only an answer that is certain to stop code work later stops here):
#   0  go on: ready; third-party (no write access, no spec is written); declined (the IDD configuration says the
#      repository writes none, #626); no spec directory, when spec-change.py has an `init` subcommand and the run makes
#      the directory on the branch of the issue (#503); the answer or the write access could not be read
#      (idd-implement asks again); Spectra is missing, npm can install it and a person attends (the install is offered
#      there); Spectra's command is too old for the wrapper, and updates are not turned off (the run updates it
#      once before the implementation and asks again, #747; whether an update can help is not looked up here, so a run
#      it does not help stops there); or a status below, while one of the issues may be a meeting, which needs no spec
#   2  a wrong or missing argument: nothing was asked
#   3  stop: the repository has no spec directory and spec-change.py cannot make it, the folder is a linked worktree,
#      or Spectra is missing and nobody can be offered its install, or is too old with IDD_SKIP_SPECTRA_UPDATE=1
#
# An issue counts as a meeting by the type of its latest trusted Diagnosis. Without one, its own text decides ("## Type"
# meeting): the text can only let the run go on, and idd-diagnose then decides the type.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CWD_ARG="" REPO="" INTERACTION="" ISSUES="" QUEUE=""
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || { echo "spec-preflight-early: $1 needs a value" >&2; exit 2; }
  case "$1" in
    --cwd) CWD_ARG="$2" ;;
    --repo) REPO="$2" ;;
    --interaction) INTERACTION="$2" ;;
    --queue) [ "$2" = yes ] || { echo "spec-preflight-early: --queue is '$2' — it is yes" >&2; exit 2; }; QUEUE=yes ;;
    --issue) case "$2" in ''|*[!0-9]*) echo "spec-preflight-early: --issue '$2' is not a number" >&2; exit 2 ;; esac; ISSUES="$ISSUES $2" ;;
    *) echo "spec-preflight-early: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift 2
done
case "$INTERACTION" in attended|unattended) ;; *) echo "spec-preflight-early: --interaction is '$INTERACTION' — take it from the line '→ Path:' of Step 0.5 and run this block again" >&2; exit 2 ;; esac
[ -n "$CWD_ARG" ] && [ -d "$CWD_ARG" ] || { echo "spec-preflight-early: --cwd '$CWD_ARG' is not a directory — re-derive CWD (Step 0.2) and run this block again" >&2; exit 2; }
case "$REPO" in ?*/?*) ;; *) echo "spec-preflight-early: --repo '$REPO' is not owner/repo — re-derive GITHUB_REPO (Step 0.2) and run this block again" >&2; exit 2 ;; esac

# #748: only the absolute entries of PATH: an empty or relative one is the repository, and a file in it would run
P_LEFT="$PATH:"; P_ABS=""; while [ -n "$P_LEFT" ]; do case "$P_LEFT" in /*) P_ABS="${P_ABS:+$P_ABS:}${P_LEFT%%:*}" ;; esac; P_LEFT="${P_LEFT#*:}"; done
# an empty PATH is the current directory too: with no absolute entry left, look nothing up (PR #853 review)
[ -n "$P_ABS" ] || { printf '→ Spec preflight: %s\n' "stop: PATH holds no absolute directory, so no command is looked up. Nothing was made."; exit 3; }
export PATH="$P_ABS"

line() { printf '→ Spec preflight: %s\n' "$*"; }

PERM=$(bash "$HERE/lib/gh-rest.sh" repo-view --repo "$REPO" --json viewerPermission 2>/dev/null | jq -r '.viewerPermission // ""' 2>/dev/null)
case "$PERM" in
  WRITE|MAINTAIN|ADMIN) CAN=yes ;;
  READ|TRIAGE|NONE) CAN=no ;;
  *) line "not known yet — the permission on $REPO could not be read; go on, idd-implement asks again"; exit 0 ;;
esac
PF=$(python3 "$HERE/spec-change.py" preflight --cwd "$CWD_ARG" --can-write "$CAN" 2>/dev/null); PF_RC=$?
STATUS=$(printf '%s\n' "$PF" | jq -sr 'if length == 1 and (.[0] | type) == "object" and (.[0].status | type) == "string" then .[0].status else "" end' 2>/dev/null)
MESSAGE=$(printf '%s\n' "$PF" | jq -r '.message // ""' 2>/dev/null | tr '\n' ' ')
case "$STATUS:$PF_RC:${IDD_SKIP_SPECTRA_UPDATE:-}:$MESSAGE" in
  install-spectra:1:1:*) ;;
  install-spectra:1:*:"update Spectra:"*) line "install-spectra — go on; the run updates the command before the implementation, and stops there when that does not help. $MESSAGE"; exit 0 ;;
esac
case "$STATUS:$PF_RC:$INTERACTION" in
  ready:0:*) line "ready — go on"; exit 0 ;;
  third-party:0:*) line "third-party — no write access, no spec is written; go on"; exit 0 ;;
  declined:0:*) line "declined — this repository writes no spec; go on"; exit 0 ;;
  install-spectra:1:attended) [ "$(printf '%s\n' "$PF" | jq -r '.install // ""' 2>/dev/null)" != npm ] || { line "install-spectra — go on; the install is offered before the implementation. $MESSAGE"; exit 0; } ;;
  init-openspec:1:*)   # #503: with an init subcommand this is work the run does itself, not a stop
    ! grep -qE '"init"[[:space:]]*:[[:space:]]*cmd_' "$HERE/spec-change.py" \
      || { line "init-openspec — go on; the run makes the spec directory on the branch of the issue"; exit 0; } ;;
  install-spectra:1:unattended|linked-worktree:1:*) ;;
  *) line "not known yet — the preflight gave no usable answer (exit $PF_RC); go on, idd-implement asks again"; exit 0 ;;
esac

if [ -n "$QUEUE" ]; then
  line "$STATUS — go on; every issue is asked on its own, and one that writes a spec will stop. $MESSAGE"; exit 0
fi
# Code work will stop on this. A meeting writes no spec, so look at what the issues are before stopping.
. "$HERE/lib/actionability.sh" 2>/dev/null
for n in $ISSUES; do
  PAGES=$(gh api "repos/$REPO/issues/$n/comments" --paginate --jq '[.[] | {body, author_association, login: .user.login}]' 2>/dev/null) || PAGES=""
  TYPE=none
  if [ -n "$PAGES" ] && LATEST=$(python3 "$HERE/latest-diagnosis.py" <<<"$PAGES" 2>/dev/null); then TYPE=$(idd_diagnosis_type "$LATEST" 2>/dev/null); fi
  if [ "${TYPE:-none}" = none ] && gh api "repos/$REPO/issues/$n" --jq '.body // ""' 2>/dev/null | tr -d '\r' \
       | awk 'tolower($0) ~ /^##+[ \t]*type[ \t]*:?[ \t]*meeting/ {f=1} want && NF {if (tolower($1) ~ /^[*`]*meeting/) f=1; want=0} tolower($0) ~ /^##+[ \t]*type[ \t]*:?[ \t]*$/ {want=1} END {exit !f}'; then
    TYPE=meeting
  fi
  if [ "$TYPE" = meeting ]; then
    line "$STATUS — go on, #$n is a meeting and writes no spec; code work will stop before Phase 3. $MESSAGE"; exit 0
  fi
done
if [ "$INTERACTION" = attended ]; then
  line "$STATUS — stop here, or ask the user whether to do what the message says now and then run this block again: code work cannot go past it. Nothing was made. $MESSAGE"
else
  line "$STATUS — stop: code work cannot go past it. Nothing was made, no branch and no Diagnosis. $MESSAGE"
fi
if [ "$STATUS" = linked-worktree ]; then
  # -I: no module comes from the current directory. The lowest number: one clone serves a batch, as it does a chain.
  python3 -I - "$HERE" "$CWD_ARG" $ISSUES <<'PY' || echo "→ To go on: make a standalone clone with $HERE/idd-clone.py create, and run the same command again with --cwd <that clone>"
import os, shlex, subprocess, sys
sys.dont_write_bytecode = True
here, cwd, issues = sys.argv[1], os.path.abspath(sys.argv[2]), sorted(int(n) for n in sys.argv[3:])
sys.path.insert(0, os.path.join(here, "lib"))
import mainworktree, workdirs
def git(where, *args):
    p = subprocess.run(["git", "-C", where, *args], capture_output=True, text=True, errors="surrogateescape")
    return p.returncode, p.stdout, p.stderr
def say(text):
    sys.stdout.buffer.write(os.fsencode(text) + b"\n")
q = shlex.quote
try:
    main = mainworktree.find(cwd, git)
except mainworktree.NoMain as why:
    say(f"→ idd-clone.py cannot make a clone from here: {why}. Clone the repository by hand, then run the same command again, "
        "with the flags you used and --cwd <that clone>.")
    sys.exit(0)
top = git(cwd, "rev-parse", "--show-toplevel")[1].rstrip("\n") or cwd
n = issues[0] if issues else "<N>"
if not issues:
    say("→ The clone is made for an issue number, and this run has none yet: file the issue first with /idd-issue, which can "
        "run here, and put its number in place of <N>.")
say(f"→ Make a standalone clone: python3 {q(os.path.join(here, 'idd-clone.py'))} create {n} --repo-root {q(top)}")
usual, known = f"{main}/.claude/worktrees/clone-{n}", None
try:
    known = workdirs.given_places(main).get(n)
except workdirs.PlacesUnreadable:
    pass   # create reads it again, and stops with the reason
if known and not workdirs.own_git_dir(known):
    say(f"→ #{n} had its clone at {known}, and it is not there now: the command makes none, and says what to do")
elif known or workdirs.own_git_dir(usual):
    say(f"→ #{n} has a clone already, at {known or usual}: the command makes none and prints that one again")
else:
    say(f"→ It goes to {usual}. When the main folder is not to be written to, add --dir <a path outside every git repository>, "
        f"or inside this worktree: --dir {q(f'{top}/.claude/worktrees/clone-{n}')} (it goes when this worktree is removed)")
say("→ Then run the same command again, with the flags you used" + ("" if issues else " and the number")
    + ", and add: --cwd <the folder that command prints on its last line>")
PY
fi
exit 3
