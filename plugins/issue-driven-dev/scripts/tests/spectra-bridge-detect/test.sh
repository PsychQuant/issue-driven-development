#!/usr/bin/env bash
# test.sh — which signals turn the spectra bridge on (#502, #525)
# spec-example: spectra-bridge-detection / what turns the spectra bridge on
# spec-example: spectra-bridge-detection / where the bridge signals are listed
# spec-example: spectra-bridge-detection / the three sentences that list the bridge signals
# spec-example: spectra-bridge-detection / Step 7 applies only when the bridge is on
# spec-example: spectra-bridge-detection / what the rule and the skill say about conversation context
#
# idd-comment Step 0.7 decides whether the call came from a spectra-discuss session. It used to say yes
# whenever the repository had any open Spectra change (#126, #502). This suite takes the bash block out of
# SKILL.md and runs it, one signal at a time, in an empty directory with a stand-in `spectra` on PATH that
# reports open changes and writes down every call. It then reads the four places that list the signals, the
# heading of Step 7, and what the rule and the skill say about conversation context (#525). The three sentences that
# list the signals are pinned verbatim: a change to one fails the suite and goes to a person.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
PLUGIN="$HERE/../../.."
SKILL="$PLUGIN/skills/idd-comment/SKILL.md"
RULE="$PLUGIN/rules/spectra-bridge.md"
SPEC="$PLUGIN/../../openspec/specs/spectra-bridge-detection/spec.md"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT

# ── The block: the first bash fence under the "### Step 0.7" heading ──
awk '/^### Step 0\.7/{f=1; next} f && /^### Step /{exit} f && /^```bash$/{g=1; next} g && /^```$/{exit} g' "$SKILL" > "$W/block.sh"
assert_true "Step 0.7 的 bash 區塊抽得出來" '[ -s "$W/block.sh" ] && grep -q "^SPECTRA_BRIDGE_ACTIVE=0$" "$W/block.sh"'

# ── A stand-in spectra: prints what list.json holds, and writes every call to calls.log ──
mkdir -p "$W/bin"
cat > "$W/bin/spectra" <<EOF
#!/bin/sh
echo "spectra \$*" >> "$W/calls.log"
case "\$*" in "list --json") cat "$W/list.json" ;; esac
EOF
chmod +x "$W/bin/spectra"
EIGHT='{"changes":[{"name":"a"},{"name":"b"},{"name":"c"},{"name":"d"},{"name":"e"},{"name":"f"},{"name":"g"},{"name":"h"}]}'
NONE='{"changes":[]}'

# The stand-in must really be the `spectra` the block would reach, or "no call was written down" proves nothing.
: > "$W/calls.log"; printf '%s' "$EIGHT" > "$W/list.json"
GOT=$(PATH="$W/bin:$PATH" spectra list --json | jq '.changes | length')
assert_eq "假的 spectra 在 PATH 上，回報 8 個開著的 change" "8" "$GOT"
assert_eq "假的 spectra 會記下呼叫" "spectra list --json" "$(cat "$W/calls.log")"
: > "$W/calls.log"

# world <list.json content>  → a new empty working directory and that many open changes
world() { rm -rf "$W/cwd"; mkdir -p "$W/cwd"; printf '%s' "$1" > "$W/list.json"; }
# bridge_file <path under the working directory> <true|false>
bridge_file() { mkdir -p "$W/cwd/$(dirname "$1")"; printf '{"active_spectra_session": %s}' "$2" > "$W/cwd/$1"; }
# detect <--resume-spectra value> <--source value>  → SPECTRA_BRIDGE_ACTIVE after the block ran
detect() {
  ( cd "$W/cwd" && RESUME_SPECTRA="$1" SOURCE="$2" PATH="$W/bin:$PATH" \
      bash -c '. "$0" >/dev/null 2>&1; printf "%s" "${SPECTRA_BRIDGE_ACTIVE-unset}"' "$W/block.sh" )
}

