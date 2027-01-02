**GitHub-side tracker**: #905

## Problem

長的 skill 在 context 壓縮之後只剩開頭，後面步驟的規則不見了。要拿回來，只能把整份 skill 重新載入；不重新載入，就是憑摘要的記憶做，沒有任何檢查會發現。

## Root Cause

- Claude Code 壓縮 context 之後，每份用過的 skill 只重新附上開頭，全部 skill 又合用一份額度，從最近用的開始算。最先呼叫的 `idd-all` 可能整份不見。
- 沒有辦法只拿回一節：再呼叫一次 skill 不是只得到一行說明，就是整份再附一次。

## Proposed Solution

- 新的 `scripts/skill-section.py` 印出一份 skill 的一節，太長就分頁；不給標題時印目錄。
- 超過 50,000 個字元的 skill 在標題下面寫明：壓縮過之後，做每一步之前先用這支 script 讀那一節。
- 新的 SessionStart hook 只在壓縮之後執行：這個 session 用過 IDD 的 skill 時印一行，列出名稱與指令。既有的 SessionStart hook 少印一行，兩支合計仍然最多五行。

## Non-Goals

- 不把內容搬出 skill（#781）。
- 不強制：執行者不照做時沒有程式會發現。合併與結案的檢查本來就由 script 執行，不受影響。
- 不放寬任何 skill 的 `allowed-tools`（#341）。

## Success Criteria

- 每一份 skill 的每一節都能單獨讀到，內容和檔案裡的那一節相同，每一頁都放得進一次 Bash 輸出。
- 新的長 skill 沒有寫那段話時，測試就失敗。

## Impact

- Affected specs: `skill-section-reader`（新）, `user-rule-injection`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/skill-section.py, plugins/issue-driven-dev/hooks/compact-skill-note.py, plugins/issue-driven-dev/scripts/tests/skill-section/test.sh, plugins/issue-driven-dev/scripts/tests/skill-section/every-section.py, plugins/issue-driven-dev/scripts/tests/compact-skill-note/test.sh
  - Modified: plugins/issue-driven-dev/hooks/hooks.json, plugins/issue-driven-dev/hooks/session-start-commit-rule.sh, plugins/issue-driven-dev/scripts/tests/session-start-commit-rule/test.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/skills/idd-issue/SKILL.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CHANGELOG.md
