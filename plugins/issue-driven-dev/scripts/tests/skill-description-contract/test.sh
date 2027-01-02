#!/usr/bin/env bash
# test.sh — drift-guard for the skill frontmatter description contract (#276).
#
# ROOT CAUSE THIS GUARDS: a skill's frontmatter `description` is the ONLY surface
# an AI reads when deciding which skill to invoke. Everything else — SKILL.md body,
# docs/workflows.md path catalog, README — is either loaded too late (after the
# skill was already chosen) or never auto-loaded at all. In #276 an AI advised a
# user to skip `/idd-diagnose` and run `/idd-plan` directly; that inference was
# CORRECT on the information visible to it, because idd-plan's description named
# no precondition. The routing error was structural, not incidental.
#
# Contract, per skill under plugins/issue-driven-dev/skills/:
#   A1  frontmatter exists and carries a non-empty `description`
#   A2  the description states WHEN to reach for the skill      (`Use when`)
#   A3  the description states WHAT FAILURE it prevents         (`防止的失敗`)
#   A4  skills in DIAGNOSIS_DEPENDENT name the diagnosis precondition (`diagnos`)
#   E1-E7  five skills are typed by a person, the others are hidden from the `/` menu, and no text
#          sends a person to `/idd-update` (#457)
#
# The guard asserts PRESENCE of these signals at a predictable position, NOT their
# quality — someone can still satisfy A2 with "Use when: 需要時". Prose quality stays
# human judgment at review. Same self-declared stance as scripts/tests/docs-catalog-sync
# ("asserts MENTION, not quality"): a mechanical guard buys consistency of surface,
# never depth of content.
#
# WHY A4 IS AN EXPLICIT ALLOWLIST AND NOT DERIVED: the obvious derivation —
# "any skill whose body tells the user to run /idd-diagnose first" — was tried and
# rejected. `grep -l '先跑 `/idd-diagnose'` also matches skills/idd-close/SKILL.md,
# where the string sits in a meeting-deliverable fallback ("neither deliverable
# present → send them back to diagnose"), NOT as idd-close's own precondition
# (close is gated on verify). A derived rule would force idd-close to advertise a
# precondition it does not have. The IDD lifecycle graph is small and stable, so
# an explicit list costs less to maintain than a misfiring inference costs to debug.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$HERE/../../.."
SKILLS_DIR="$PLUGIN_ROOT/skills"

HELPERS="$HERE/../../lib/assert-helpers.sh"
[ -f "$HELPERS" ] || { echo "✗ missing $HELPERS — cannot run suite" >&2; exit 1; }
. "$HELPERS"

# Skills whose description MUST name the diagnosis precondition. See header for
# why this is enumerated rather than inferred.
DIAGNOSIS_DEPENDENT=(idd-plan idd-implement)

# Emit the `description` field's full value (block scalar or single line):
# everything from the `description:` line until the next top-level frontmatter key.
extract_description() { # file
  awk '
    /^---[[:space:]]*$/ { fence++; if (fence >= 2) exit; next }
    fence != 1          { next }
    /^description:/     { indesc = 1; print; next }
    indesc && /^[A-Za-z_][A-Za-z0-9_-]*:/ { indesc = 0 }
    indesc              { print }
  ' "$1"
}

in_allowlist() { # name
  local n="$1" s
  for s in "${DIAGNOSIS_DEPENDENT[@]}"; do [ "$s" = "$n" ] && return 0; done
  return 1
}

assert_file_exists "skills/ directory exists" "$SKILLS_DIR"

