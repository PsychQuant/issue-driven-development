#!/usr/bin/env bash
# test.sh — a spectra bridge that is on with no topic writes no bookmark and prints no resume prompt (#524)
#
# idd-comment Step 0.7 turns the bridge on from three signals, and only `--resume-spectra` carried a topic.
# With one of the other two, Step 7 wrote a bookmark whose `spectra_topic` was empty and printed
# "/spectra-discuss 接續  的討論", a prompt with nothing to resume. This suite takes three bash blocks out of
# SKILL.md and runs them in an empty directory, one signal at a time:
#   the first bash fence under "### Step 0.7"       → SPECTRA_BRIDGE_ACTIVE, SPECTRA_TOPIC
#   the block between the spectra-topic-gate marks  → SPECTRA_RESUME, and one hint line when there is no topic
#   the block between the spectra-bookmark marks    → writes .claude/.idd/state/bridge.json
# It then reads the "Skill responsibilities" table of rules/spectra-bridge.md.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
PLUGIN="$HERE/../../.."
SKILL="$PLUGIN/skills/idd-comment/SKILL.md"
RULE="$PLUGIN/rules/spectra-bridge.md"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
command -v jq >/dev/null 2>&1 || { echo "FATAL: spectra-bridge-topic suite: jq is needed" >&2; exit 1; }

awk '/^### Step 0\.7/{f=1; next} f && /^### Step /{exit} f && /^```bash$/{g=1; next} g && /^```$/{exit} g' "$SKILL" > "$W/detect.sh"
awk '/^# >>> spectra-topic-gate$/{f=1; next} /^# <<< spectra-topic-gate$/{f=0} f' "$SKILL" > "$W/gate.sh"
awk '/^# >>> spectra-bookmark$/{f=1; next} /^# <<< spectra-bookmark$/{f=0} f' "$SKILL" > "$W/bookmark.sh"
assert_true "the Step 0.7 block is found" '[ -s "$W/detect.sh" ] && grep -q "^SPECTRA_BRIDGE_ACTIVE=0$" "$W/detect.sh"'
assert_true "the topic gate block is found" '[ -s "$W/gate.sh" ] && grep -q "^SPECTRA_RESUME=0$" "$W/gate.sh"'
assert_true "the bookmark block is found" '[ -s "$W/bookmark.sh" ] && grep -q "spectra_topic" "$W/bookmark.sh"'
assert_eq "SKILL.md has one topic gate" "1" "$(grep -c '^# >>> spectra-topic-gate$' "$SKILL")"
assert_eq "SKILL.md has one bookmark block" "1" "$(grep -c '^# >>> spectra-bookmark$' "$SKILL")"

