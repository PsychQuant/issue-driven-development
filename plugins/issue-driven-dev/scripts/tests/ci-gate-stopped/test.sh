#!/usr/bin/env bash
# ci-gate-stopped suite (#541) — a gate that is stopped stops the check it started,
# and idd-all says so where a session might otherwise clean up "leftover" checks.
#
# Two sessions on one machine ran the gate for the same repository. One of them
# stopped its own gate, then saw a `scripts/ci.sh` process in an `idd-ci-gate-*`
# checkout, took it for its own leftover and killed it. It was the other
# session's check. The gate never leaves its check behind when it gets SIGTERM or
# SIGHUP, so there was nothing to clean up; the skill did not say that.
#
# Real git, no network. Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
PLUGIN="$(cd "$HERE/../../.." && pwd)"
GATE="$PLUGIN/scripts/idd-ci-gate.sh"
ALL="$PLUGIN/skills/idd-all/SKILL.md"

# Stop here when there is no folder: in bash 3.2 `cd ""` succeeds and stays.
W=$(git_fixture_mktemp) || exit 1
export TMPDIR="$W/tmp"; mkdir -p "$TMPDIR"
PIDS=""
trap 'for p in $PIDS; do kill -9 "$p" 2>/dev/null; done; git_fixture_cleanup' EXIT

alive() { kill -0 "$1" 2>/dev/null; }
gone_within() { # seconds pid… — 0 when every pid is gone before the time is up
  local left=$(( $1 * 10 )); shift
  while [ "$left" -gt 0 ]; do
    local any=0; for p in "$@"; do alive "$p" && any=1; done
    [ "$any" = 0 ] && return 0
    sleep 0.1; left=$((left - 1))
  done
  return 1
}

stopped_by() { # signal-name — start a gate whose check sleeps, stop the gate with the signal, report what is left
  local sig="$1" R="$W/r-$1"
  mkdir -p "$R/.claude/.idd"
  git_fixture_init "$R" -b main
  printf '.claude/.idd/\n' > "$R/.gitignore"
  git -C "$R" add -A; git -C "$R" -c user.name=t -c user.email=t@t commit -qm init
  # The check writes its own pid and the pid of a child it starts, then waits.
  python3 - "$R/.claude/.idd/local.json" "$W/check-$sig.pid" "$W/child-$sig.pid" <<'PY'
import json, sys
cfg, check, child = sys.argv[1:4]
json.dump({"ci": {"command": f'echo $$ > "{check}"; sleep 300 & echo $! > "{child}"; wait'}}, open(cfg, "w"))
PY
  bash "$GATE" run --commit "$(git -C "$R" rev-parse HEAD)" --cwd "$R" > "$W/out-$sig" 2> "$W/err-$sig" &
  local gate=$!; PIDS="$PIDS $gate"
  local n=0; while [ ! -s "$W/child-$sig.pid" ] && [ "$n" -lt 300 ]; do sleep 0.1; n=$((n + 1)); done
  local check child
  check="$(cat "$W/check-$sig.pid" 2>/dev/null)"; child="$(cat "$W/child-$sig.pid" 2>/dev/null)"
  PIDS="$PIDS $check $child"
  assert_true "$sig: the check started (its pid files are written)" "[ -n '$check' ] && [ -n '$child' ]"
  [ -n "$check" ] && [ -n "$child" ] || return 0
  require "$sig: the check runs while the gate runs" alive "$check"
  require "$sig: … and so does the child it started" alive "$child"
  # spec-example: local-ci-gate / The gate names its check's process group (#541)
  local pg; pg="$(ps -o pgid= -p "$check" | tr -d ' ')"
  assert_eq "$sig: stdout has PGID= while the check runs, and it is the check's process group" "$pg" "$(sed -n 's/^PGID=//p' "$W/out-$sig")"
  assert_eq "$sig: the same id is in a pgid file in one gate directory" 1 "$(grep -lx "$pg" "$TMPDIR"/idd-ci-gate-*/pgid 2>/dev/null | wc -l | tr -d ' ')"
  kill -s "$sig" "$gate"
  wait "$gate"; local rc=$?
  assert_eq "$sig: the stopped gate ends with error (4), not with a pass" 4 "$rc"
  if gone_within 10 "$check" "$child"; then pass "$sig: no process of the check outlives the stopped gate"
  else fail "$sig: no process of the check outlives the stopped gate" "still running: $(for p in $check $child; do alive "$p" && printf '%s ' "$p"; done)"; fi
  assert_eq "$sig: the gate's worktree is removed" "" "$(git -C "$R" worktree list | grep idd-ci-gate)"
}

