#!/usr/bin/env bash
# Test: idd-all Phase 6 scans the ROOT issue for deferred records (#390).
#
# WHY THIS EXISTS
#
# Phase 6's "Action items" loop was `for sub_n in "$ROOT_N" "${SPAWNED_ISSUES[@]:-}"`.
# Nothing in idd-all assigns ROOT_N, so the first value was always empty, the
# loop's own `'') continue` skipped it, and the issue the run had actually
# processed was never scanned: its auto-deferred Clarity Surface rows, Layer V
# deferred records and choice defaults never reached "Action items (require
# human review)". Only spawned issues were scanned. The loop is prose the model
# runs, so no suite ran it.
#
# The loop is cut out of skills/idd-all/SKILL.md as written (from `ACTION_ITEMS=""`
# to the loop's `done`) and run here against a stub `gh`.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"
SKILL="$PLUGIN/skills/idd-all/SKILL.md"

TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

awk '
  !on && $0 == "ACTION_ITEMS=\"\"" { on = 1 }
  on { print }
  on && $0 == "done" { exit }
' "$SKILL" > "$TMP/loop.sh"
require "the Phase 6 loop was found" test -s "$TMP/loop.sh"
assert_eq "the block ends at the loop's done" "done" "$(tail -1 "$TMP/loop.sh")"
assert_output_grep "the block is the action-items loop" 'unattended-auto-Step-4\.6-deferred' "$TMP/loop.sh"
require "the block parses (bash)" bash -n "$TMP/loop.sh"

# ── stub gh: bodies and comments come from $FIX/<n>.body and $FIX/<n>.comments ──
FIX="$TMP/fix"; BIN="$TMP/bin"; mkdir -p "$FIX" "$BIN"
cat > "$BIN/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
case "$1 $2" in   # the body, read through REST (#416)
  "api repos/"*/issues/*/comments) ;;
  "api repos/"*/issues/*)
    n="${2##*/}"
    [ -f "$FIX/$n.body" ] && cat "$FIX/$n.body"
    exit 0 ;;
esac
if [ "$1" = "api" ]; then
  n=$(printf '%s' "$2" | sed -E 's#.*/issues/([0-9]+)/comments#\1#')
  # what `--paginate --jq '[… | .body]'` prints: one JSON array per page
  if [ -f "$FIX/$n.comments" ]; then jq -Rs '[.]' < "$FIX/$n.comments"; else echo '[]'; fi
  exit 0
fi
exit 1
STUB
chmod +x "$BIN/gh"

ROW='| 1 | scope | which module | deferred | unattended-auto-Step-4.6-deferred |'
body() { # n rows
  { printf '## Problem\n\ntext\n\n### Clarity Surface\n\n| # | Type | Question | Status | Reason |\n|---|---|---|---|---|\n'
    local i; for i in $(seq 1 "$2"); do printf '%s\n' "$ROW"; done
    printf '\n### Notes\n\nmore\n'; } > "$FIX/$1.body"
}
body 77 2                                   # root: two auto-deferred rows
printf '## Diagnosis\n\n#### Layer V Deferred Record\n- **Reason**: unattended-auto-Step-3.4-layerV-deferred\n\n#### Choice Default Record\n- **Reason**: unattended-auto-Step-4-choice-default\n' > "$FIX/77.comments"
body 91 1                                   # a spawned issue: one row
body 88 3                                   # another root, for the ROOT_N override
printf '## Problem\n\nnothing deferred here\n' > "$FIX/60.body"

# run(shell, setup) → prints ACTION_ITEMS; stderr goes to $TMP/err; gh calls to $GH_LOG
run() {
  local f=""; [ "$1" = zsh ] && f=-f   # zsh -f: without it zsh reads ~/.zshenv, which can put the real gh before the stub
  : > "$TMP/gh.log"
  { printf 'GITHUB_REPO=acme/tool\n%s\n' "$2"; cat "$TMP/loop.sh"; printf '\nprintf "%%s" "$ACTION_ITEMS"\n'; } > "$TMP/run.sh"
  PATH="$BIN:$PATH" FIX="$FIX" GH_LOG="$TMP/gh.log" env -u N -u ROOT_N -u SPAWNED_ISSUES "$1" $f "$TMP/run.sh" 2> "$TMP/err"
}
count() { printf '%s\n' "$1" | grep -c -- "$2" || true; }

