#!/usr/bin/env bash
# Test: idd-update reads an issue without an echo-to-jq step, and the body it writes back starts with the body it read (#345).
#
# The incident: a session fetched body and comments as one JSON value, kept it in a variable and piped it to jq with
# `echo`. An echo that reads backslashes (zsh's builtin; bash with xpg_echo) turned the escaped `\n` of valid JSON into
# real newlines, jq refused the text, BODY was empty, and "" + Current Status replaced the whole issue.
#
# Step 1's read-issue block and Step 5's splice block are RUN out of SKILL.md, under bash with xpg_echo and under zsh
# when it is installed, against a stub gh that answers with valid JSON as gh does: a multi-line body and a comment that
# holds a control character (U+0001, escaped in the JSON). The stub applies the block's own --jq expression with jq.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-update/SKILL.md"
. "$PLUGIN/scripts/lib/assert-helpers.sh"

command -v jq >/dev/null 2>&1 || { echo "✗ jq is needed to stand in for gh's --jq" >&2; exit 1; }
python3 -c 'import markdown_it' 2>/dev/null || { echo "✗ markdown-it-py missing (scripts/requirements-egress.txt)" >&2; exit 1; }

READ="$(awk '/# >>> read-issue/{f=1; next} /# <<< read-issue/{f=0} f' "$SKILL")"
assert_true "Step 1 has a read-issue block" '[ -n "$READ" ]'
SPLICE="$(awk '/^```bash/{buf=""; f=1; next} f&&/^```/{if (index(buf, "current_status_splice.py")) {printf "%s", buf; exit} f=0; next} f{buf=buf $0 "\n"}' "$SKILL")"
assert_true "Step 5 has its splice block" '[ -n "$SPLICE" ]'

# ── drift lock: nothing in the skill pipes a variable to jq through echo ──────────────────────────────────────────
HITS="$(grep -nE 'echo[[:space:]]+(-[a-zA-Z]+[[:space:]]+)?"?\$[{A-Za-z_][^|]*\|[[:space:]]*jq' "$SKILL" || true)"
assert_eq "no echo-to-jq pipe in idd-update (zsh's echo turns escaped JSON newlines into real ones)" "" "$HITS"
refute_grep "Step 1 does not read body and comments as one JSON value" "gh issue view" "$(printf '%s\n' "$READ" | grep -v '^[[:space:]]*#')"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/idd-update-read-XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/root/scripts/lib" "$TMP/home"
cp "$PLUGIN/scripts/lib/"*.py "$TMP/root/scripts/lib/"; cp "$PLUGIN/scripts/lib/actionability.sh" "$TMP/root/scripts/lib/"
cp "$PLUGIN/scripts/target-place.py" "$TMP/root/scripts/"   # Step 5 asks it whether the user may write (#364)
# The issue as GitHub's REST API returns it: a body of several lines, then two comments, one with a U+0001 in it.
python3 - "$TMP" <<'PY'
import json, sys
d = sys.argv[1]
body = "## Problem\n\nIt breaks.\n\n## Expected\n\nIt works.\n\n---\n\n### Clarity Surface\n\n| a | b |\n|---|---|\n| 1 | 2 |"
json.dump({"title": "t", "state": "open", "labels": [{"name": "bug"}], "body": body}, open(d + "/issue.json", "w"))
json.dump({"full_name": "o/r", "permissions": {"push": True, "pull": True}}, open(d + "/repo.json", "w"))
json.dump([{"author_association": "MEMBER", "body": "## Diagnosis\n\nline one\nline two \u0001 tail"},
           {"author_association": "NONE", "body": "## Meeting Plan\n\nfrom outside"}], open(d + "/comments.json", "w"))
open(d + "/body.txt", "w").write(body)
PY
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
# gh api <path> [--paginate] --jq <expr>: the expression is applied to the fixture with jq, as gh applies it
path="$2"; expr=""; shift 2
while [ $# -gt 0 ]; do case "$1" in --jq) expr="$2"; shift 2 ;; *) shift ;; esac; done
case "$path" in
  repos/o/r)                   src="$FIX/repo.json" ;;
  repos/o/r/issues/7)          src="$FIX/issue.json" ;;
  repos/o/r/issues/7/comments) src="$FIX/comments.json" ;;
  *) echo "unexpected gh api $path" >&2; exit 1 ;;
