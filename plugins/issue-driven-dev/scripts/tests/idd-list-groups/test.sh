#!/usr/bin/env bash
# Test: which group an issue lands in on /idd-list, and what the listing says about the groups.
#
# #337 — Step 3.7 said a `blocked` label and a "wait-class" next step also put an issue in the Blocked group.
# No step computed either since the three-signal gate (3.1.0): the group comes from `idd_actionability_group`
# alone. Both signals are retired; the Blocked group has one source, the `### Blocking` section. This suite
# runs the Step 3.7 block as it stands in the SKILL.md on disk, so a rule that is only claimed in prose
# cannot pass it.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN_ROOT/skills/idd-list/SKILL.md"
REF="$PLUGIN_ROOT/references/actionability-gate.md"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

T=$(mktemp -d "${TMPDIR:-/tmp}/idd-list-groups.XXXXXX")
trap 'rm -rf -- "$T"' EXIT
mkdir -p "$T/bin"

# ── the Step 3.7 block, read from the file (never passed as one argument: #781) ──
python3 -I - "$SKILL" "$T/block.sh" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
step = text.split("\n### Step 3.7", 1)[1].split("\n### Step ", 1)[0]
blocks = re.findall(r"```bash\n(.*?)\n```", step, re.S)
block = next(b for b in blocks if "idd_actionability_verdict" in b)
open(sys.argv[2], "w", encoding="utf-8").write(block + "\n")
PY
assert_true "the Step 3.7 block was found in the skill" "[ -s '$T/block.sh' ]"

# The block is written for a loop over the listed numbers (`continue` leaves a row). The wrapper adds that
# loop and prints the group the block decided; nothing else is added.
{
  printf 'set -euo pipefail\nfor n in $NUMS; do\n'
  cat "$T/block.sh"
  printf '\nprintf "group #%%s: %%s\\n" "$n" "$GROUP"\ndone\n'
} > "$T/run.sh"

# gh must not be needed: every fixture issue has fewer than 100 comments and a trusted author.
printf '#!/usr/bin/env bash\necho "unexpected gh $*" >&2\nexit 1\n' > "$T/bin/gh"
chmod +x "$T/bin/gh"

python3 -I - "$T/issues.json" <<'PY'
import json, sys
diag = "## Diagnosis\n\n### Type\nbug\n\n### Complexity\nSimple\n"
def body(blocking):
    return "## Problem\nx\n\n## Current Status\n\n**Phase**: diagnosed\n\n### Blocking\n" + blocking + "\n"
def issue(n, labels, blocking, diagnosed=True):
    comments = [{"body": diag, "authorAssociation": "OWNER", "author": {"login": "maintainer"}}] if diagnosed else []
    return {"number": n, "state": "OPEN", "labels": [{"name": l} for l in labels],
            "body": body(blocking), "comments": comments}
json.dump([
    issue(1, ["blocked"], "- (none)"),                       # the label alone
    issue(2, [], "- waits for the vendor's reply"),          # control: the Blocking section
    issue(3, ["blocked"], "- (none)", diagnosed=False),      # the label, never diagnosed
    issue(4, ["blocked", "parking-lot"], "- (none)"),        # the label next to a real signal
], open(sys.argv[1], "w"))
PY

OUT="$T/out.txt"
NUMS="1 2 3 4" ISSUES_JSON="$(cat "$T/issues.json")" GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" \
  PATH="$T/bin:$PATH" "$BASH" "$T/run.sh" > "$OUT" 2> "$T/err.txt"; RC=$?
assert_eq "the block runs over four issues without stopping the listing" 0 "$RC"
assert_output_grep "#337: a blocked label with an empty Blocking section is actionable" 'group #1: actionable' "$OUT"
refute_output_grep "#337: … and is not in the Blocked group"                           'group #1: blocked' "$OUT"
assert_output_grep "control: a filled Blocking section is the Blocked group"          'group #2: blocked' "$OUT"
assert_output_grep "#337: the label does not turn an undiagnosed issue into a blocked one" 'group #3: undiagnosed' "$OUT"
assert_output_grep "#337: the label next to parking-lot leaves the issue parked"      'group #4: parked' "$OUT"
assert_output_grep "the gate line of the label-only issue names no reason"            'gate #1: VEXIT=0 TIER=Simple REASONS= ' "$OUT"
refute_output_grep "no gh call was needed" 'unexpected gh' "$T/err.txt"

# ── the skill no longer claims the two retired signals (#337) ───────────────
refute_output_grep "idd-list: no claim that a blocked label feeds the Blocked group" 'blocked` label（若 repo 有此慣例）' "$SKILL"
refute_output_grep "idd-list: no 'display signal outside the gate' claim"            '顯示訊號' "$SKILL"
refute_output_grep "idd-list: Step 5 names no blocked-label / wait signal"           'blocked-label / wait' "$SKILL"
assert_output_grep "idd-list: Step 3.7 says the Blocked group has one source"        'Blocked 組只有一個來源' "$SKILL"
assert_output_grep "idd-list: Step 5 says the same"                                  'Blocked 組（reason 含 `blocking-nonempty`' "$SKILL"
assert_output_grep "reference: the two signals are recorded as retired"              'retired in 3.1.0' "$REF"

print_summary "idd-list-groups"
