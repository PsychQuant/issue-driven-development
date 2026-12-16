**GitHub-side tracker**: #525

## Problem

判斷「說明句有沒有把開著的 Spectra change 列為訊號」的文字規則，三輪審查各找到一種新的寫法會被判錯：verify 第 1 輪（切點與說法）、第 2 輪（後面接一句講別件事的「不算」）、搬到 main 之後 Codex 的審查（同一子句兩個提到）。每修一輪，規則就更長，下一輪又找到新的洞。

## Root Cause

要判斷的是一句話的意思，規則只能看字面。受檢的句子只有三句，而且由人寫、由人審。

## Proposed Solution

維護者 2026-12-16 決定改成逐字比對（「改成逐字比對（建議）」）：

- 拿掉判斷規則的四個步驟與它的 Example 表，以及 suite 裡套用規則的函式。
- suite 逐字釘住三句：`idd-comment` 的 `detect_spectra_context` task 描述、plugin `CLAUDE.md` 與 `README.md` 的「Step 0.7 Detect」那一句。任何一句改了，suite 失敗，訊息說要由人讀過改後的句子、確認無誤後更新釘選。
- 其他檢查不動：偵測表沒有「Conversation context」那一列、表的每一列不提 Spectra change、`--resume-spectra` 由使用者帶的兩句、主題是空的時的例外、Step 7 的條件。

## Non-Goals

- 不自動判斷改過的句子對不對，那一步交給人。

## Success Criteria

- spectra-bridge-detect 通過；把 README 那一句改一個字，suite 失敗並印出要由人審查的訊息。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spectra-bridge-detection`: 三句說明改成逐字釘住，拿掉文字判斷規則。

## Impact

- Affected specs: spectra-bridge-detection（MODIFIED「Open Spectra changes do not turn the spectra bridge on」；ADDED「The three sentences that list the bridge signals are pinned verbatim」）
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/tests/spectra-bridge-detect/test.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
