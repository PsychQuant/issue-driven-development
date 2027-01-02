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
  LC_ALL=C awk -v h="$2" '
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

echo "── idd-issue: the same rule on a public repository (decision of 2026-12-19) ──"
# spec-example: issue-attachments / files of an external source by skill and repository
ASK="$(section "$RULE" '### 公開 repo：先不上傳，問一次')"
assert_grep "p1 the rule covers both skills and every kind of file, the user's own screenshots too" "使用者自己貼的截圖" "$ASK"
assert_grep "p2 ...asks once for the whole run" "只問一次" "$ASK"
assert_grep "p3 ...finds out with --check" "--check" "$ASK"
assert_grep "p4 ...an unattended run is recognised by the shared detector" "is_unattended" "$ASK"
assert_grep "p5 ...does not ask there, and does not stop" "不問、不上傳、不停下" "$ASK"
assert_grep "p6 ...and does what the user already said" "已經明說" "$ASK"
STEP4="$(section "$ISSUE" '### Step 4: 附加所有原始素材（鐵律：預設全保留）')"
assert_grep "p7 idd-issue Step 4 calls the script with the skip policy" '--public-policy "${PUBLIC_POLICY:-skip}"' "$STEP4"
assert_grep "p8 ...after a --check" "--check" "$STEP4"
assert_grep "p9 ...and points at the rule" "公開 repo：先不上傳，問一次" "$STEP4"
refute_grep "p10 Step 4 no longer says that a question is a violation" "詢問「要不要附」屬於違規" "$STEP4"
HARD="$(section "$ISSUE" '### Step 1: 讀取來源並保留所有原始資料' | sed -n 1,20p)"
assert_grep "p11 the hard rule names the public repository" "公開 repo" "$HARD"
refute_grep "p12 ...and no longer says there is one case only" "不上傳的情況只有一種" "$HARD"
assert_grep "p13 docs/commands.md says it for /idd-issue" "公開 repo，未上傳" "$(section "$DOCS" '### `/idd-issue`')"

OWN="$(section "$RULE" '### 別人帳號底下的 repo：不自動建立 release')"
assert_grep "q1 the rule on a repository of another owner names the flag of the person's yes" "--create-release yes" "$OWN"
assert_grep "q2 ...a release that is already there is used" "已經有" "$OWN"
assert_grep "q3 ...an unattended run does not ask and does not stop" "不問、不建立、不停下" "$OWN"
assert_grep "q4 ...and it is one question with the one above" "同一題" "$OWN"
assert_grep "q5 idd-issue Step 4 hands the answer on" '--create-release "${CREATE_RELEASE:-own}"' "$STEP4"
assert_grep "q6 the hard rule names the case" "#430" "$HARD"

echo "── idd-implement: the figures go the same way ──"
IMPL="$PLUGIN/skills/idd-implement/SKILL.md"
# spec-example: issue-attachments / figures of an implementation
FIG="$(awk '/^\*\*如果有產出圖表\*\*/ { f = 1 } /^\*\*Comment 實作摘要到 issue/ { f = 0 } f' "$IMPL")"
require "v1 no upload around the script, nothing is clobbered" lacks "$IMPL" 'gh release upload'
require "v2 no link with a fixed host" lacks "$IMPL" 'https://github.com/$GITHUB_REPO/releases/download'
assert_grep "v3 the figures go to the script" 'scripts/attach-upload.py' "$FIG"
assert_grep "v4 ...with the policy for a public repository" '--public-policy "${PUBLIC_POLICY:-skip}"' "$FIG"
assert_grep "v5 ...and for the release" '--create-release "${CREATE_RELEASE:-own}"' "$FIG"
assert_grep "v6 ...and a list for the comment when they are not uploaded" '--record-file' "$FIG"
assert_grep "v7 ...by the shared rule" '公開 repo：先不上傳，問一次' "$FIG"
assert_grep "v8 an unattended run does not stop" '不停下' "$FIG"
assert_grep "v9 the shared rule names the skill" '`idd-implement`' "$(grep -F -- '--record-file' "$RULE")"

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