for d in "$SKILLS_DIR"/*/; do
  n=$(basename "$d")
  f="$d/SKILL.md"

  if [ ! -f "$f" ]; then
    fail "A1 $n: SKILL.md exists" "no SKILL.md under skills/$n/"
    continue
  fi

  desc=$(extract_description "$f")

  # A1 — the field itself.
  if printf '%s\n' "$desc" | grep -qE '^description:[[:space:]]*\S'; then
    pass "A1 $n: frontmatter has a description"
  else
    fail "A1 $n: frontmatter has a description" \
         "skills/$n/SKILL.md has no non-empty 'description:' in its YAML frontmatter"
  fi

  # A2 — when to reach for it.
  assert_grep "A2 $n: description says 'Use when'" "Use when" "$desc"

  # A3 — what failure it prevents.
  assert_grep "A3 $n: description says '防止的失敗'" "防止的失敗" "$desc"

  # A4 — diagnosis precondition, allowlisted skills only.
  if in_allowlist "$n"; then
    assert_grep_re "A4 $n: description names the diagnosis precondition" "diagnos" "$desc"
  fi
done

# Placebo guard on the allowlist itself: a renamed or deleted skill must not let
# A4 silently stop asserting anything (the #119 placebo-gate failure class).
for s in "${DIAGNOSIS_DEPENDENT[@]}"; do
  assert_file_exists "A4 allowlist entry resolves to a real skill: $s" "$SKILLS_DIR/$s/SKILL.md"
done

# ── #457: which skills a person types ────────────────────────────────────────
# A person's working memory is scarce: five commands are in the `/` menu, every other skill carries
# `user-invocable: false`, which hides it and lets Claude and other skills call it. `disable-model-invocation`
# would stop Claude as well, so no skill has it. The list is closed, and a new skill without the line fails here.
ENTRY_POINTS=(idd-issue idd-all idd-list idd-close idd-release)
DOCS="$PLUGIN_ROOT/../../docs/commands.md"
ROUTING="$PLUGIN_ROOT/references/usecase-routing.md"

# The value of one top-level frontmatter key; one line for each time the key is there.
frontmatter_value() { # file, key
  awk -v key="$2" '
    /^---[[:space:]]*$/ { fence++; if (fence >= 2) exit; next }
    fence == 1 && index($0, key ":") == 1 { v = substr($0, length(key) + 2); gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); print v }
  ' "$1"
}
is_entry_point() { # name
  local s
  for s in "${ENTRY_POINTS[@]}"; do [ "$s" = "$1" ] && return 0; done
  return 1
}

# spectra-scenario: skill-entry-points / A person opens the slash menu / the frontmatter of each skill
for s in "${ENTRY_POINTS[@]}"; do
  assert_file_exists "E1 entry point resolves to a real skill: $s" "$SKILLS_DIR/$s/SKILL.md"
done
for f in "$SKILLS_DIR"/*/SKILL.md; do
  n=$(basename "$(dirname "$f")")
  if is_entry_point "$n"; then
    assert_eq "E2 $n: a person can type it" "" "$(frontmatter_value "$f" user-invocable)"
  else
    assert_eq "E2 $n: hidden from the menu" "false" "$(frontmatter_value "$f" user-invocable)"
  fi
  assert_eq "E3 $n: Claude can still call it" "" "$(frontmatter_value "$f" disable-model-invocation)"
done

# The documents that explain the commands name the same five, and no sixth.
for f in "$PLUGIN_ROOT/README.md" "$PLUGIN_ROOT/CLAUDE.md" "$ROUTING" "$DOCS"; do
  LINE=$(grep -E '^(You type five commands|[*][*]人只打五個命令|> [*][*]哪些由人打|> [*][*]Five commands are for typing)' "$f")
  NAMED=$(printf '%s\n' "$LINE" | grep -oE '[`]/idd-[a-z-]+[`]' | sort -u | tr -d '`/' | tr '\n' ' ')
  assert_eq "E4 $(basename "$f"): names the five entry points and no other" "idd-all idd-close idd-issue idd-list idd-release " "$NAMED"
done
QUICK=$(awk '/^## Quick Start/{on=1; next} on && /^## /{exit} on' "$PLUGIN_ROOT/README.md" | grep -oE '^/idd-[a-z-]+' | sort -u | tr -d '/' | tr '\n' ' ')
assert_eq "E5 README Quick Start: every command a person is told to type is an entry point" "idd-all idd-close idd-issue idd-list idd-release " "$QUICK"

