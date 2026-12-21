**GitHub-side tracker**: #481

## Why

#392 第 7 輪 verify 留下 20 項 LOW 與 INFO。其中幾項會造成錯誤的結果：讀不到答案、或答案不認得時，被當成可以合併。

## What Changes

- GraphQL 沒回答、check 狀態不認得、覆蓋率 0 / 0、表格外小寫的分類列、強調裡換行之後的判定、讀不出時間的留言：都不再算過。
- 儀表板留言只在開頭就是標記、而且最後一次是這個帳號改的時候才略過。
- 預設 branch 對照 GitHub；bot 改 issue 正文照規格不擋。

## Non-Goals

- (none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/scripts/verify-gate.py`, `plugins/issue-driven-dev/scripts/lib/rendered.py`, `plugins/issue-driven-dev/scripts/lib/ghread.py`, `plugins/issue-driven-dev/scripts/lib/intent.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
