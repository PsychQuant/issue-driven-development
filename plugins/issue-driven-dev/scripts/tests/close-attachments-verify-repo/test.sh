#!/usr/bin/env bash
# test.sh — idd-close Step 1.4 passes the target repo to the attachment check
# (PsychQuant/issue-driven-development#550)
#
# Step 1.4 ran `process-attachments.sh verify $NUMBER` without `--repo`. In a
# clone with no IDD config the script cannot work out the target repo, prints
# "Cannot resolve target repo" and exits 2 before it reads the manifest. The
# step's exit-code list read exit 2 as "manifest corrupt — rebuild it", so a
# healthy manifest got rebuilt. The lines between `# >>> attachments-verify`
# and `# <<< attachments-verify` in skills/idd-close/SKILL.md are run here as
# written, in a folder that has no IDD config and is not a git repository.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-close/SKILL.md"

. "$HERE/../../lib/assert-helpers.sh"

W="$(mktemp -d)" || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT

awk '
  /^[[:space:]]*# <<< attachments-verify[[:space:]]*$/ { exit }
  inblk { print }
  /^[[:space:]]*# >>> attachments-verify[[:space:]]*$/ { inblk = 1 }
' "$SKILL" > "$W/verify.sh"
assert_true "block found between the attachments-verify markers" '[ -s "$W/verify.sh" ]'
assert_true "the block calls process-attachments.sh verify" \
  'grep -v "^[[:space:]]*#" "$W/verify.sh" | grep -q "process-attachments\.sh\"\{0,1\} verify"'
assert_true "the verify command carries --repo \"\$GITHUB_REPO\"" \
  'grep -v "^[[:space:]]*#" "$W/verify.sh" | grep -qF -- "--repo \"\$GITHUB_REPO\""'

# run_step <dir> → runs the SKILL's block in <dir>; stdout+stderr in $W/out, rc echoed
run_step() {
  ( cd "$1" && CLAUDE_PLUGIN_ROOT="$PLUGIN" NUMBER=2 GITHUB_REPO="octo/demo" \
      bash "$W/verify.sh" >"$W/out" 2>&1; echo $? )
}

# A folder with no IDD config, outside any git repository.
D="$W/plain-clone"
A="$D/.claude/.idd/attachments/issue-2"
mkdir -p "$A"

# 1. healthy manifest, every file on disk → exit 0, not exit 2
printf 'x' > "$A/shot.png"
printf '{"files":[{"url":"https://example.invalid/shot.png","filename":"shot.png"}]}\n' > "$A/_manifest.json"
rc=$(run_step "$D")
assert_eq "healthy manifest in a clone with no IDD config → exit 0" "0" "$rc"
assert_true "…and it reports every attachment present" 'grep -q "All attachments present for #2" "$W/out"'
assert_true "…and never says the repo could not be resolved" '! grep -q "Cannot resolve target repo" "$W/out"'

# 2. a listed file is gone → exit 1 (the step's own meaning for 1)
rm -f "$A/shot.png"
rc=$(run_step "$D")
assert_eq "a listed file is missing → exit 1" "1" "$rc"

# 3. corrupt manifest → exit 2 with the manifest message, not the repo message
printf 'NOT VALID JSON\n' > "$A/_manifest.json"
rc=$(run_step "$D")
assert_eq "corrupt manifest → exit 2" "2" "$rc"
assert_true "…with the manifest message" 'grep -q "Manifest is corrupt or malformed" "$W/out"'
assert_true "…and not the repo message" '! grep -q "Cannot resolve target repo" "$W/out"'

# 4. no manifest at all → the step is skipped, exit 0
E="$W/no-manifest"; mkdir -p "$E"
rc=$(run_step "$E")
assert_eq "no manifest → exit 0" "0" "$rc"

# 5. what the fix removes: the same call without --repo stops at exit 2 before
#    the manifest is read, although the manifest is healthy
printf 'x' > "$A/shot.png"
printf '{"files":[{"url":"https://example.invalid/shot.png","filename":"shot.png"}]}\n' > "$A/_manifest.json"
rc=$( cd "$D" && IDD_CALLER=idd-close bash "$PLUGIN/scripts/process-attachments.sh" verify 2 >"$W/out" 2>&1; echo $? )
if [ "$rc" = "2" ] && grep -q "Cannot resolve target repo" "$W/out"; then
  pass "without --repo the script exits 2 with the repo message (the case Step 1.4 hit)"
elif [ "$rc" = "0" ]; then
  # A later change may let the script find the repo another way; the step is
  # then right with or without the flag, and this check has nothing to show.
  pass "without --repo the script now resolves the repo by itself"
else
  fail "without --repo: unexpected exit $rc"
fi

# 6. Step 1.4's exit-code list tells the two exit-2 cases apart
STEP="$W/step14.md"
awk '
  /^### Step 1\.5/ { exit }
  instep { print }
  /^### Step 1\.4/ { instep = 1 }
' "$SKILL" > "$STEP"
assert_true "Step 1.4 section found" '[ -s "$STEP" ]'
assert_true "the list names the corrupt-manifest message" 'grep -q "Manifest is corrupt or malformed" "$STEP"'
assert_true "the list names the unresolved-repo message" 'grep -q "Cannot resolve target repo" "$STEP"'
assert_true "the two messages are on different lines" \
  '! grep "Manifest is corrupt or malformed" "$STEP" | grep -q "Cannot resolve target repo"'
# The messages quoted in the list are the ones the script prints.
assert_true "the script still prints the corrupt-manifest message" \
  'grep -q "Manifest is corrupt or malformed" "$PLUGIN/scripts/process-attachments.sh"'
assert_true "the script still prints the unresolved-repo message" \
  'grep -q "Cannot resolve target repo" "$PLUGIN/scripts/process-attachments.sh"'

print_summary
