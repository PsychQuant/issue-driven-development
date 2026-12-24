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

# Stop here when there is no folder: in bash 3.2 `cd ""` succeeds and stays. The folder's name holds a space and
# both quotes, so a path the suite puts into ci.command without quoting breaks a case here (#822).
W=$(git_fixture_mktemp "$IDD_GIT_FIXTURE_ROOT/w x'q\"d-XXXXXX") || exit 1
export TMPDIR="$W/tmp"; mkdir -p "$TMPDIR"
# Every process the suite starts is written down with its start time (#822). On exit only a pid whose start time is
# still the one written down is killed: a process that ended, and whose pid the system has since given to another
# process, is left alone.
OWN="$W/own-pids"; : > "$OWN"
started_at() { ps -o lstart= -p "$1" 2>/dev/null | tr -s ' '; }
track() { # pid [list] — writes the pid and its start time down; nothing when it has already ended
  local at; at="$(started_at "$1")"
  [ -z "$at" ] || printf '%s\t%s\n' "$1" "$at" >> "${2:-$OWN}"
}
kill_own() { # list — SIGKILL to each pid of the list that still has the start time written down
  local p at
  while IFS="$(printf '\t')" read -r p at; do
    [ -n "$p" ] && [ -n "$at" ] && [ "$(started_at "$p")" = "$at" ] && kill -9 "$p" 2>/dev/null
  done < "$1"
  return 0
}
trap 'kill_own "$OWN"; git_fixture_cleanup' EXIT

# A zombie has ended: `kill -0` succeeds on it until its parent reaps it, which in a container without a process
# that reaps orphans may be never (#822).
alive() { # pid — 0 while the process runs; an ended process and a zombie are not running
  local st; st="$(ps -o stat= -p "$1" 2>/dev/null | tr -d ' ')"
  case "$st" in ''|Z*) return 1 ;; *) return 0 ;; esac
}
gone_within() { # seconds pid… — 0 when every pid is gone before the time is up
  local left=$(( $1 * 10 )); shift
  while [ "$left" -gt 0 ]; do
    local any=0; for p in "$@"; do alive "$p" && any=1; done
    [ "$any" = 0 ] && return 0
    sleep 0.1; left=$((left - 1))
  done
  return 1
}

# a file:// submodule needs this; it sits in the fixture's private global config, never in the gate
git config --global protocol.file.allow always
with_submodule() { # repo — its HEAD gets a submodule at deps/lib that the clone itself has not initialized (#827)
  local R="$1" L="$1-lib"
  git_fixture_init "$L" -b main; echo lib > "$L/lib.txt"
  git -C "$L" add -A; git -C "$L" -c user.name=t -c user.email=t@t commit -qm lib
  git -C "$R" submodule add -q "$L" deps/lib; git -C "$R" -c user.name=t -c user.email=t@t commit -qm sub
  git -C "$R" submodule deinit -q -f --all; rm -rf "$R/.git/modules"
}
subcfg() { git -C "$1" config --local --get-regexp '^submodule\.'; }

