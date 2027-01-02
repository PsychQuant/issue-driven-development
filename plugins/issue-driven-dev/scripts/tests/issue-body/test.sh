#!/usr/bin/env bash
# Test: an issue body goes through idd-clarify, idd-all-chain and idd-diagnose byte for byte, in bash and in zsh (#802).
#
# The Bash tool runs the user's shell, zsh on macOS. The echo of zsh reads backslash sequences in its argument: `\nu`
# becomes a line break, and `\c` ends the output. Three steps passed an issue body through `echo "$VAR"`; a body with
# LaTeX in it was written back damaged, or cut at the first `\cdot`.
#
# The blocks are cut out of the skills and run as written, with a stub `gh` and a stub gh-egress.sh.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
HELPER="$PLUGIN/scripts/issue-body.py"
W=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT

mkdir -p "$W/bin" "$W/root/scripts"
mkdir -p "$W/root/scripts/lib"
cp "$HELPER" "$PLUGIN/scripts/clarity-gate.py" "$PLUGIN/scripts/clarity-rows.py" "$W/root/scripts/"
cp "$PLUGIN/scripts/lib/"*.py "$PLUGIN/scripts/lib/unattended-state.sh" "$W/root/scripts/lib/"   # the gate imports clarity.py (#835); target-place.py its REST helpers
cp "$PLUGIN/scripts/target-place.py" "$W/root/scripts/"   # Step 6 of idd-clarify asks it whether the user may write (#363)
mkdir -p "$W/home"   # where a local record of a third-party issue would go: never the real one
cat > "$W/bin/gh" <<'STUB'
#!/usr/bin/env bash
# the write-access read of idd-clarify Step 6 (#363): here the user may write
[ "$1 $2 $#" = "api repos/o/r 2" ] && { echo '{"full_name":"o/r","permissions":{"push":true,"pull":true}}'; exit 0; }
[ -z "${GH_RC:-}" ] || { echo "gh: HTTP 502" >&2; exit "$GH_RC"; }
echo "a notice of gh" >&2
cat "$BODY_FILE"; echo
STUB
cat > "$W/root/scripts/gh-egress.sh" <<'STUB'
while [ $# -gt 0 ]; do case "$1" in --body) printf '%s' "$2" > "$SENT"; shift 2 ;; *) shift ;; esac; done
STUB
chmod +x "$W/bin/gh"
export SENT="$W/sent" BODY_FILE="$W/body"

fence_after() { # file, heading text -> the first ```bash block after it
  awk -v h="$2" 'index($0, h) == 1 { on = 1 } on && /^```bash/ { f = 1; next } f && /^```/ { exit } f' "$1"
}
SK="$PLUGIN/skills"
fence_after "$SK/idd-all-chain/SKILL.md" '##### proceed-anyway audit trail PATCH (bash)' > "$W/chain.sh"
{ echo 'abort() { printf "ABORT: %s\n" "$*" >&2; exit 1; }'
  echo 'STATUS_ARGS=(--status "$STATUS_RAW")'   # as Step 1 collects it (suite skill-arg-parsing); an array is not exported
  fence_after "$SK/idd-clarify/SKILL.md" '### Step 3: Read issue body'
  fence_after "$SK/idd-clarify/SKILL.md" '### Step 5b: Update mode'
  fence_after "$SK/idd-clarify/SKILL.md" '### Step 6: PATCH body'; } > "$W/clarify.sh"
# The gate block carries its own values (#414): the placeholders get this run's, as a model would write them.
cp "$PLUGIN/scripts/block-values.py" "$W/root/scripts/"
fence_after "$SK/idd-diagnose/SKILL.md" '### Step 0.5: Clarity Surface PR Gate' \
  | sed -e "s|'<N>'|'5'|" -e "s|'<OWNER/REPO>'|'o/r'|" -e "s|'<CWD>'|'$W'|" > "$W/gate.sh"
require "the gate block has no placeholder left" bash -c '! grep -q "<N>\|<OWNER/REPO>\|<CWD>" "$1"' _ "$W/gate.sh"
for f in chain clarify gate; do require "the $f block was found" grep -q 'python3 -I' "$W/$f.sh"; done

run() { # shell, block, NAME=value… -> RC; the body written is in $SENT
  local sh="$1" block="$2"; shift 2; rm -f "$SENT"
  if [ "$sh" = zsh ]; then set -- "$@" zsh -f; else set -- "$@" "$sh"; fi
  env PATH="$W/bin:$PATH" HOME="$W/home" CLAUDE_PLUGIN_ROOT="$W/root" GITHUB_REPO=o/r SCRUB_LEVEL=warn "$@" "$block" > "$W/out" 2> "$W/err"; RC=$?
}
sent() { if [ -e "$SENT" ]; then echo yes; else echo no; fi; }
# `\nu`, `\equiv`, `\theta`, `\cdot`, `\\`, a percent sign, a tab
TEX='## Problem

$\nu \equiv \theta$, $a \cdot b$, `\\x41`, 100%s	tab'
CLAR='### Clarity Surface(idd-clarify run 2026-12-18T07:56:40Z)

| Type | Source | Question for you | Status |
|---|---|---|---|
| ambiguity | "$\cdot$ or a \| bar" | which \nu? | surfaced |
| terminology | "b" | what? | surfaced |'
REST='---

## Current Status

$\end{x}$'

SHELLS="bash"; command -v zsh >/dev/null 2>&1 && SHELLS="bash zsh"
[ "$SHELLS" = "bash zsh" ] || echo "SKIP: zsh is not installed" >&2

# spec-example: gh-egress-call-sites / bodies with backslashes
for sh in $SHELLS; do
  echo "$sh"
  printf '%s\n\n%s\n\n%s' "$TEX" "$CLAR" "$REST" > "$BODY_FILE"
  run "$sh" "$W/chain.sh" ROOT_ISSUE=5
  assert_eq "$sh: the chain audit block exits 0" 0 "$RC"
  python3 -I - "$BODY_FILE" "$SENT" > "$W/v" 2>&1 <<'PY'
import re, sys
old, new = (open(p, "rb").read().decode() for p in sys.argv[1:3])
m = re.search(r"### Chain pre-flight: diagnosis bypassed\n.*?default\n\n(?=---\n)", new, re.S)
print("kept" if m and new[:m.start()] + new[m.end():] == old else "changed")
PY
  assert_eq "$sh: without the audit block, what the chain writes is the body it read" kept "$(cat "$W/v")"

  run "$sh" "$W/clarify.sh" NUMBER=5 'STATUS_RAW=resolved=1,it is $\cdot$ | not \nu'
  assert_eq "$sh: clarify --status exits 0" 0 "$RC"
  python3 -I - "$BODY_FILE" "$SENT" > "$W/v" 2>&1 <<'PY'
import sys
old, new = (open(p, "rb").read().decode().split("\n") for p in sys.argv[1:3])
diff = [(a, b) for a, b in zip(old, new) if a != b]
assert len(old) == len(new) and len(diff) == 1, diff
a, b = diff[0]
head = a[:a.rindex("| surfaced |")]
assert b.startswith(head + "| resolved @ 20") and b.endswith(r"(reason: it is $\cdot$ \| not \nu) |"), b
print("one cell")
PY
  assert_eq "$sh: clarify --status changes the Status cell of that row and nothing else" "one cell" "$(cat "$W/v")"
  # the same body below a summary that asks for the answers; row 2 is the last one without one (#352)
  TODO='- **要你做的事**：'; ASK='回答下面 Clarity Surface 表裡還沒回答的問題'
  printf '## 摘要\n\n%s\n\n<details>\n<summary>原文與細節</summary>\n\n%s\n\n</details>\n\n%s\n\n%s' "$TODO$ASK" "$TEX" "${CLAR/| surfaced |/| resolved |}" "$REST" > "$BODY_FILE"
  run "$sh" "$W/clarify.sh" NUMBER=5 STATUS_RAW=resolved=2
  assert_eq "$sh: clarify --status in a body with a summary changes that cell and the item of the summary" "0|$TODO沒有|| terminology | \"b\" | what? | resolved @ T |" \
    "$RC|$(diff "$BODY_FILE" "$SENT" | sed -n 's/^> //p' | sed 's/@ [0-9TZ:-]*/@ T/' | paste -sd '|' -)"
  printf '%s\n\n%s\n\n%s' "$TEX" "$CLAR" "$REST" > "$BODY_FILE"
  run "$sh" "$W/clarify.sh" NUMBER=5 STATUS_RAW=resolved=9
  assert_eq "$sh: a row that does not exist stops, and nothing is written" "1|no" "$RC|$(sent)"
  assert_output_grep "$sh: ...and the valid rows are printed" "rows 1..2" "$W/err"
  run "$sh" "$W/clarify.sh" NUMBER=5 STATUS_RAW=resolved=1 GH_RC=1
  assert_eq "$sh: a body that could not be read is not written back" "1|no" "$RC|$(sent)"

  run "$sh" "$W/gate.sh" NUMBER=5 IDD_ALL_UNATTENDED=1   # with a person the rows are asked: suite clarity-rows
  assert_eq "$sh: the clarity gate sees the block after \\cdot and refuses" 1 "$RC"
  assert_output_grep "$sh: ...with both rows" "SURFACED=2" "$W/out"
done

echo "insert-audit"
ins() { printf '%s' "$1" | IDD_BLOCK=$'\n### A\n\n- x' python3 -I "$HELPER" insert-audit; }
assert_eq "above the first ---" $'a\n\n### A\n\n- x\n\n---\n\nb\n\n---' "$(ins $'a\n\n---\n\nb\n\n---')"
assert_eq "no ---: on top, with one of its own" $'### A\n\n- x\n\n---\n\nbody' "$(ins body)"
assert_eq "a setext underline is not a separator" $'### A\n\n- x\n\n---\n\nTitle\n---\nb' "$(ins $'Title\n---\nb')"
printf 'a\r\n\r\n---\r\nb' > "$W/crlf"
IDD_BLOCK='### A' python3 -I "$HELPER" insert-audit < "$W/crlf" > "$W/crlf.out"
assert_true "CRLF lines stay as they were" 'printf "a\r\n\r\n### A\n\n---\r\nb" | cmp -s - "$W/crlf.out"'
printf body | IDD_BLOCK='' python3 -I "$HELPER" insert-audit > "$W/out" 2>/dev/null; assert_exit "an empty block → 2" 2 $?

echo "the Status cell of a row (clarity-rows.py apply --status, #422)"
ROWS="$PLUGIN/scripts/clarity-rows.py"
row() { printf '%s' "$1" | python3 -I "$ROWS" apply --status "$3=$2${4:+,$4}" 2>&1 >/dev/null; }
T='### Clarity Surface

| Type | Status | Note |
|---|---|---|
| a | dismissed @ 2026-05-21T22:18:33Z (reason: y) | n |
| b |'
assert_eq "dismissed to resolved keeps the earlier time" "row 1 status: resolved (was: dismissed @ 2026-05-21T22:18:33Z; reason: z)" "$(row "$T" 1 resolved z)"
assert_grep "the same action again writes a new time" "row 1 status: dismissed @ 20" "$(row "$T" 1 dismissed)"
assert_grep "a row without a Status cell" "row 2 has no Status cell" "$(row "$T" 2 resolved)"
printf x | python3 -I "$ROWS" apply --status resolved=1 2>/dev/null; assert_exit "no block → 3" 3 $?
assert_grep "a block inside a closed fence is an example" "has no" "$(row $'```\n'"$T"$'\n```' 1 resolved)"

# spec-example: gh-egress-call-sites / a table shown as an example
EX='### Clarity Surface

```
| Type | Source | Question for you | Status |
|---|---|---|---|
| ambiguity | "example" | ? | surfaced |
### not a heading
```

| Type | Source | Question for you | Status |
|---|---|---|---|
| ambiguity | "real" | ? | surfaced |'
OUT=$(printf '%s' "$EX" | python3 -I "$ROWS" apply --status resolved=1 2>/dev/null)
assert_grep "a table inside a code block of the block is an example: row 1 is the real table's" '| ambiguity | "real" | ? | resolved @ ' "$OUT"
assert_grep "...and the example is unchanged" '| ambiguity | "example" | ? | surfaced |' "$OUT"

echo "no value goes into a pipe through echo"
# `echo "$VAR" |`, `<(echo "$VAR")`: whatever the value is today, in zsh the reader gets another text than the variable
# holds. Closed over the skills, references and rules; a line that only prints a message is not a pipe.
scan() { grep -rnE 'echo (-[neE]+ +)?"?\$[{]?[A-Za-z_]+[}]?"? *(\||\\$)|<\(echo ' "$@"; }
printf '%s\n' 'A=$(echo "$BODY" | head)' 'comm <(echo "$B") x' 'echo "${C}" \' 'D=$(echo $E | cut -f1)' > "$W/bad.md"
assert_eq "the scan sees the forms it exists to stop" 4 "$(scan "$W/bad.md" | grep -c .)"
scan "$SK" "$PLUGIN/references" "$PLUGIN/rules" > "$W/hits"; SCAN_RC=$?
assert_eq "no skill, reference or rule pipes a variable through echo" "1|" "$SCAN_RC|$(cat "$W/hits")"
print_summary "issue-body (#802)"
