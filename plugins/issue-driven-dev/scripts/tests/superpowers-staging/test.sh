#!/usr/bin/env bash
# test.sh — drift-guard for the #111 pre-implementation staging hand-off to
# superpowers (change reshape-plan-preimpl-tier, spec superpowers-integration).
#
# WHY A CONTENT DRIFT-GUARD: the hand-off is prose (README stage-mapping table +
# idd-issue / idd-diagnose pointers) plus two mechanical filesystem invariants
# (no self-built staging skill; idd-plan stays superpowers-free). Assertions are
# on canonical tokens + filesystem presence, non-line-bound.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$HERE/../../.."
README="$PLUGIN_ROOT/README.md"
DIAGNOSE="$PLUGIN_ROOT/skills/idd-diagnose/SKILL.md"
ISSUE="$PLUGIN_ROOT/skills/idd-issue/SKILL.md"
PLAN_DIR="$PLUGIN_ROOT/skills/idd-plan"

HELPERS="$HERE/../../lib/assert-helpers.sh"
[ -f "$HELPERS" ] || { echo "✗ missing $HELPERS — cannot run suite" >&2; exit 1; }
. "$HELPERS"

assert_file_exists "README.md exists" "$README"
assert_file_exists "idd-diagnose SKILL.md exists" "$DIAGNOSE"
assert_file_exists "idd-issue SKILL.md exists" "$ISSUE"
R="$(cat "$README" 2>/dev/null || echo "")"
D="$(cat "$DIAGNOSE" 2>/dev/null || echo "")"
I="$(cat "$ISSUE" 2>/dev/null || echo "")"

IDD_UNIQUE="IDD 獨有 — 無 superpowers 對應"

# ── Task 4.1 — pre-implementation staging hand-off to superpowers ──
# README carries an IDD↔superpowers stage-mapping table naming superpowers:brainstorming
# and marking the verify ensemble + close audit trail as IDD-unique (no counterpart).
assert_grep "README: stage-mapping table title (#111)"            "IDD ↔ superpowers" "$R"
assert_grep "README: names superpowers:brainstorming as staging dest" "superpowers:brainstorming" "$R"
assert_grep "README: verify ensemble marked IDD-unique"           "$IDD_UNIQUE"        "$R"

# idd-issue (summary step) and idd-diagnose (design-heavy) surface a non-binding
# hand-off pointer naming superpowers:brainstorming.
assert_grep "idd-diagnose: design-heavy hand-off pointer"         "superpowers:brainstorming" "$D"
assert_grep "idd-issue: summary-step hand-off pointer"            "superpowers:brainstorming" "$I"

# The pre-flight of the root cause analysis, run as written: without superpowers no Diagnosis is written, and the last
# line says so, because /idd-all ends its run of the issue on it (#422, #397).
# spectra-scenario: idd-diagnose-clarity-gate / Another step stops the diagnosis / the last line of the other stops
PF=$(mktemp -d "${TMPDIR:-/tmp}/idd-staging-XXXXXX") || exit 1
mkdir -p "$PF/scripts"; cp "$PLUGIN_ROOT/scripts/block-values.py" "$PF/scripts/"
awk '/^```bash$/{buf=""; f=1; next} f && /^```$/{if (index(buf, "superpowers systematic-debugging")) {printf "%s", buf; exit} f=0; next} f{buf=buf $0 "\n"}' "$DIAGNOSE" | sed "s/'<N>'/'7'/" > "$PF/block.sh"
for code in 0 3; do
  printf '#!/usr/bin/env bash\necho "claude plugin install" >&2\nexit %s\n' "$code" > "$PF/scripts/check-plugin-presence.sh"; chmod +x "$PF/scripts/check-plugin-presence.sh"
  OUT=$(CLAUDE_PLUGIN_ROOT="$PF" bash "$PF/block.sh" 2>/dev/null); RC=$?
  if [ "$code" = 0 ]; then assert_eq "idd-diagnose pre-flight: superpowers is there → goes on, silent" "0|" "$RC|$OUT"
  else assert_eq "idd-diagnose pre-flight: superpowers is missing → stops, and the last line says so" \
    "1|Diagnose stopped: superpowers — #7" "$RC|$(printf '%s\n' "$OUT" | tail -n 1 | grep -o '^Diagnose stopped: superpowers — #7')"; fi
done
rm -rf "$PF"

# No self-built staging skill is added (mechanical filesystem check).
assert_file_absent "no idd-brainstorm skill exists"  "$PLUGIN_ROOT/skills/idd-brainstorm"
assert_file_absent "no idd-write-plan skill exists"  "$PLUGIN_ROOT/skills/idd-write-plan"

# ── Task 4.2 — kept disciplines are excluded from delegation ──
# The planning discipline (idd-plan / Spectra) must NOT delegate to superpowers.
# Mechanical check: grep 'superpowers:' anywhere under idd-plan → zero hits.
# Fail-loud if the dir is missing (a vanished target must not read as "pass" —
# fixes the silent-pass-on-missing-dir flagged in verify round 1).
if [ ! -d "$PLAN_DIR" ]; then
  fail "idd-plan is superpowers-free (mechanical check)" "target dir missing: $PLAN_DIR (cannot verify — not a silent pass)"
