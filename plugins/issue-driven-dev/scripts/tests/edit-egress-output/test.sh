#!/usr/bin/env bash
# test.sh — what idd-edit-helper.py passes on from gh-egress.sh (#567).
#
# Every write the helper makes goes through its _egress(), which runs
# gh-egress.sh and returns the exit code. It used to copy gh-egress's stdout to
# its own stderr every time. On a write that stdout is gh's API response: the
# edited comment as JSON, body included. The agent's Bash tool reads stderr too,
# so each `apply` put the whole comment into the context a second time, ahead
# of the three lines the caller needs (RESULT=, BACKUP_ID=, URL=).
#
# The contract checked here: on success nothing from gh-egress's stdout is
# passed on; on failure all of it goes to stderr; stdout stays clean either
# way; the exit code and gh-egress's own stderr pass through unchanged.
#
# The helper finds gh-egress.sh next to its own file, so each case copies the
# helper into a scratch directory beside a stand-in gh-egress.sh and calls
# _egress() there. No network, no real gh-egress.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HELPER="$HERE/../../idd-edit-helper.py"
. "$HERE/../../lib/assert-helpers.sh"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cp "$HELPER" "$WORK/idd-edit-helper.py"; ln -s "$(dirname "$HELPER")/lib" "$WORK/lib"   # it imports lib/mainworktree.py (#875)

# The stand-in prints a marker line and a JSON response on stdout, a gate
# message on stderr, records its arguments, and exits with $STUB_RC.
cat > "$WORK/gh-egress.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" > "$STUB_ARGS"
echo "gh-egress: stderr gate message" >&2
echo "STDOUT-MARKER-LINE"
printf '{"id": 101, "body": "RESPONSE-BODY-TEXT", "user": {"url": "x"}}\n'
exit "${STUB_RC:-0}"
STUB

cat > "$WORK/call.py" <<'PY'
import importlib.util, os, sys
here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("idd_edit_helper", os.path.join(here, "idd-edit-helper.py"))
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
rc = mod._egress(sys.argv[1:])
sys.stdout.flush(); sys.stderr.flush()
sys.exit(rc)
PY

# call <rc the stand-in exits with> <args...> → exit code; output in $WORK/out and $WORK/err
call() {
  local rc="$1"; shift
  STUB_RC="$rc" STUB_ARGS="$WORK/args" python3 "$WORK/call.py" "$@" > "$WORK/out" 2> "$WORK/err"
}

# ── the stand-in is really what runs ──
call 0 edit-comment 101 --repo o/r --body-file /nonexistent/new.md
assert_exit "success: exit code 0 is passed through" 0 $?
assert_eq "the stand-in received the arguments unchanged" \
  "edit-comment 101 --repo o/r --body-file /nonexistent/new.md" "$(cat "$WORK/args")"

# ── success: the response is not passed on ──
assert_eq "success: nothing on stdout" "" "$(cat "$WORK/out")"
refute_output_grep "success: the response body is not on stderr" "RESPONSE-BODY-TEXT" "$WORK/err"
refute_output_grep "success: no stdout line of gh-egress is on stderr" "STDOUT-MARKER-LINE" "$WORK/err"
assert_output_grep "success: gh-egress's own stderr still reaches the caller" "gh-egress: stderr gate message" "$WORK/err"
assert_eq "success: stderr holds that one line and nothing else" "1" "$(grep -c . "$WORK/err")"

# ── failure: everything is shown ──
call 1 edit-comment 101 --repo o/r --body-file /nonexistent/new.md
assert_exit "failure: exit code 1 is passed through" 1 $?
assert_eq "failure: still nothing on stdout" "" "$(cat "$WORK/out")"
assert_output_grep "failure: gh-egress's stdout is on stderr" "STDOUT-MARKER-LINE" "$WORK/err"
assert_output_grep "failure: the response is on stderr" "RESPONSE-BODY-TEXT" "$WORK/err"
assert_output_grep "failure: gh-egress's own stderr is there too" "gh-egress: stderr gate message" "$WORK/err"

# ── other non-zero codes are failures too (gh-egress uses several) ──
call 15 check --body-file /nonexistent/new.md
assert_exit "exit code 15 is passed through" 15 $?
assert_output_grep "exit 15: the output is shown" "STDOUT-MARKER-LINE" "$WORK/err"

# ── the helper has one place that runs gh-egress.sh ──
assert_eq "gh-egress.sh is named in one subprocess call site" "1" \
  "$(grep -c '"gh-egress.sh"' "$HELPER")"

print_summary "edit-egress-output"