stopped_by() { # signal-name — start a gate whose check sleeps, stop the gate with the signal, report what is left
  local sig="$1" R="$W/r-$1"
  mkdir -p "$R/.claude/.idd"
  git_fixture_init "$R" -b main
  printf '.claude/.idd/\n' > "$R/.gitignore"
  git -C "$R" add -A; git -C "$R" -c user.name=t -c user.email=t@t commit -qm init
  with_submodule "$R"
  assert_eq "$sig: fixture — the clone has no submodule entry in its git config" "" "$(subcfg "$R")"
  # The check writes its own pid and the pid of a child it starts, then waits.
  python3 - "$R/.claude/.idd/local.json" "$W/check-$sig.pid" "$W/child-$sig.pid" <<'PY'
import json, shlex, sys
cfg, check, child = sys.argv[1:4]
json.dump({"ci": {"command": f'echo $$ > {shlex.quote(check)}; sleep 300 & echo $! > {shlex.quote(child)}; wait'}}, open(cfg, "w"))
PY
  bash "$GATE" run --commit "$(git -C "$R" rev-parse HEAD)" --cwd "$R" > "$W/out-$sig" 2> "$W/err-$sig" &
  local gate=$!; track "$gate"
  local n=0; while [ ! -s "$W/child-$sig.pid" ] && [ "$n" -lt 300 ]; do sleep 0.1; n=$((n + 1)); done
  local check child
  check="$(cat "$W/check-$sig.pid" 2>/dev/null)"; child="$(cat "$W/child-$sig.pid" 2>/dev/null)"
  [ -z "$check" ] || track "$check"; [ -z "$child" ] || track "$child"
  assert_true "$sig: the check started (its pid files are written)" "[ -n '$check' ] && [ -n '$child' ]"
  [ -n "$check" ] && [ -n "$child" ] || return 0
  require "$sig: the check runs while the gate runs" alive "$check"
  require "$sig: … and so does the child it started" alive "$child"
  # spec-example: local-ci-gate / where the process group id is printed
  local pg; pg="$(ps -o pgid= -p "$check" | tr -d ' ')"
  assert_eq "$sig: stdout has PGID= while the check runs, and it is the check's process group" "$pg" "$(sed -n 's/^PGID=//p' "$W/out-$sig")"
  assert_eq "$sig: the same id is in a pgid file in one gate directory" 1 "$(grep -lx "$pg" "$TMPDIR"/idd-ci-gate-*/pgid 2>/dev/null | wc -l | tr -d ' ')"
  kill -s "$sig" "$gate"
  wait "$gate"; local rc=$?
  assert_eq "$sig: the stopped gate ends with error (4), not with a pass" 4 "$rc"
  if gone_within 10 "$check" "$child"; then pass "$sig: no process of the check outlives the stopped gate"
  else fail "$sig: no process of the check outlives the stopped gate" "still running: $(for p in $check $child; do alive "$p" && printf '%s ' "$p"; done)"; fi
  assert_eq "$sig: the gate's worktree is removed" "" "$(git -C "$R" worktree list | grep idd-ci-gate)"
  assert_eq "$sig: the clone's git config has no submodule entry the gate's checkout wrote" "" "$(subcfg "$R")"
}

# spec-example: local-ci-gate / the clone's submodule configuration after a run
stopped_in_submodule_step() { # signal-name — the gate is stopped while `git submodule update` runs in its checkout (#827)
  local sig="$1" R="$W/r-step-$1" bin="$W/bin-$1"
  mkdir -p "$R/.claude/.idd" "$bin"
  git_fixture_init "$R" -b main
  printf '.claude/.idd/\n' > "$R/.gitignore"
  git -C "$R" add -A; git -C "$R" -c user.name=t -c user.email=t@t commit -qm init
  with_submodule "$R"
  printf '{"ci":{"command":"true"}}' > "$R/.claude/.idd/local.json"
  # a git that finishes `submodule update`, says so in a file, and then stays: the entries are written by then
  # The paths go in shell-quoted: the suite's folder has a space and both quotes in its name (#822).
  printf '#!/bin/sh\ns=; u=\nfor a; do [ "$a" = submodule ] && s=1; [ "$a" = update ] && u=1; done\nif [ "$s$u" = 11 ]; then %s "$@"; : > %s; sleep 300; fi\nexec %s "$@"\n' \
    "$(printf '%q' "$(command -v git)")" "$(printf '%q' "$W/updated-$sig")" "$(printf '%q' "$(command -v git)")" > "$bin/git"
  python3 -c 'import os,sys; os.chmod(sys.argv[1],0o755)' "$bin/git"
  PATH="$bin:$PATH" bash "$GATE" run --commit "$(git -C "$R" rev-parse HEAD)" --cwd "$R" > "$W/out-step-$sig" 2> "$W/err-step-$sig" &
  local gate=$!; track "$gate"
  local n=0; while [ ! -e "$W/updated-$sig" ] && [ "$n" -lt 300 ]; do sleep 0.1; n=$((n + 1)); done
  require "$sig in the submodule step: the update ended and the step is still running" test -e "$W/updated-$sig"
  [ -e "$W/updated-$sig" ] || return 0
  assert_grep "$sig in the submodule step: fixture — the entries are in the clone's config while the step runs" 'submodule.deps/lib.url' "$(subcfg "$R")"
  kill -s "$sig" "$gate"
  wait "$gate"; local rc=$?
  assert_eq "$sig in the submodule step: the stopped gate ends with error (4)" 4 "$rc"
  assert_eq "$sig in the submodule step: the clone's git config has no submodule entry left" "" "$(subcfg "$R")"
  assert_eq "$sig in the submodule step: the gate's worktree is removed" "" "$(git -C "$R" worktree list | grep idd-ci-gate)"
}