SHELLS=(bash)
command -v zsh >/dev/null 2>&1 && SHELLS+=(zsh)

for sh in "${SHELLS[@]}"; do
  # 1. the reported case: a single-issue run — $N set, ROOT_N never assigned, no manifest
  OUT=$(run "$sh" 'N=77')
  assert_grep "$sh: the root's auto-deferred rows are an action item" \
    "- #77: 2 row(s) auto-deferred at /idd-clarify Step 4.8" "$OUT"
  assert_grep "$sh: the root's Layer V record is an action item" "- #77: 1 Layer V deferred record(s)" "$OUT"
  assert_grep "$sh: the root's choice default is an action item" "- #77: 1 choice default(s)" "$OUT"
  assert_eq "$sh: the root's body was read once" "1" "$(grep -c '^api repos/acme/tool/issues/77 ' "$TMP/gh.log" || true)"
  assert_eq "$sh: nothing on stderr" "" "$(cat "$TMP/err")"

  # 2. a root with nothing deferred gives no items (the report stays quiet)
  OUT=$(run "$sh" 'N=60')
  assert_eq "$sh: a clean root gives no action items" "" "$OUT"
  assert_eq "$sh: …but it WAS scanned" "1" "$(grep -c '^api repos/acme/tool/issues/60 ' "$TMP/gh.log" || true)"

  # 3. root plus manifest
  OUT=$(run "$sh" 'N=77; SPAWNED_ISSUES=("#91")')
  assert_grep "$sh: root and spawned — the root is listed" "- #77: 2 row(s)" "$OUT"
  assert_grep "$sh: root and spawned — the spawned issue is listed" "- #91: 1 row(s)" "$OUT"

  # 4. the root is on the manifest too: scanned once, listed once
  OUT=$(run "$sh" 'N=77; SPAWNED_ISSUES=("#91" "77" "#77")')
  assert_eq "$sh: a root that is also on the manifest is listed once" "1" "$(count "$OUT" '^- #77: 2 row(s)')"
  assert_eq "$sh: …and read once" "1" "$(grep -c '^api repos/acme/tool/issues/77 ' "$TMP/gh.log" || true)"
  assert_eq "$sh: …and the other manifest entry is still listed" "1" "$(count "$OUT" '^- #91: 1 row(s)')"

  # 5. a caller that does set ROOT_N is obeyed
  OUT=$(run "$sh" 'N=77; ROOT_N=88')
  assert_grep "$sh: ROOT_N, when set, is the root" "- #88: 3 row(s)" "$OUT"
  refute_grep "$sh: …and \$N is not scanned in its place" "#77" "$OUT"

  # 6. `#77` as the root value is normalised like a manifest entry
  OUT=$(run "$sh" 'N="#77"')
  assert_grep "$sh: a root written as #77 is scanned" "- #77: 2 row(s)" "$OUT"

  # 7. neither N nor ROOT_N: nothing scanned, nothing printed, no error (also under set -u)
  OUT=$(run "$sh" 'set -u')
  assert_eq "$sh: no root and no manifest — no items" "" "$OUT"
  assert_eq "$sh: no root and no manifest — no gh call" "" "$(cat "$TMP/gh.log")"
  assert_eq "$sh: no root and no manifest — nothing on stderr" "" "$(cat "$TMP/err")"

  # 8. a root that is not a number is refused out loud, before any gh call
  OUT=$(run "$sh" 'N="77; rm -rf x"')
  assert_eq "$sh: a non-numeric root gives no items" "" "$OUT"
  assert_eq "$sh: a non-numeric root makes no gh call" "" "$(cat "$TMP/gh.log")"
  assert_output_grep "$sh: a non-numeric root is reported" "skipping non-numeric sub-issue" "$TMP/err"
done

print_summary "phase6-action-items"
exit $?
