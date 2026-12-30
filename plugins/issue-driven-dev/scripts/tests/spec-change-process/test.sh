#!/usr/bin/env bash
# Test: spec-change and the processes around it (#744) — Ctrl-C while it runs, files that its caller closed, output
# that nobody reads, and a folder it may not enter. scripts/port-parity.sh cannot make these: it runs a case to its
# end, with all three files open, in folders it can copy.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
. "$PLUGIN/scripts/lib/version-under-test.sh"
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1
RUN_ROOT="$(plugin_under_test "$PLUGIN" "$WORK")" || exit 1
SC="$RUN_ROOT/scripts/spec-change.py"

repository() { # <name> — a new repository with one commit → R
  R="$WORK/$1"
  git_fixture_init "$R" -b main
  echo a > "$R/a"
  git -C "$R" add a && git -C "$R" commit -q -m a || exit 1
}

echo "spec-change-process: SIGINT while Spectra runs"
# This spectra changes the settings of Claude Code, says that it did, and works until the file $GO is there.
mkdir "$WORK/bin"
cat > "$WORK/bin/spectra" <<'SPECTRA'
#!/bin/sh
if [ "$1" = init ]; then mkdir -p .claude; echo '{"new": 1}' > .claude/settings.json; fi
echo $$ > "$STARTED"
tries=0
while [ ! -e "$GO" ] && [ "$tries" -lt 600 ]; do sleep 0.1; tries=$((tries + 1)); done
if [ "$1" = init ]; then mkdir -p openspec/specs; : > openspec/specs/.gitkeep; fi
SPECTRA
chmod +x "$WORK/bin/spectra"
interrupted() { # <name> <process|group|ignored> <settings before or ""> <subcommand…> → SAID, SETTINGS
  repository "$1"
  if [ -n "$3" ]; then mkdir "$R/.claude"; printf '%s' "$3" > "$R/.claude/settings.json"; fi
  SAID=$(cd "$R" && PATH="$WORK/bin:$PATH" STARTED="$WORK/$1.started" GO="$WORK/$1.go" \
    python3 "$HERE/interrupt.py" "$2" python3 "$SC" "${@:4}")
  if [ -e "$R/.claude/settings.json" ]; then SETTINGS=$(cat "$R/.claude/settings.json"); else SETTINGS=none; fi
}
ENDED="ended by signal 2, stdout [], spectra has ended"
INIT="init --cwd . --issue 7"
# spec-example: swift-executable / Ctrl-C while spectra init runs
for target in process group; do
  # shellcheck disable=SC2086
  interrupted "own-$target" "$target" '{"mine": 1}' $INIT
  assert_eq "sent to the $target: it ends by the signal, and Spectra with it" "$ENDED" "$SAID"
  assert_eq "sent to the $target: the settings are what they were" '{"mine": 1}' "$SETTINGS"
  # shellcheck disable=SC2086
  interrupted "no-$target" "$target" "" $INIT
  assert_eq "sent to the $target, no settings before: it ends by the signal" "$ENDED" "$SAID"
  assert_eq "sent to the $target, no settings before: there are none" none "$SETTINGS"
  assert_eq "sent to the $target: nothing is committed" 1 "$(git -C "$R" rev-list --count HEAD)"
done
# shellcheck disable=SC2086
interrupted ignored ignored '{"mine": 1}' $INIT
assert_eq "a caller that ignores SIGINT: init goes on to its end" \
  'exit 0, stdout [{"status": "ok", "committed": ["openspec/specs/.gitkeep"], "left": []}], spectra has ended' "$SAID"
assert_eq "a caller that ignores SIGINT: the settings are what they were" '{"mine": 1}' "$SETTINGS"
interrupted other process "" open-change --cwd . --issue 7
assert_eq "another subcommand ends by the signal, and Spectra with it" "$ENDED" "$SAID"

echo "spec-change-process: files that the caller closed"
META=openspec/changes/idd-7-x/.openspec.yaml
address() { # <name> — a repository with an address to remove → R
  repository "$1"
  mkdir -p "$R/openspec/changes/idd-7-x"
  echo 'created_by: A <a@example.test>' > "$R/$META"
}
# spec-example: swift-executable / files that the caller closed
for closed in "0<&-" "1>&-" "0<&- 1>&-" "1>&- 2>&-" "0<&- 1>&- 2>&-"; do
  address "closed-$(printf '%s' "$closed" | tr -cd '0-9')"
  eval "python3 \"\$SC\" scrub-authors --cwd \"\$R\" $closed" > "$WORK/output" 2>&1
  assert_eq "with $closed the work is done" "created_by: A" "$(cat "$R/$META")"
