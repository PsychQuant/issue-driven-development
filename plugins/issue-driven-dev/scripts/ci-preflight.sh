#!/bin/bash
# ci-preflight.sh — can the local CI gate run in this clone? Asked before the work, not only at Phase 4.5 (#588).
#
# Usage: ci-preflight.sh --stage <start|implement> --interaction <attended|unattended> --cwd <clone>
#
# It runs `idd-ci-gate.sh status`, which runs no command and writes nothing, and prints one routing line that
# begins with `→ CI gate:`. The gate's own message (what to set, where a template or an old config file is) goes to
# stderr unchanged.
#
#   --stage start       idd-all Step 0.65. A notice: the exit status is 0 whatever the gate says.
#   --stage implement   idd-all Phase 2.9, for code work, before Phase 3.
#
# Exit (closed list):
#   0  go on (implement stage: the gate is configured, in remote mode, or this is a cloud session without a command)
#   2  a wrong or missing argument — nothing was asked; this never reads as "go on"
#   3  implement stage: no command is configured on this machine — attended asks, unattended stops
#   4  implement stage: the gate cannot run here (its exit 4, or a code outside its list) — stop
#
# The rows are the ones Phase 4.5 applies to the same exit codes after verify; this asks them before the work.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

STAGE="" INTERACTION="" CWD_ARG="" HAVE_CWD=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --stage) [ "$#" -ge 2 ] || { echo "ci-preflight: --stage needs a value" >&2; exit 2; }; STAGE="$2"; shift 2 ;;
    --interaction) [ "$#" -ge 2 ] || { echo "ci-preflight: --interaction needs a value" >&2; exit 2; }; INTERACTION="$2"; shift 2 ;;
    --cwd) [ "$#" -ge 2 ] || { echo "ci-preflight: --cwd needs a value" >&2; exit 2; }; CWD_ARG="$2"; HAVE_CWD=1; shift 2 ;;
    *) echo "ci-preflight: unknown argument: $1" >&2; exit 2 ;;
  esac
done
case "$STAGE" in start|implement) ;; *) echo "ci-preflight: --stage is '$STAGE' — it is start or implement" >&2; exit 2 ;; esac
case "$INTERACTION" in
  attended|unattended) ;;
  *) echo "ci-preflight: --interaction is '$INTERACTION' — take it from the line '→ Path:' of Step 0.5 (attended or unattended) and run this block again" >&2; exit 2 ;;
esac
[ -n "$HAVE_CWD" ] && [ -n "$CWD_ARG" ] || { echo "ci-preflight: --cwd is missing or empty — re-derive CWD (Step 0.2) and run this block again" >&2; exit 2; }

bash "$HERE/idd-ci-gate.sh" status --cwd "$CWD_ARG" >/dev/null
RC=$?

. "$HERE/lib/cloud-session.sh" || { echo "ci-preflight: scripts/lib/cloud-session.sh is missing" >&2; exit 2; }
CLOUD=no; idd_is_cloud_session && CLOUD=yes

if [ "$STAGE" = start ]; then
  case "$RC:$CLOUD:$INTERACTION" in
    0:*) echo "→ CI gate: configured — go on" ;;
    10:*) echo "→ CI gate: remote mode — go on; remote CI decides" ;;
    3:yes:*) echo "→ CI gate: not configured in this cloud session — go on; remote CI decides" ;;
    3:no:attended) echo "→ CI gate: not configured — attended: ask for the command now, by the rule of Phase 4.5 (candidates are listed, never run; the config is written after the user confirms), then go on" ;;
    3:no:unattended) echo "→ CI gate: not configured — unattended: tell the user now, with the message above; nothing is written. Code work in this run will stop before Phase 3 (Phase 2.9): no implementation and no verify round is spent on a run that cannot pass Phase 4.5" ;;
    *) echo "→ CI gate: cannot run here (exit $RC) — tell the user now, with the message above. Code work in this run will stop before Phase 3 (Phase 2.9)" ;;
  esac
  exit 0
fi

case "$RC:$CLOUD:$INTERACTION" in
  0:*) echo "→ CI gate: configured — go on to Phase 3"; exit 0 ;;
  10:*) echo "→ CI gate: remote mode — go on to Phase 3; remote CI decides"; exit 0 ;;
  3:yes:*) echo "→ CI gate: not configured in this cloud session — go on to Phase 3; remote CI decides"; exit 0 ;;
  3:no:attended) echo "→ CI gate: not configured — attended: ask for the command, by the rule of Phase 4.5; after the config is written run this block again. Without a command: stop, go to Phase 6 — nothing was implemented or verified"; exit 3 ;;
  3:no:unattended) echo "→ CI gate: not configured — unattended: stop, write no config, go to Phase 6 with an Action item that says how to set ci.command or ci.mode (the message above) — nothing was implemented or verified"; exit 3 ;;
  *) echo "→ CI gate: cannot run here (exit $RC) — stop, go to Phase 6 and report the message above — nothing was implemented or verified"; exit 4 ;;
esac