BOOKMARK=".claude/.idd/state/bridge.json"
# world → a new empty working directory
world() { rm -rf "$W/cwd"; mkdir -p "$W/cwd"; }
# bridge_file <path under the working directory> <json>
bridge_file() { mkdir -p "$W/cwd/$(dirname "$1")"; printf '%s' "$2" > "$W/cwd/$1"; }
# run <--resume-spectra value> <--source value> → runs the three blocks in order, as Step 0.7 and Step 7 do.
# Leaves: $W/out (what was printed), $W/vars (ACTIVE|RESUME|TOPIC), and the bookmark file if one was written.
run() {
  ( cd "$W/cwd" && RESUME_SPECTRA="$1" SOURCE="$2" NUMBER=7 GITHUB_REPO=o/r COMMENT_URL=https://example.invalid/c \
      OPEN_QUESTIONS_JSON='[]' bash -c '
        . "$1" >/dev/null 2>&1
        . "$2"
        . "$3"
        printf "%s|%s|%s" "${SPECTRA_BRIDGE_ACTIVE-unset}" "${SPECTRA_RESUME-unset}" "${SPECTRA_TOPIC-unset}" > "$4"
      ' _ "$W/detect.sh" "$W/gate.sh" "$W/bookmark.sh" "$W/vars" ) > "$W/out" 2>&1
}
vars() { cat "$W/vars"; }
HINT='no bookmark written, no resume prompt printed'
no_resume() { # name — bridge on, nothing to resume: no bookmark, one hint line that names the flag
  assert_eq "$1: bridge on, resume off, topic empty" "1|0|" "$(vars)"
  assert_true "$1: no bookmark is written" '[ ! -e "$W/cwd/$BOOKMARK" ]'
  assert_output_grep "$1: the hint says nothing was written or printed" "$HINT" "$W/out"
  assert_output_grep "$1: the hint names the flag to run again with" '--resume-spectra="' "$W/out"
  assert_eq "$1: the hint is one line" "1" "$(grep -c . "$W/out")"
}

# ── The three signals, each alone ──
world; run "my topic" ""
assert_eq "--resume-spectra alone: bridge on, resume on, the topic kept word for word" "1|1|my topic" "$(vars)"
assert_eq "--resume-spectra alone: the bookmark holds the topic" "my topic" "$(jq -r .spectra_topic "$W/cwd/$BOOKMARK")"
assert_eq "--resume-spectra alone: nothing is printed by the gate" "0" "$(grep -c . "$W/out")"

world; run "" "Spectra-Discuss session"
no_resume "--source alone"

world; bridge_file "$BOOKMARK" '{"active_spectra_session": true}'
cp "$W/cwd/$BOOKMARK" "$W/before.json"; run "" ""
assert_eq "bridge file without a topic: bridge on, resume off, topic empty" "1|0|" "$(vars)"
assert_eq "bridge file without a topic: the file is left as it was" "$(cat "$W/before.json")" "$(cat "$W/cwd/$BOOKMARK")"
assert_output_grep "bridge file without a topic: the hint is printed" "$HINT" "$W/out"

world; bridge_file "$BOOKMARK" '{"active_spectra_session": true, "topic": "cloud data layer: CloudKit or Supabase"}'; run "" ""
assert_eq "bridge file with a topic: the topic is read from the file" "1|1|cloud data layer: CloudKit or Supabase" "$(vars)"
assert_eq "bridge file with a topic: the bookmark holds it" "cloud data layer: CloudKit or Supabase" "$(jq -r .spectra_topic "$W/cwd/$BOOKMARK")"

world; bridge_file .claude/state/idd-bridge.json '{"active_spectra_session": true, "topic": "legacy topic"}'; run "" ""
assert_eq "legacy bridge file with a topic: the topic is read from it" "1|1|legacy topic" "$(vars)"

# ── Edges ──
world; bridge_file "$BOOKMARK" '{"active_spectra_session": true, "topic": "from the file"}'; run "from the flag" ""
assert_eq "flag and file both give a topic: the flag wins" "1|1|from the flag" "$(vars)"

world; bridge_file "$BOOKMARK" '{"active_spectra_session": false, "topic": "stale"}'; run "" ""
assert_eq "bridge file that is not active: bridge off, its topic is not read" "0|0|" "$(vars)"
assert_eq "bridge off: nothing is printed" "0" "$(grep -c . "$W/out")"

world; bridge_file "$BOOKMARK" '{"active_spectra_session": true, "topic": 42}'
cp "$W/cwd/$BOOKMARK" "$W/before.json"; run "" ""
assert_eq "bridge file whose topic is not text: treated as no topic" "1|0|" "$(vars)"
assert_eq "bridge file whose topic is not text: the file is left as it was" "$(cat "$W/before.json")" "$(cat "$W/cwd/$BOOKMARK")"

world; bridge_file "$BOOKMARK" '{"active_spectra_session": true, "topic": "   "}'; run "" ""
assert_eq "bridge file whose topic is only spaces: resume off" "0" "$(vars | cut -d'|' -f2)"
assert_output_grep "a topic of only spaces: the hint is printed" "$HINT" "$W/out"

world; run "" ""
assert_eq "no signal: bridge off, resume off" "0|0|" "$(vars)"
assert_true "no signal: no bookmark is written" '[ ! -e "$W/cwd/$BOOKMARK" ]'
assert_eq "no signal: nothing is printed" "0" "$(grep -c . "$W/out")"

# ── SKILL.md says the same to the model that prints the resume prompt ──
STEP7=$(awk '/^### Step 7: /{f=1; next} f && /^## /{exit} f' "$SKILL")
assert_grep "Step 7.1 is only for SPECTRA_RESUME=1" '#### 7.1 寫 bookmark 檔（僅當 SPECTRA_RESUME=1）' "$STEP7"
assert_grep "Step 7.2 is only for SPECTRA_RESUME=1" '#### 7.2 輸出 Resume Prompt 區塊（僅當 SPECTRA_RESUME=1）' "$STEP7"

# ── rules/spectra-bridge.md: the table says which skills implement the bridge ──
ROWS=$(awk '/^## Skill responsibilities/{f=1; next} f && /^## /{exit} f && /^\|/' "$RULE")
assert_true "the responsibilities table is found" '[ "$(printf "%s\n" "$ROWS" | grep -c .)" -ge 5 ]'
assert_grep "idd-comment is listed as implemented" '| `idd-comment` | Implemented |' "$ROWS"
assert_grep "idd-issue is listed as not implemented yet" '| `idd-issue` | Not implemented yet |' "$ROWS"
assert_grep "idd-edit is listed as not implemented yet" '| `idd-edit` | Not implemented yet |' "$ROWS"
# The table follows the skills: when one of them gains a detection step, its row has to change with it.
for s in idd-issue idd-edit; do
  refute_output_grep "$s has no bridge detection today, as the table says" 'SPECTRA_BRIDGE_ACTIVE' "$PLUGIN/skills/$s/SKILL.md"
done
assert_output_grep "idd-comment has the bridge detection, as the table says" 'SPECTRA_BRIDGE_ACTIVE=1' "$SKILL"
assert_output_grep "the rule says an empty topic writes and prints nothing" 'SHALL NOT write a bookmark and SHALL NOT emit the resume prompt' "$RULE"

print_summary "spectra-bridge-topic (#524)"
