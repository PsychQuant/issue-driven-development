**GitHub-side tracker**: #525

## Problem

PR #536 搬到 main 之後（`24e18855`），Codex 對照 main 審 diff，回報兩項 MEDIUM 與一項 LOW：

- 判斷規則的「不算」仍會蓋掉整個子句。「開著的 Spectra 變更會啟動 bridge 但 bridge 檔的變更不算」有兩個提到，只有第二個後面接「不算」，整句卻被判成沒有列入。
- `idd-comment` 的鐵律寫成 `SPECTRA_BRIDGE_ACTIVE=1` 就必須印 resume prompt，但 `rules/spectra-bridge.md` 寫主題是空的時不印 resume prompt，只印一行提示帶旗標重跑（#524）。兩處說法衝突。
- 全大寫的 CHANGES 不算提到。

## Root Cause

第 3 步把「不算」當成整個子句的性質，而不是它前面那一個提到的性質。鐵律在 #525 改寫時沒有帶上 #524 加進規則的例外。第 2 步的比對只寫了首字母大小寫。

## Proposed Solution

- 第 3 步：「不算」這類說法只取消它接著的那一個提到；同一個子句裡的其他提到照樣算。第 4 步：子句裡有一個沒被取消的提到，就算列入。
- 英文字不分大小寫比對（suite 先把句子的 ASCII 字母轉成小寫）。
- 表的第 34、35 列換成右括號 `)`、`）` 夾在提到與「不算」之間的句子（第 3 步改了之後，舊的兩列不再因為右括號切點而改變答案）。第 3 步要求「不算」緊接在提到之後，中間任何標點都已經擋住它，所以第 1 步的切點單獨拿掉不會改變任何答案，也沒有任何一列能測出它們；規格寫明這一點；加第 36、37 列（同一子句兩個提到，中文、英文）與第 38 列（CHANGES）。
- `idd-comment` 的鐵律保留 Step 0.7 決定 bridge 是否開啟，補上主題是空的時的例外；requirement 與 Example 跟著寫明，suite 加兩個檢查。

## Non-Goals

- 規則以外的說法照舊認不出來，規格已寫明。

## Success Criteria

- 38 列全過；把第 3 步換回以子句為單位、把大小寫換回只認首字母、把第 2 步換回字首比對、拿掉 `in`／`are`，各至少有一列失敗。右括號切點單獨拿掉不會有列失敗，規格已寫明原因。
- spectra-bridge-detect 在 bash 5、bash 3.2、`LC_ALL=C` 之下通過；讀到改過的檔的 suite 與 spec-change 通過。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spectra-bridge-detection`: 「不算」只取消它接著的提到；英文不分大小寫；鐵律寫明主題是空的時的例外。

## Impact

- Affected specs: spectra-bridge-detection（MODIFIED requirement「Open Spectra changes do not turn the spectra bridge on」與「Conversation context does not turn the spectra bridge on」）
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/spectra-bridge-detect/test.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
