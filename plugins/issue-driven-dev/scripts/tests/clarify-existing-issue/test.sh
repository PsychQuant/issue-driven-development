#!/usr/bin/env bash
# test.sh — /idd-clarify works on an issue that exists, and reads its terminology library on every run (#135, #952).
#
# The blocks of Step 3, Step 5a and Step 6 are cut out of the SKILL.md and run as written, in bash and in zsh. `gh`
# and `gh-egress.sh` are stubs: what would be written to GitHub lands in a file.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
W=$(mktemp -d "${TMPDIR:-/tmp}/idd-cei.XXXXXX") || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT
SKILL="$PLUGIN/skills/idd-clarify/SKILL.md"

ROOT="$W/root"; mkdir -p "$ROOT/scripts" "$ROOT/references" "$W/bin" "$W/home"
ln -s "$PLUGIN/scripts/lib" "$ROOT/scripts/lib"; cp "$PLUGIN/scripts/target-place.py" "$ROOT/scripts/"
cat > "$ROOT/scripts/gh-egress.sh" <<'STUB'
while [ $# -gt 0 ]; do case "$1" in --body) printf '%s' "$2" > "$SENT"; shift 2 ;; *) shift ;; esac; done
STUB
cat > "$W/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
case "$1 $2" in
  "api repos/o/r") echo '{"full_name":"o/r","permissions":{"push":true,"pull":true}}' ;;
  "issue view")    [ "$3" = 5 ] || { echo "GraphQL: Could not resolve to an issue with the number of $3." >&2; exit 1; }
                   echo "the body" ;;
  *) echo "unexpected gh call: $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$W/bin/gh"
export SENT="$W/sent" GH_LOG="$W/gh.log" IDD_GH_BIN="$W/bin/gh"

step() { awk -v h="$1" 'index($0, h) == 1 { on = 1 } on && /^```bash/ { f = 1; next } f && /^```/ { exit } f' "$SKILL"; }
# How a scan puts the block behind the body stands in the text of Step 6, not in a block: it is read from there too.
{ step '### Step 3: Read issue body'
  sed -n 's/.*scan mode 用 `\(NEW_BODY=[^`]*\)`.*/\1/p' "$SKILL"
  step '### Step 6: PATCH body'; } > "$W/scan.sh"
step '### Step 5a: Scan mode' > "$W/library.sh"; echo 'printf "%s\n" "$LIBRARY_CONTENT"' >> "$W/library.sh"
require "Step 3 and Step 6 are found" bash -c 'grep -q "gh issue view" "$1" && grep -q "gh-egress.sh\" edit" "$1"' _ "$W/scan.sh"
assert_eq "...and how a scan makes the new body, once" 1 "$(grep -c '^NEW_BODY=' "$W/scan.sh")"
require "the library block of Step 5a is found" grep -q 'terminology-canonical.md' "$W/library.sh"

run() { # block, NAME=value… → RC; stdout in $W/out, stderr in $W/err, the body written in $SENT
  local block="$1"; shift; rm -f "$SENT"; : > "$GH_LOG"
  if [ "$sh" = zsh ]; then set -- "$@" zsh -f; else set -- "$@" "$sh"; fi
  (cd "$W" && env PATH="$W/bin:$PATH" HOME="$W/home" CLAUDE_PLUGIN_ROOT="$ROOT" GITHUB_REPO=o/r SCRUB_LEVEL=warn "$@" "$W/$block.sh") > "$W/out" 2> "$W/err"; RC=$?
}
sent() { if [ -e "$SENT" ]; then cat "$SENT"; else echo "(nothing written)"; fi; }

SHELLS="bash"; command -v zsh > /dev/null 2>&1 && SHELLS="bash zsh"
LIB="$ROOT/references/terminology-canonical.md"
for sh in $SHELLS; do
  # spectra-scenario: idd-clarify / The issue cannot be read / an issue number that does not exist
  run scan NUMBER=5 CLARITY_BLOCK='### Clarity Surface'
  assert_eq "[$sh] an issue that exists: the block goes behind its body" "0|the body

### Clarity Surface" "$RC|$(sent)"
  assert_eq "[$sh] ...and only the body was asked for, not whether the issue is open" "issue view 5 --repo o/r --json body --jq .body" "$(grep '^issue ' "$GH_LOG")"
  refute_output_grep "[$sh] ...in no other way either" "issues/5" "$GH_LOG"
  run scan NUMBER=6 CLARITY_BLOCK='### Clarity Surface'
  assert_eq "[$sh] an issue that cannot be read: stop, and nothing is written" "1|(nothing written)" "$RC|$(sent)"
  assert_output_grep "[$sh] ...and it names the issue and the repository" "ABORT: Cannot read issue #6 from o/r" "$W/err"

  # spectra-scenario: idd-clarify / The library changes between two runs / a row added to the library
  printf 'first\n' > "$LIB"; run library
  assert_eq "[$sh] the library as it is at the first run" "0|first" "$RC|$(cat "$W/out")"
  printf 'first\nsecond\n' > "$LIB"; run library
  assert_eq "[$sh] the next run reads what was added" "0|first second" "$RC|$(tr '\n' ' ' < "$W/out" | sed 's/ $//')"
  rm "$LIB"; run library
  assert_eq "[$sh] without the library the run stops" "1|" "$RC|$(cat "$W/out")"
  assert_output_grep "[$sh] ...and says which file is missing" "ABORT: Terminology library missing: $LIB" "$W/err"
done
assert_eq "no step of the skill makes an issue" "" "$(grep -nE 'issue create|gh-egress\.sh"? create' "$SKILL")"

print_summary clarify-existing-issue