# ── Example: what turns the spectra bridge on (one check per row) ──
world "$EIGHT"
assert_eq "只有 8 個開著的 change → 不啟動" "0" "$(detect "" "")"
world "$NONE"
assert_eq "什麼訊號都沒有 → 不啟動" "0" "$(detect "" "")"
world "$NONE"
assert_eq "只有 --resume-spectra → 啟動" "1" "$(detect "my topic" "")"
world "$NONE"
assert_eq "只有 --source 含 spectra-discuss（大小寫不拘）→ 啟動" "1" "$(detect "" "Spectra-Discuss session")"
world "$NONE"; bridge_file .claude/.idd/state/bridge.json true
assert_eq "只有新路徑的 bridge 檔（active_spectra_session: true）→ 啟動" "1" "$(detect "" "")"
world "$NONE"; bridge_file .claude/state/idd-bridge.json true
assert_eq "只有舊路徑的 bridge 檔（active_spectra_session: true）→ 啟動" "1" "$(detect "" "")"
world "$EIGHT"; bridge_file .claude/.idd/state/bridge.json false
assert_eq "bridge 檔的 active_spectra_session 是 false，另有 8 個開著的 change → 不啟動" "0" "$(detect "" "")"
world "$NONE"; bridge_file .claude/.idd/state/bridge.json false; bridge_file .claude/state/idd-bridge.json true
assert_eq "新路徑的檔是 false、舊路徑的檔是 true → 不啟動（兩個檔都在時只讀新路徑的）" "0" "$(detect "" "")"
assert_eq "八列都沒有呼叫 spectra" "" "$(cat "$W/calls.log")"