esac
if [ -n "$expr" ]; then jq -cr "$expr" "$src"; else cat "$src"; fi
STUB
chmod +x "$TMP/bin/gh"
cat > "$TMP/root/scripts/gh-egress.sh" <<'STUB'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do case "$1" in --body) printf '%s' "$2" > "$SENT"; shift 2 ;; *) shift ;; esac; done
STUB
NEW_STATUS=$'---\n\n## Current Status\n\n**Phase**: diagnosed\n\n### Blocking\n- (none)'

run_in() { # $1 = the shell and its options, $2 = label
  local sh="$1" label="$2" out rc
  # shellcheck disable=SC2086  # $sh is a command and its options
  out="$(cd "$TMP" && env PATH="$TMP/bin:$PATH" FIX="$TMP" NUMBER=7 GITHUB_REPO=o/r $sh -c "$READ" 2>"$TMP/err")"; rc=$?
  assert_exit "$label: the read-issue block succeeds" 0 "$rc"
  assert_grep "$label: … the issue line (state as Step 2 compares it)" '"state":"OPEN"' "$(printf '%s\n' "$out" | sed -n 1p)"
  printf '%s\n' "$out" > "$TMP/out1"
  assert_true "$label: … the body is printed for reading, every line of it (Step 4 keeps ### Tasks from it)" \
    'python3 -c "import sys; o=open(sys.argv[1]).read(); b=open(sys.argv[2]).read(); sys.exit(0 if \"--- body (read only) ---\n\" + b + \"\n--- comments ---\n\" in o else 1)" "$TMP/out1" "$TMP/body.txt"'
  assert_eq "$label: … one valid JSON line per comment after the comments line (the U+0001 stays escaped)" 2 \
    "$(sed -n '/^--- comments ---$/,$p' "$TMP/out1" | sed 1d | python3 -c 'import json,sys; print(sum(1 for l in sys.stdin if l.strip() and json.loads(l).get("author_association")))')"
  rm -f "$TMP/sent"
  # shellcheck disable=SC2086
  # HOME: the local record of a third-party issue goes below it (#364) — never the real one
  ( cd "$TMP" && env PATH="$TMP/bin:$PATH" FIX="$TMP" NUMBER=7 GITHUB_REPO=o/r NEW_STATUS="$NEW_STATUS" SCRUB_LEVEL=warn \
      HOME="$TMP/home" IDD_GH_BIN="$TMP/bin/gh" CLAUDE_PLUGIN_ROOT="$TMP/root" SENT="$TMP/sent" $sh -c "$SPLICE" ) >/dev/null 2>"$TMP/err5"; rc=$?
  assert_exit "$label: the Step 5 block sends" 0 "$rc"
  assert_true "$label: … the body sent starts with the body that was read, every line of it" \
    'python3 -c "import sys; s=open(sys.argv[1]).read(); b=open(sys.argv[2]).read(); sys.exit(0 if s.startswith(b) else 1)" "$TMP/sent" "$TMP/body.txt"'
  assert_eq "$label: … the user may write here, so nothing went to a local record" "" "$(find "$TMP/home" -type f 2>/dev/null)"
}
# spectra-scenario: gh-egress-call-sites / An echo that reads backslashes
run_in "bash -O xpg_echo" "bash with xpg_echo"
# zsh -f: no ~/.zshenv, which may put the real gh ahead of the stub on PATH
if command -v zsh >/dev/null 2>&1; then run_in "zsh -f" "zsh"; else echo "  (zsh not installed: the zsh run is skipped)"; fi

print_summary "idd-update-read"
