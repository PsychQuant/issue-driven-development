**GitHub-side tracker**: #745

## Problem

找不到 Spectra 指令時，`/idd-all` 在 preflight 之前先印一段警告。這段警告仍然寫 issue 編號：本機寫 `(#480)`，雲端寫 `(#480, #742, #646)`。正文的 Expected 第 2 項說，訊息都不寫 issue 編號，因為在別的 repo 裡，同一個編號是另一張 issue。

## Root Cause

- change `idd-745-windows-message` 只規定 preflight 的訊息。`/idd-all` Step 0.35 的警告是另一段文字，規格與測試都沒有管到。

## Proposed Solution

- 拿掉 Step 0.35 那兩行裡的編號，其他文字不變。
- 同一條 requirement 加一句：Step 0.35 的警告也不寫 issue。

## Non-Goals

- 何時警告、警告說的其他內容與結束碼都不變。
- 程式的註解可以寫 issue 編號，使用者看不到它們。

## Success Criteria

- 本機與雲端的警告都沒有 `#` 後面接數字。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh, plugins/issue-driven-dev/CHANGELOG.md