done

echo "spec-change-process: output that cannot be written"
# Python has no stdout then and ends with 0; the Swift version says that its answer was lost.
WANT=0; if [ -n "${IDD_TEST_BIN:-}" ]; then WANT=120; fi
address no-stdout
# spec-example: swift-executable / nobody can read the answer
python3 "$SC" scrub-authors --cwd "$R" >&- 2> "$WORK/err"
assert_exit "a closed stdout" "$WANT" $?
assert_eq "a closed stdout: stderr is empty" "" "$(cat "$WORK/err")"
# PYTHONUNBUFFERED, which a cloud session sets, lets the print fail with exit 1 instead of the end of the program with 120
env -u PYTHONUNBUFFERED python3 - "$SC" "$R" 2> "$WORK/err" <<'PYTHON'
import os, subprocess, sys
reader, writer = os.pipe()
os.close(reader)
env = {k: v for k, v in os.environ.items() if k != "PYTHONUNBUFFERED"}   # with it print fails, not the flush at exit (#968)
sys.exit(subprocess.run([sys.executable, sys.argv[1], "scrub-authors", "--cwd", sys.argv[2]], stdout=writer, env=env).returncode)
PYTHON
assert_exit "a stdout without a reader" 120 $?
if [ -n "${IDD_TEST_BIN:-}" ]; then assert_eq "a stdout without a reader: stderr is empty" "" "$(cat "$WORK/err")"; fi

if [ -n "${IDD_TEST_BIN:-}" ]; then   # what Python does depends on the locales of the machine
  printf '[{"id": 1, "author_association": "OWNER", "user": {"login": "x"}, "body": "## Implementation Complete \\u4e2d"}]' > "$WORK/c.json"
  # spec-example: swift-executable / a locale that is not UTF-8
  OUT=$(LC_ALL=en_US.ISO8859-1 python3 "$SC" ic --comments "$WORK/c.json"); RC=$?
  assert_eq "in a locale without U+4E2D it is written in UTF-8" "0 ## Implementation Complete 中" "$RC $OUT"
fi

echo "spec-change-process: a folder that may not be entered"
if [ "$(id -u)" = 0 ]; then
  echo "  (left out: root may enter every folder)"
else
  # Such a folder can be listed. git status passes over what is in it, so the walk has to notice.
  # spec-example: swift-executable / a folder that can be listed and not entered
  for mode in 0444 0644; do
    address "listed-$mode"
    mkdir -p "$R/openspec/changes/z/y"
    echo 'created_by: Q <q@example.test>' > "$R/openspec/changes/z/y/.openspec.yaml"
    chmod "$mode" "$R/openspec/changes/z"
    OUT=$(python3 "$SC" scrub-authors --cwd "$R" 2>/dev/null); RC=$?
    chmod 0755 "$R/openspec/changes/z"
    assert_eq "a folder below one of mode $mode is an error" \
      '2 {"status": "error", "reason": "cannot read openspec/changes/z/y under openspec/changes: Permission denied"}' "$RC $OUT"
    assert_eq "mode $mode: no file is changed" "created_by: A <a@example.test>" "$(cat "$R/$META")"
  done
  address only-files
  mkdir "$R/openspec/changes/z"
  echo x > "$R/openspec/changes/z/x"
  ln -s ../idd-7-x "$R/openspec/changes/z/link"
  chmod 0444 "$R/openspec/changes/z"
  OUT=$(python3 "$SC" scrub-authors --cwd "$R" 2>/dev/null); RC=$?
  chmod 0755 "$R/openspec/changes/z"
  assert_eq "with only files and links in it there is nothing to miss" "0 {\"status\": \"ok\", \"cleaned\": [\"$META\"]}" "$RC $OUT"

  mkdir "$WORK/closed"
  chmod 0644 "$WORK/closed"
  OUT=$(cd "$WORK" && PATH="$WORK/bin:$PATH" python3 "$SC" open-change --cwd closed --issue 7); RC=$?
  chmod 0755 "$WORK/closed"
  assert_eq "the error names the folder, not the program" \
    "2 {\"status\": \"error\", \"change\": \"\", \"reason\": \"\`spectra list --json\` could not be run: [Errno 13] Permission denied: 'closed'\"}" "$RC $OUT"
fi

print_summary spec-change-process