elif grep -rqn "superpowers:" "$PLAN_DIR" 2>/dev/null; then
  fail "idd-plan is superpowers-free (mechanical check)" "found a superpowers: reference under $PLAN_DIR"
else
  pass "idd-plan is superpowers-free (mechanical check)"
fi
# Contract text explicitly distinguishes hand-off pointer from delegation.
assert_grep "README: contract states pointer ≠ delegation"  "pointer ≠ delegation" "$R"

# ── #443 — one line of the Implementation Plan answers "brainstorm before plan mode" ──
# spectra-scenario: superpowers-integration / A plan of a code issue goes to plan mode / the Brainstorm line of a plan
P="$(cat "$PLAN_DIR/SKILL.md" 2>/dev/null || echo "")"
S2="$(printf '%s\n' "$P" | sed -n '/^### Step 2: /,/^### Step 2.5: /p')"
S4="$(printf '%s\n' "$P" | sed -n '/^### Step 4: /,/^### Step 5: /p')"
assert_grep "idd-plan: a direction chosen in the Diagnosis"      'Brainstorm: 方向已在 Diagnosis 定案（<連結>）' "$S2"
assert_grep "idd-plan: no direction to choose"                   'Brainstorm: 不需要（<理由>）' "$S2"
assert_eq "idd-plan: the plan template carries the line, once" 1 \
  "$(printf '%s\n' "$S2" | sed -n '/^## Implementation Plan (Plan tier)/,/^```$/p' | grep -c '^Brainstorm: ')"
OPENROW="$(printf '%s\n' "$S2" | grep -F '方向未定：不貼 plan、不進 plan mode')"
assert_grep "idd-plan: an open direction stops and goes back to the Diagnosis" '→ idd-plan: Aborted: the direction is not decided' "$OPENROW"
assert_grep "… which asks in its own way"                        '/idd-diagnose' "$OPENROW"
assert_grep "idd-plan: without the line, no EnterPlanMode"       '沒有這一行就不呼叫 `EnterPlanMode`' "$S4"
assert_grep "… as Aborted, which ends a run of idd-all too"    '以 Aborted 結束' "$OPENROW"
assert_grep "README: the row of the written plan names the line" 'Implementation Plan 有一行 `Brainstorm:`' "$(printf '%s\n' "$R" | grep -F '| written plan |')"

# The address comes from the choice of scripts/latest-diagnosis.py, so the block runs here against a fake gh.
BT="$(mktemp -d)" || exit 1
trap 'rm -rf "$BT"' EXIT
mkdir "$BT/bin"
cat > "$BT/bin/gh" <<'GH'
#!/usr/bin/env bash
[ "$1" = api ] || exit 9
[ "$2" = user ] && { echo runner; exit 0; }
case "$2" in */collaborators/u2/permission) echo '{"permission":"write"}'; exit 0 ;; */collaborators/*) echo '{"permission":"read"}'; exit 0 ;; esac
[ -f "$FAKE_COMMENTS" ] || exit 1
jq -c "${@: -1}" "$FAKE_COMMENTS"
GH
chmod +x "$BT/bin/gh"
printf '%s\n' "$S2" | awk '/^```bash$/{b=1; t=""; next} b && /^```$/{if (t ~ /DIAG_URL=/) printf "%s", t; b=0; next} b{t=t $0 "\n"}' \
  | sed "s|'<N>'|'7'|; s|'<OWNER/REPO>'|'o/r'|" > "$BT/block.sh"
comment() { # number association body
  jq -n --arg n "$1" --arg a "$2" --arg b "$3" '{body: $b, author_association: $a, user: {login: "u\($n)"}, html_url: "https://github.com/o/r/issues/7#issuecomment-\($n)"}'
}
diag_url() { PATH="$BT/bin:$PATH" FAKE_COMMENTS="$1" CLAUDE_PLUGIN_ROOT="$(cd "$PLUGIN_ROOT" && pwd)" bash "$BT/block.sh" 2>&1; }
{ comment 1 OWNER '## Diagnosis'; comment 2 MEMBER $'## Diagnosis\n\n### Strategy\nhttps://example.invalid/#issuecomment-99'; comment 3 NONE $'## Diagnosis\n\nnot mine'; comment 4 OWNER '## Implementation Plan'; } | jq -s . > "$BT/four.json"
assert_eq "the address is that of the newest trusted Diagnosis" "→ Diagnosis: https://github.com/o/r/issues/7#issuecomment-2" "$(diag_url "$BT/four.json")"
{ comment 2 MEMBER '## Diagnosis'; comment 5 MEMBER $'## Diagnosis\n\nby a member who can only read'; } | jq -s . > "$BT/member.json"
assert_eq "… whose author can write (#1029)" "→ Diagnosis: https://github.com/o/r/issues/7#issuecomment-2" "$(diag_url "$BT/member.json")"
{ comment 3 NONE '## Diagnosis'; comment 4 OWNER 'x'; } | jq -s . > "$BT/none.json"
assert_eq "no trusted Diagnosis: it stops"   "✗ idd-plan: the address of the Diagnosis could not be read; stopping" "$(diag_url "$BT/none.json")"
assert_eq "GitHub cannot be read: it stops"  "✗ idd-plan: the address of the Diagnosis could not be read; stopping" "$(diag_url "$BT/absent.json")"

print_summary "superpowers-staging"