# spectra-scenario: skill-entry-points / The status of an issue has to be synchronised / the places that told a person to run it
U="$SKILLS_DIR/idd-update/SKILL.md"; L="$SKILLS_DIR/idd-list/SKILL.md"; C="$SKILLS_DIR/idd-close/SKILL.md"; A="$SKILLS_DIR/idd-all/SKILL.md"
refute_grep "E6 idd-update: its description does not offer it to a person" '手動' "$(extract_description "$U")"
refute_output_grep "E6 idd-update: no section on typing the command" '/issue-driven-dev:idd-update' "$U"
assert_output_grep "E6 idd-update: a call of its own is Claude's" 'Skill(skill="issue-driven-dev:idd-update", args="#42")' "$U"
REOPEN=$(awk '/^## Reopen/{on=1; next} on && /^## /{exit} on' "$C")
refute_grep "E6 idd-close: the reopen path has no /idd-update line" '/idd-update #' "$REOPEN"
assert_grep "E6 idd-close: … because idd-comment synchronises" '`idd-comment` 的 Step 6 自己會跑 `idd-update`' "$REOPEN"
refute_output_grep "E6 idd-close: a legacy issue is not sent to idd-update first" '建議使用者考慮先跑 `idd-update`' "$C"
refute_output_grep "E6 idd-all: the meeting action item does not ask for /idd-update" 'run /idd-update' "$A"
assert_output_grep "E6 idd-all: it synchronises before the action items" 'Action items 區塊之前,先跑一次 `Skill(skill="issue-driven-dev:idd-update"' "$A"
for n in idd-diagnose idd-comment; do
  refute_output_grep "E6 $n: no manual equivalent" '手動執行 `/idd-update' "$SKILLS_DIR/$n/SKILL.md"
done
# a text that a skill prints for a person holds no command line that calls idd-update (the Spectra hand-off of idd-diagnose did)
assert_eq "E6 no skill or reference prints /idd-update for a person to run" "" \
  "$(grep -rnE '^[> ]*/idd-update #' "$SKILLS_DIR" "$PLUGIN_ROOT/references" | cut -c1-160)"
refute_output_grep "E6 idd-list: no line sends a person to idd-update" '先跑 `/idd-update' "$L"
MEETING=$(grep -F '| `TYPE=meeting` · `VEXIT=0` |' "$SKILLS_DIR/idd-plan/SKILL.md")
assert_grep "E6 idd-plan: a meeting is synchronised before a plan is written" '先同步再決定' "$MEETING"
assert_grep "E6 idd-plan: … and a plan that is there is not written twice" '停下，不寫第二份' "$MEETING"
# docs/commands.md may explain what idd-update does; it does not send a person to it (its own section documents the skill)
SENDS=$(awk '/^### `\/idd-update`/ { off = 1; next } /^### / { off = 0 } !off' "$DOCS" | grep -nE "(through|run|with|先跑) \`/idd-update" | cut -c1-120)
assert_eq "E6 docs/commands.md: no line sends a person to /idd-update" "" "$SENDS"
assert_eq "E6 docs/commands.md: every text on a blocked issue says that Claude clears it" 3 "$(grep -c 'Claude clears `### Blocking` through `idd-update`' "$DOCS")"
for n in 17 31; do
  ROW=$(grep -E "^\| \*\*$n\*\* \|" "$ROUTING")
  assert_eq "E6 usecase-routing row $n is there, once" 1 "$(printf '%s\n' "$ROW" | grep -c .)"
  refute_grep "E6 usecase-routing row $n: no /idd-update to type" '`/idd-update' "$ROW"
  assert_grep "E6 usecase-routing row $n: Claude does it" '由 Claude' "$ROW"
done

# spectra-scenario: actionability-gate / An issue without a phase gets no command / what the row of an undiagnosed issue shows
NOPHASE=$(grep -F '`(no phase)`' "$L")
refute_grep "E7 idd-list: no line on (no phase) suggests idd-update" '建議手動' "$NOPHASE"
refute_grep "E7 idd-list: … nor running it first" '先跑 `idd-update`' "$NOPHASE"
ROW=$(grep -F '| `(no phase)` |' "$L")
assert_eq "E7 idd-list: the matrix has one row for (no phase)" 1 "$(printf '%s\n' "$ROW" | grep -c .)"
refute_grep_re "E7 idd-list: … and it gives no command" '/idd-|gh ' "$ROW"
ROW=$(grep -F '| `undiagnosed` |' "$L")
assert_grep "E7 idd-list: the undiagnosed row says the same" 'phase 是 `(no phase)` 的只列出、不給命令' "$ROW"
assert_grep "E7 idd-list: … and that the body is not changed" '也不改 issue 正文' "$NOPHASE"

print_summary "skill-description-contract"