# ── Example: the three sentences that list the bridge signals, pinned verbatim ──
# The maintainer decided (2026-12-16) to pin these sentences instead of judging their wording: three rounds of
# review (#525 verify rounds 1 and 2, and a Codex review of the carried branch) each found a new wording that a
# text judgment read wrongly. A changed sentence fails here; a person reads it and, if it is right, updates the pin.
assert_file_exists "讀得到 capability 的規格" "$SPEC"
# pin <label> <file> <fixed string that finds the line> <expected line>
pin() {
  local got n
  got=$(grep -F -- "$3" "$2")
  n=$(printf '%s\n' "$got" | grep -c .)
  assert_eq "$1：只有一行" "1" "$n"
  if [ "$got" = "$4" ]; then pass "$1：與釘住的原文一字不差"
  else fail "$1：與釘住的原文不同 — 這一句改過了。請由人讀過改後的句子（它不得把開著的 Spectra change 列為訊號），確認無誤後再更新本檔的釘選原文" "got:  $got"; fi
}
PIN_TASK=$(cat <<'PIN_EOF'
TaskCreate(name="detect_spectra_context", description="Step 0.7: 偵測是否從 spectra-discuss 中斷進來（--resume-spectra flag / --source 含 spectra / .claude/.idd/state/bridge.json 的 active_spectra_session（legacy fallback: .claude/state/idd-bridge.json）；repo 裡有開著的 change 不算 — 詳見 rules/spectra-bridge.md")
PIN_EOF
)
PIN_CLAUDE=$(cat <<'PIN_EOF'
1. **Step 0.7 Detect** — `--resume-spectra="<topic>"` flag、`--source` 含 `spectra-discuss`、`.claude/.idd/state/bridge.json` 存在且 `active_spectra_session` 為 true — 任一觸發 `SPECTRA_BRIDGE_ACTIVE=1`（repo 裡有開著的 Spectra change 不算，#502）
PIN_EOF
)
PIN_README=$(cat <<'PIN_EOF'
- **Step 0.7 Detect** — `--resume-spectra="<topic>"` flag, `--source` contains `spectra-discuss`, or `.claude/.idd/state/bridge.json` exists with `active_spectra_session: true` (legacy fallback: `.claude/state/idd-bridge.json`) → `SPECTRA_BRIDGE_ACTIVE=1`. Open Spectra changes in the repository are not a signal (#502)
PIN_EOF
)
pin "idd-comment 的 detect_spectra_context task 描述" "$SKILL" 'name="detect_spectra_context"' "$PIN_TASK"
pin "CLAUDE.md 的 Step 0.7 Detect 那一句" "$PLUGIN/CLAUDE.md" 'Step 0.7 Detect' "$PIN_CLAUDE"
pin "README.md 的 Step 0.7 Detect 那一句" "$PLUGIN/README.md" 'Step 0.7 Detect' "$PIN_README"

# ── Example: where the bridge signals are listed ──
# A table row may not mention open changes at all (English words in any letter case).
MENTION="(^|[^a-z])changes?([^a-z]|\$)|變更|提案|spectra list|in-flight"
RULE_ROWS=$(awk '/^## Detection/{f=1; next} f && /^## /{exit} f && /^\|/' "$RULE")
assert_true "規則的偵測表抽得出來" '[ "$(printf "%s\n" "$RULE_ROWS" | grep -c .)" -ge 4 ]'
refute_grep_re "規則的偵測表沒有任何一列提到 Spectra change" "$MENTION" "$(printf '%s' "$RULE_ROWS" | tr 'A-Z' 'a-z')"
assert_grep "規則的偵測表寫的是 bridge 檔的 active_spectra_session" 'active_spectra_session' "$RULE_ROWS"
for doc in CLAUDE.md README.md; do
  assert_grep "$doc 那一句寫的是 bridge 檔的 active_spectra_session" 'active_spectra_session' "$(grep -F 'Step 0.7 Detect' "$PLUGIN/$doc")"
done

# ── Example: Step 7 applies only when the bridge is on ──
STEP7=$(grep -E '^### Step 7' "$SKILL")
assert_eq "idd-comment 只有一個 Step 7 的標題" "1" "$(printf '%s\n' "$STEP7" | grep -c .)"
assert_grep "Step 7 的標題寫的是「僅當 SPECTRA_BRIDGE_ACTIVE=1」" '僅當 SPECTRA_BRIDGE_ACTIVE=1' "$STEP7"

# ── Example: what the rule and the skill say about conversation context (one group of checks per row) ──
# Row 1: the signal rows of the detection table.
SIGNAL_ROWS=$(printf '%s\n' "$RULE_ROWS" | sed '1,2d')   # without the header row and the |---| row
assert_eq "規則的偵測表剛好三列訊號" "3" "$(printf '%s\n' "$SIGNAL_ROWS" | grep -c .)"
assert_grep "三列訊號之一是 --resume-spectra 旗標" '--resume-spectra' "$SIGNAL_ROWS"
assert_grep "三列訊號之一是 --source 引數" '--source' "$SIGNAL_ROWS"
assert_grep "三列訊號之一是 bridge 檔" 'bridge.json' "$SIGNAL_ROWS"
# Row 2: no row mentions conversation context, in English or as 對話脈絡.
refute_grep_re "偵測表沒有任何一列提到對話脈絡（中英文）" '[Cc]onversation context|[Ii]mplicit|對話脈絡' "$RULE_ROWS"
# Row 3: below the table. RULE_BELOW holds the lines of the Detection section after its last table row.
RULE_BELOW=$(awk '/^## Detection/{f=1; next} f && /^## /{exit} f && /^\|/{buf=""; t=1; next} f && t {buf = buf $0 "\n"} END {printf "%s", buf}' "$RULE")
RULE_NOTE=$(printf '%s\n' "$RULE_BELOW" | grep -E -- '[Cc]onversation context is not a signal')
assert_eq "規則的偵測表下方有一行寫明對話脈絡不是訊號" "1" "$(printf '%s\n' "$RULE_NOTE" | grep -c .)"
assert_grep "那一行寫明從 spectra-discuss 中途呼叫要帶 --resume-spectra" '--resume-spectra' "$RULE_NOTE"
assert_grep "那一行說的是 spectra-discuss 的討論中途" 'spectra-discuss' "$RULE_NOTE"
assert_grep "那一行寫明旗標由使用者帶" 'The user gives' "$RULE_NOTE"
assert_grep "那一行寫明模型不從對話自己補上旗標" 'does not add it from the conversation' "$RULE_NOTE"
# Row 4: below the block of Step 0.7 in the skill.
STEP07_BELOW=$(awk '/^### Step 0\.7/{f=1; next} f && /^### Step /{exit} f && /^```$/{t=1; next} f && t' "$SKILL")
SKILL_NOTE=$(printf '%s\n' "$STEP07_BELOW" | grep -F -- '對話脈絡')
assert_eq "idd-comment Step 0.7 的區塊下方有一行提到對話脈絡" "1" "$(printf '%s\n' "$SKILL_NOTE" | grep -c .)"
assert_grep_re "那一行寫的是對話脈絡不是訊號" '對話脈絡.*不是訊號' "$SKILL_NOTE"
assert_grep "那一行寫明要帶 --resume-spectra" '--resume-spectra' "$SKILL_NOTE"
assert_grep "那一行寫明旗標由使用者帶" '由使用者帶' "$SKILL_NOTE"
assert_grep "那一行寫明模型不從對話自己補上旗標" '不從對話自己補上' "$SKILL_NOTE"
# Row 5: the skill's rule that a spectra context must not be ignored silently.
IRON=$(grep -F -- 'Spectra context 不可靜默忽略' "$SKILL")
assert_eq "idd-comment 只有一條「Spectra context 不可靜默忽略」" "1" "$(printf '%s\n' "$IRON" | grep -c .)"
assert_grep "那一條以 SPECTRA_BRIDGE_ACTIVE=1 為準" 'SPECTRA_BRIDGE_ACTIVE=1' "$IRON"
assert_grep "那一條寫明不從對話推斷" '不從對話推斷' "$IRON"
assert_grep "那一條寫明主題是空的時的例外" '主題是空的' "$IRON"
assert_grep "那一條寫明主題是空的時不印 resume prompt" '不印 resume prompt' "$IRON"

print_summary "spectra-bridge-detect"
