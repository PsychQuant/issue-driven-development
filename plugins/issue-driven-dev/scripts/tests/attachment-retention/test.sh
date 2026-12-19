#!/usr/bin/env bash
# test.sh — the files an external source brings along are kept, by idd-issue and by idd-comment (#415).
#
# Two gaps, both in skill text:
#   1. idd-issue Step 1 named a Telegram download tool that does not exist (`download_file`) and said the
#      MCP server cannot download, so the agent always went to the manual fallback. The tool is
#      `download_message_media`.
#   2. idd-comment had no attachment step at all: a note about a message with a PDF said "the file is only
#      in Telegram" and nothing asked for more.
#
# This is a drift guard over the text (the files are read from disk, never passed as one argument). The
# mechanical half — what is uploaded and what is only listed — is scripts/attach-upload.py, tested in
# tests/attach-upload/.
#
# spec-example: issue-attachments / files of an external source by skill and repository
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
REPO="$(cd "$PLUGIN/../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"

ISSUE="$PLUGIN/skills/idd-issue/SKILL.md"
COMMENT="$PLUGIN/skills/idd-comment/SKILL.md"
RULE="$PLUGIN/rules/process-attachments.md"
README="$PLUGIN/README.md"
DOCS="$REPO/docs/commands.md"
TOOL="mcp__plugin_che-telegram-mcp_telegram-all__download_message_media"

has()  { grep -qF -- "$2" "$1"; }          # file needle
lacks() { ! grep -qF -- "$2" "$1"; }
section() { # file, heading line (fixed) -> that section up to the next heading of the same or a higher level
  # A `#` line inside a fenced block is a comment of that block, not a heading.
  awk -v h="$2" '
    function lvl(s) { match(s, /^#+/); return RLENGTH }
    /^```/ { fence = !fence }
    !fence && $0 == h { on = 1; n = lvl($0); print; next }
    on && !fence && /^#+ / && lvl($0) <= n { exit }
    on { print }' "$1"
}

echo "── idd-issue Step 1: the Telegram adapter downloads ──"
require "i1 the adapter table names download_message_media with its full prefix" has "$ISSUE" "$TOOL"
require "i2 the guessed tool name is gone" lacks "$ISSUE" 'download_file'
require "i3 the closed upstream issue is no longer cited" lacks "$ISSUE" 'che-msg#17'
require "i4 the skill no longer says the MCP server cannot download" lacks "$ISSUE" 'MCP 目前不支援自動下載'
require "i4b ...in either wording" lacks "$ISSUE" 'MCP 不支援下載'
TG="$(section "$ISSUE" '#### Telegram source 專屬流程（最常見且最容易漏的）')"
assert_grep "i5 the Telegram flow downloads first" "download_message_media" "$TG"
assert_grep "i6 ...and falls back only when the call fails" "呼叫失敗" "$TG"
assert_grep "i7 the fallback prompt carries the reason of the failure" 'FAIL_REASON' "$TG"
assert_grep "i8 the flow points at the shared rule" "rules/process-attachments.md" "$TG"
refute_grep "i9 the download does not go into a fixed /tmp directory of the working tree's name" "MCP 下載**到本機暫存（如 \`/tmp/idd-issue-attachments/\`）" "$TG"

echo "── the shared rule (single source) ──"
EXT="$(section "$RULE" '## 外部來源帶來的檔案（idd-issue、idd-comment 共用）')"
assert_true "r1 the rule has the section" '[ -n "$EXT" ]'
assert_grep "r2 it names the tool" "$TOOL" "$EXT"
assert_grep "r3 ...its three parameters" "chat_id" "$EXT"
assert_grep "r3b" "message_id" "$EXT"
assert_grep "r3c" "output_dir" "$EXT"
assert_grep "r4 a deferred tool is loaded before it is called missing" "ToolSearch" "$EXT"
assert_grep "r5 the download goes to a session temporary directory" "mktemp -d" "$EXT"
assert_grep "r6 idd-comment does not upload to a public repository by default" "公開 repo，未上傳" "$EXT"
assert_grep "r7 ...through the script and its policy flag" "--public-policy skip" "$EXT"
assert_grep "r8 ...and uploads when the user says so" "--public-policy upload" "$EXT"
assert_grep "r9 the asset name is ASCII (#286)" "#286" "$EXT"
assert_grep "r10 what cannot be kept is said with its reason" "只在" "$EXT"
assert_grep "r11 every idd-comment type is covered" "question" "$EXT"
assert_grep "r11b" "reply" "$EXT"
SCOPE="$(grep -F '| `idd-comment`' "$RULE")"
assert_grep "r12 the scope table sends idd-comment to the section for files of an external source" "外部來源帶來的檔案" "$SCOPE"

echo "── idd-comment ──"
STEP0="$(section "$COMMENT" '### Step 0: Bootstrap Stage Task List（強制)')"
assert_grep "c1 Step 0 has a task for the attachments" 'TaskCreate(name="retain_attachments"' "$STEP0"
BUILD_LINE="$(printf '%s\n' "$STEP0" | grep -n 'name="build_comment_body"' | cut -d: -f1)"
KEEP_LINE="$(printf '%s\n' "$STEP0" | grep -n 'name="retain_attachments"' | cut -d: -f1)"
assert_true "c2 ...before the body is built" '[ -n "$KEEP_LINE" ] && [ -n "$BUILD_LINE" ] && [ "$KEEP_LINE" -lt "$BUILD_LINE" ]'
STEP="$(section "$COMMENT" '### Step 2.7: Retain attachments（#415）')"
assert_true "c3 the skill has the step" '[ -n "$STEP" ]'
assert_grep "c4 the step points at the shared rule" "rules/process-attachments.md" "$STEP"
assert_grep "c5 ...calls the script with the skip policy" "--public-policy skip" "$STEP"
assert_grep "c6 ...and a record file" "--record-file" "$STEP"
assert_grep "c7 the step applies to every type" "不看 type" "$STEP"
assert_grep "c8 the iron rules name it" "外部來源帶來的檔案" "$(section "$COMMENT" '## 鐵律')"
refute_grep "c9 the step does not use a positional parameter" '$1' "$STEP"

echo "── README and docs ──"
ROW="$(grep -F '| Telegram chat range |' "$README")"
assert_grep "d1 the README dependency row names download_message_media" "download_message_media" "$ROW"
assert_grep "d2 ...and still names get_chat_history" "get_chat_history" "$ROW"
assert_grep "d3 docs/commands.md says idd-comment keeps the files of an external source" "attachments" "$(section "$DOCS" '### `/idd-comment`')"

print_summary "attachment-retention"