echo "── kept on this machine, not uploaded (#420) ──"
# spec-example: issue-attachments / what each skill passes on about an upload
HERE_RULE="$(section "$RULE" '### 只存本機的附件（#420）')"
assert_grep "h1 the rule names the setting" 'attachments_mode' "$HERE_RULE"
assert_grep "h2 ...and the flag" '--no-upload yes' "$HERE_RULE"
HEAD_LINE="$(python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import local_attachments; print(local_attachments.HEADING)' "$PLUGIN/scripts/lib")"
assert_true "h3 the heading of the table is the one the script writes and reads" '[ -n "$HEAD_LINE" ]'
for f in "$RULE" "$ISSUE" "$PLUGIN/skills/idd-diagnose/SKILL.md"; do require "h3 ...in ${f#"$PLUGIN/"}" has "$f" "$HEAD_LINE"; done
assert_grep "h4 the rule says that nothing backs the files up" '沒有備份' "$HERE_RULE"
# The value is a placeholder: a block that was run without filling it in stops, it does not upload (attach-upload suite, l25)
for pair in "idd-issue:$STEP4" "idd-comment:$STEP" "idd-implement:$FIG"; do
  assert_grep "h5 ${pair%%:*} carries the answer in the call itself" "--no-upload '<yes|no>'" "${pair#*:}"
  assert_grep "h6 ${pair%%:*} carries the clone, whose configuration and folder count" "CWD='<CWD>'" "${pair#*:}"
  assert_grep "h7 ${pair%%:*} checks it and hands it on" 'dir="$CWD" || exit 1' "${pair#*:}"
  assert_grep "h7b ${pair%%:*}" '--cwd "$CWD"' "${pair#*:}"
done
assert_grep "h8 the hard rule of idd-issue names the case" '#420' "$HARD"
require "h9 /idd-issue takes --no-upload" grep -q '^argument-hint:.*--no-upload' "$ISSUE"
assert_grep "h10 docs/commands.md lists the flag for /idd-issue" '| `--no-upload` |' "$(section "$DOCS" '### `/idd-issue`')"
assert_grep "h11 ...and for /idd-comment" '| `--no-upload` |' "$(section "$DOCS" '### `/idd-comment`')"
require "h12 config-protocol describes the setting" has "$PLUGIN/references/config-protocol.md" '### `attachments_mode` field (#420)'
require "h13 idd-config validate checks it" has "$PLUGIN/skills/idd-config/SKILL.md" '`attachments_mode`'

# spec-example: issue-attachments / what idd-all passes to idd-issue
ALL="$PLUGIN/skills/idd-all/SKILL.md"
CALLS="$(grep -F 'Skill(skill="issue-driven-dev:idd-issue", args=' "$ALL")"
assert_true "h14 idd-all calls idd-issue in two places" '[ "$(printf "%s\n" "$CALLS" | wc -l | tr -d " ")" = 2 ]'
assert_eq "h15 ...each with the target and with the clone, whose setting counts" "" "$(printf '%s\n' "$CALLS" | grep -vF -- '--target $GITHUB_REPO --cwd $CWD")')"
NOT_SETTLED="$(section "$ALL" '### Phase 1: Ensure Issue Exists' | grep -F '→ Working in: not settled')"
assert_grep "h15b ...a folder of another session gets no attachment: Step 4 waits" '略過 Step 4' "$NOT_SETTLED"
assert_grep "h15c ...for the folder the branch setup prints" '以那個資料夾當 `CWD` 跑 idd-issue Step 4' "$NOT_SETTLED"
refute_grep "h16 ...and it does not say that idd-issue needs no --cwd" "不需要 \`--cwd\`" "$(cat "$ALL")"
require "h17 /idd-issue takes --cwd" grep -q '^argument-hint:.*--cwd' "$ISSUE"
assert_grep "h18 ...its Step 4 fills the clone from it" "CWD='<CWD>'   # --cwd 給的路徑" "$STEP4"
assert_grep "h19 docs/commands.md lists --cwd for /idd-issue" '| `--cwd /path/to/clone` |' "$(section "$DOCS" '### `/idd-issue`')"
for f in "$ISSUE" "$RULE" "$PLUGIN/references/config-protocol.md"; do require "h20 mode-unknown is explained in ${f#"$PLUGIN/"}" has "$f" 'mode-unknown'; done
for f in idd-close idd-verify idd-diagnose; do require "h21 $f reads the words verify and check print" has "$PLUGIN/skills/$f/SKILL.md" '這個工作目錄沒有'; done

echo "── README and docs ──"
ROW="$(grep -F '| Telegram chat range |' "$README")"
assert_grep "d1 the README dependency row names download_message_media" "download_message_media" "$ROW"
assert_grep "d2 ...and still names get_chat_history" "get_chat_history" "$ROW"
assert_grep "d3 docs/commands.md says idd-comment keeps the files of an external source" "attachments" "$(section "$DOCS" '### `/idd-comment`')"

print_summary "attachment-retention"
