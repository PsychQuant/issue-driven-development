**GitHub-side tracker**: #967

## Problem

`idd-verify` 找不到 `parallel-ai-agents` 時印出的安裝指令寫了錯的 marketplace，照做會失敗。`claude-code-tools.md` 的安裝範例少了三個依賴的 marketplace，照做 plugin 載入不了。雲端的 reference 還寫著 spec preflight 在診斷之後才停。

## Root Cause

- #244 改了 plugin.json 的 marketplace，沒有改提示；沒有測試拿提示和 plugin.json 比對。
- #646 把 preflight 提前到開頭，reference 沒有跟著改。

## Proposed Solution

- 三處文字改成和程式一致。
- 規格加一條 requirement：安裝指令的 marketplace 和 plugin.json 相同，安裝本 plugin 的範例加上每一個依賴的 marketplace。
- 測試掃描 README、skill、reference 與 script 的安裝指令。

## Non-Goals

- 不改 `check-plugin-presence.sh`：它的 marketplace 是呼叫端傳進來的。
- 不改缺少依賴時的流程，只改印出的指令。

## Success Criteria

- 照 `idd-verify` 印出的指令執行，在全新的設定目錄裝得起來。
- 把任何一處 marketplace 改錯，或從安裝範例拿掉一個 marketplace，測試就失敗。

## Impact

- Affected specs: `runtime-compatibility-guidance`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/claude-code-tools.md, plugins/issue-driven-dev/references/claude-code-remote-tools.md, plugins/issue-driven-dev/scripts/tests/runtime-compatibility/test.sh, plugins/issue-driven-dev/CHANGELOG.md