echo "ci-gate-stopped: the suite's own process helpers (#822)"
# A zombie: a child that ended and that its parent does not reap while it sleeps.
python3 -c 'import os, sys, time
pid = os.fork()
if pid == 0:
    os._exit(0)
open(sys.argv[1] + ".tmp", "w").write(str(pid)); os.rename(sys.argv[1] + ".tmp", sys.argv[1]); time.sleep(60)' "$W/zombie.pid" &
ZPARENT=$!; track "$ZPARENT"
n=0; while [ ! -s "$W/zombie.pid" ] && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
ZOMBIE="$(cat "$W/zombie.pid" 2>/dev/null)"
n=0; while [ -n "$ZOMBIE" ] && ! ps -o stat= -p "$ZOMBIE" 2>/dev/null | grep -q Z && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
require "a zombie exists to look at" eval '[ -n "$ZOMBIE" ] && ps -o stat= -p "$ZOMBIE" | grep -q Z'
if alive "$ZOMBIE"; then fail "a zombie does not count as a running process" "alive said yes for pid $ZOMBIE"
else pass "a zombie does not count as a running process"; fi
kill "$ZPARENT" 2>/dev/null; wait "$ZPARENT" 2>/dev/null
# A pid whose start time is not the one written down is not killed; one whose start time is, is.
sleep 60 & SLEEPER=$!; track "$SLEEPER"
printf '%s\t%s\n' "$SLEEPER" "Thu Jan  1 00:00:00 1970" > "$W/other-pids"
kill_own "$W/other-pids"
require "a pid whose start time differs from the one written down is left alone" alive "$SLEEPER"
: > "$W/mine-pids"; track "$SLEEPER" "$W/mine-pids"; kill_own "$W/mine-pids"
if gone_within 5 "$SLEEPER"; then pass "a pid with the start time written down is killed"
else fail "a pid with the start time written down is killed" "pid $SLEEPER still runs"; fi
wait "$SLEEPER" 2>/dev/null

echo "ci-gate-stopped: a stopped gate stops its check"
stopped_by TERM
stopped_by HUP

echo "ci-gate-stopped: a gate stopped in its submodule step leaves the clone's git config as it was"
stopped_in_submodule_step TERM
stopped_in_submodule_step HUP

