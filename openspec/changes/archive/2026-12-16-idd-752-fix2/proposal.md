**GitHub-side tracker**: #752

## Problem

第 2 次跨模型審查指出：`git log -p` 預設不印合併 commit 的改動，也看不到二進位檔與 submodule 的內容；push 可能連帶推 submodule；接續既有 branch、連跑好幾張、reviewer 的輸出目錄三處照寫的做會失敗。

## Root Cause

檢查 commit 的指令沒有實際跑過這幾種情形。

## Proposed Solution

- 指令加 `-m`；二進位檔與 submodule 算有疑慮，看過內容才放行；push 加 `--recurse-submodules=no`；`gh` 固定用 github.com。
- 補上接續 branch、換下一張、建立輸出目錄的步驟。
- suite 在臨時 repo 裡實際執行檢查 commit 的指令。

## Non-Goals

- 不防範有人在本機冒充 git 代理：這份說明防的是 Claude 出錯，不是刻意欺騙（#392 的威脅模型）。

## Success Criteria

- suite idd-online-doc 通過；拿掉 `-m` 時，合併 commit 那一項失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-online`: 檢查 commit 的範圍，以及先給使用者看的內容。

## Impact

- Affected specs: idd-online
- Affected code:
  - Modified: docs/idd-online/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
