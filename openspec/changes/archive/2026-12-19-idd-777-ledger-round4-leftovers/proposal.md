**GitHub-side tracker**: #777

## Why

PR #770（follow-up 對照表）第 4 輪 verify 有 11 項分類為 In-scope fix，合併時沒有修。都不會讓正常輪次重複開 issue 或丟掉一列；其中一項會讓標題回到舊的寫法，其餘是壞資料的容錯、文字與測試的強度。

## What Changes

- 第 1 項：Step 5b 補上例外。`new` 不收 issue 號已經是某一列的 finding，但重跑時同一輪、同一個 `key` 的那一筆除外。
- 第 2 項：`retitle` 記下是哪一輪改的（列的 `titled`）；較早一輪的 decisions 重套時，不把後來改過的標題或原因蓋回去。
- 第 3 項：Step 5b 寫明一筆 finding 同時對到另一張被驗證 issue 的 `legacy` 與自己那一張一列沒有 issue 的列時，以 `legacy` 為準，不跨表補列。
- 第 4 項：`read` 拒絕同一輪兩列用同一個 `key` 的對照表。
- 第 5 項：舊留言裡縮排四格或一個 tab 的行是範例，不收它的 `Filed:`。
- 第 6 項：舊留言的程式碼區塊裡出現從行首開始的標記，不再讓整則被略過；區塊外的才算。
- 第 7、8、9 項：兩項「應該被拒絕」的測試改成各只違反一條規則；Step 5b 兩處文字各自有檢查；`body: null` 的測試也看 `status`。
- 第 10 項：第 5、6 項在規格裡的寫法與程式一起改。

## Non-Goals

- 第 11 項（#753 修正輪 3 的 Implementation Complete 把第 3 輪第 3、5 列寫成已處理）：不改那則留言。確認修好的是原本點名的情況，另外兩條路徑由 #768 處理。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `verify-followup-ledger`: 四條 requirement 各補一句與一個 Example。

## Impact

- Affected specs: `verify-followup-ledger`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/followup-ledger.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`（Step 5b）
  - Modified: `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