# Two gate runs on one clone at the same time (review of PR #860). Run B starts after run A's submodule step wrote its
# entries into the shared config, so B's snapshot holds them; A ends first and removes them; then B ends. B must not
# put A's entries back: each run puts back only what its own step changed, and only while it still has those values.
overlap_git() { # directory, name — a git that, after `submodule update`, says so in <name>.updated and waits for <name>.go
  mkdir -p "$1"
  printf '#!/bin/sh\ns=; u=\nfor a; do [ "$a" = submodule ] && s=1; [ "$a" = update ] && u=1; done\nif [ "$s$u" = 11 ]; then %s "$@"; rc=$?; : > %s; n=0; while [ ! -e %s ] && [ $n -lt 600 ]; do sleep 0.1; n=$((n+1)); done; exit $rc; fi\nexec %s "$@"\n' \
    "$(printf '%q' "$(command -v git)")" "$(printf '%q' "$W/$2.updated")" "$(printf '%q' "$W/$2.go")" "$(printf '%q' "$(command -v git)")" > "$1/git"
  python3 -c 'import os,sys; os.chmod(sys.argv[1],0o755)' "$1/git"
}
wait_file() { local n=0; while [ ! -e "$1" ] && [ "$n" -lt 600 ]; do sleep 0.1; n=$((n + 1)); done; [ -e "$1" ]; }
two_runs() {
  local R="$W/r-two"
  mkdir -p "$R/.claude/.idd"
  git_fixture_init "$R" -b main
  printf '.claude/.idd/\n' > "$R/.gitignore"
  git -C "$R" add -A; git -C "$R" -c user.name=t -c user.email=t@t commit -qm init
  with_submodule "$R"
  printf '{"ci":{"command":"true"}}' > "$R/.claude/.idd/local.json"
  assert_eq "two runs: fixture — the clone has no submodule entry in its git config" "" "$(subcfg "$R")"
  overlap_git "$W/bin-A" A; overlap_git "$W/bin-B" B
  local sha; sha="$(git -C "$R" rev-parse HEAD)"
  PATH="$W/bin-A:$PATH" bash "$GATE" run --commit "$sha" --cwd "$R" > "$W/out-A" 2>&1 &
  local a=$!; track "$a"
  require "two runs: run A's submodule step wrote its entries" wait_file "$W/A.updated"
  PATH="$W/bin-B:$PATH" bash "$GATE" run --commit "$sha" --cwd "$R" > "$W/out-B" 2>&1 &
  local b=$!; track "$b"
  require "two runs: run B's submodule step ran after it (B's snapshot holds A's entries)" wait_file "$W/B.updated"
  : > "$W/A.go"; wait "$a"; local rca=$?
  : > "$W/B.go"; wait "$b"; local rcb=$?
  assert_eq "two runs: both pass" "0 0" "$rca $rcb"
  assert_eq "two runs: the clone's git config has no submodule entry left" "" "$(subcfg "$R")"
}
echo "ci-gate-stopped: two gate runs at the same time leave the clone's git config as it was"
two_runs

killed_check() { # another session kills the check's process group; the gate reports it apart from a test failure
  local R="$W/r-killed"
  mkdir -p "$R/.claude/.idd"
  git_fixture_init "$R" -b main
  printf '.claude/.idd/\n' > "$R/.gitignore"
  git -C "$R" add -A; git -C "$R" -c user.name=t -c user.email=t@t commit -qm init
  python3 - "$R/.claude/.idd/local.json" "$W/check-killed.pid" <<'PY'
import json, shlex, sys
cfg, check = sys.argv[1:3]
json.dump({"ci": {"command": f'echo $$ > {shlex.quote(check)}; sleep 300'}}, open(cfg, "w"))
PY
  bash "$GATE" run --commit "$(git -C "$R" rev-parse HEAD)" --cwd "$R" > "$W/out-killed" 2> "$W/err-killed" &
  local gate=$!; track "$gate"
  local n=0; while [ ! -s "$W/check-killed.pid" ] && [ "$n" -lt 300 ]; do sleep 0.1; n=$((n + 1)); done
  local check pg
  check="$(cat "$W/check-killed.pid" 2>/dev/null)"; [ -z "$check" ] || track "$check"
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
assert_grep "… and the check the system does not let it stop, with the gate's own words (#884)" 'process group <id> was not stopped' "$P45"
assert_grep "… and a process of the group that outlives the check without a word (#884)" '同一組裡訊號停不掉的其他行程' "$P45"
assert_grep "… and says another session's gate may be running the same command" "別的 session 的閘門" "$P45"
assert_grep "… says the gate prints PGID= for telling its own check apart" 'PGID=' "$P45"
assert_grep "… and that the record says when a signal ended the check" '被訊號終止' "$P45"
assert_grep "Phase 5c has the same rule" "$RULE" "$P5C"
assert_grep "… and points at Phase 4.5 for the rest" "Phase 4.5" "$(printf '%s\n' "$P5C" | grep -F '#541')"

print_summary "ci-gate-stopped"