echo "ci-gate-stopped: a stopped gate stops its check"
stopped_by TERM
stopped_by HUP

killed_check() { # another session kills the check's process group; the gate reports it apart from a test failure
  local R="$W/r-killed"
  mkdir -p "$R/.claude/.idd"
  git_fixture_init "$R" -b main
  printf '.claude/.idd/\n' > "$R/.gitignore"
  git -C "$R" add -A; git -C "$R" -c user.name=t -c user.email=t@t commit -qm init
  python3 - "$R/.claude/.idd/local.json" "$W/check-killed.pid" <<'PY'
import json, sys
cfg, check = sys.argv[1:3]
json.dump({"ci": {"command": f'echo $$ > "{check}"; sleep 300'}}, open(cfg, "w"))
PY
  bash "$GATE" run --commit "$(git -C "$R" rev-parse HEAD)" --cwd "$R" > "$W/out-killed" 2> "$W/err-killed" &
  local gate=$!; PIDS="$PIDS $gate"
  local n=0; while [ ! -s "$W/check-killed.pid" ] && [ "$n" -lt 300 ]; do sleep 0.1; n=$((n + 1)); done
  local check pg
  check="$(cat "$W/check-killed.pid" 2>/dev/null)"; PIDS="$PIDS $check"
  pg="$(sed -n 's/^PGID=//p' "$W/out-killed")"
  assert_true "killed: the check started and the gate printed its group" "[ -n '$check' ] && [ -n '$pg' ]"
  [ -n "$check" ] && [ -n "$pg" ] || return 0
  kill -TERM -- "-$pg"
  wait "$gate"; local rc=$?
  assert_eq "killed: the gate still reports fail (1)" 1 "$rc"
  local rec; rec="$(sed -n 's/^RECORD=//p' "$W/out-killed")"
  assert_grep "killed: the record says the check was ended by a signal" 'ended by signal SIGTERM' "$(cat "$rec" 2>/dev/null)"
  assert_grep "killed: … and that it did not end by itself" 'did not end by itself' "$(cat "$rec" 2>/dev/null)"
  assert_eq "killed: one PGID line" 1 "$(grep -c '^PGID=' "$W/out-killed")"
}

echo "ci-gate-stopped: a check that another process killed is told apart from a failing check"
killed_check

echo "ci-gate-stopped: idd-all says so, and forbids killing by command line or directory name"
P45="$(sed -n '/^### Phase 4\.5: /,/^### Phase 5: /p' "$ALL")"
P5C="$(sed -n '/^### Phase 5c: /,/^### Phase 6: /p' "$ALL")"
RULE='不得依指令列或 `idd-ci-gate-*` 目錄名稱終止行程'
assert_true "Phase 4.5 and Phase 5c are found" "[ -n \"\$P45\" ] && [ -n \"\$P5C\" ]"
assert_grep "Phase 4.5 forbids killing a process by its command line or by the gate's directory name" "$RULE" "$P45"
assert_grep "… says the gate stops its own check when it is stopped" "被停掉（SIGTERM、SIGHUP、Ctrl-C）" "$P45"
assert_grep "… names the case the gate cannot cover" 'kill -9' "$P45"
assert_grep "… and says another session's gate may be running the same command" "別的 session 的閘門" "$P45"
assert_grep "… says the gate prints PGID= for telling its own check apart" 'PGID=' "$P45"
assert_grep "… and that the record says when a signal ended the check" '被訊號終止' "$P45"
assert_grep "Phase 5c has the same rule" "$RULE" "$P5C"
assert_grep "… and points at Phase 4.5 for the rest" "Phase 4.5" "$(printf '%s\n' "$P5C" | grep -F '#541')"

print_summary "ci-gate-stopped"
