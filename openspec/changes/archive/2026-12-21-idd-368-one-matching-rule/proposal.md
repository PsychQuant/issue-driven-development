**GitHub-side tracker**: #368

## Why

`idd-list` 的 issue→PR 索引用自己的 pattern（body 裡任何 `#` 加數字）判斷「這個 PR 引用這張 issue」。跨 repo 的寫法（`repo#7`）與散文裡的提及都被算成「這張 issue 有 PR」，於是列表會在 issue 底下掛出別人的 PR，下一步也指到那個 PR。其他呼叫點用的是 `references/pr-issue-matching.md` 的規則；這條規則有兩份實作，會各自漂移。

## What Changes

- 「這段文字引用 `#N`」的規則（提及與宣告兩層）只有一份實作：`scripts/lib/issuerefs.py`。`scripts/check-existing-work.sh` 改成 import 它，行為不變。
- `scripts/pr-ref-index.py`（idd-list Step 3.5）改用同一個模組：只有**宣告**的 issue 有 PR 子行、才算 cluster 成員；只被提及的不顯示，footer 計數 `N mention-only refs not shown`；PR 比 issue 早建立的不算。
- idd-list Step 2 多抓 issue 的 `createdAt`，供時序檢查用。
- 契約的呼叫點表把 idd-list 改列為使用共用模組。

## Non-Goals

- 不改其他自帶 jq 精篩的呼叫點（`idd-close` Step 1.55、`idd-verify` Step 0.5、`idd-report`）。
- 不處理「PR 處理了 issue 卻沒有宣告」的情形（#376）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`: 規則的定義搬到共用模組；新增 idd-list 索引的要求。

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/issuerefs.py`, `plugins/issue-driven-dev/scripts/tests/issue-refs/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/check-existing-work.sh`, `plugins/issue-driven-dev/scripts/pr-ref-index.py`, `plugins/issue-driven-dev/skills/idd-list/SKILL.md`, `plugins/issue-driven-dev/references/pr-issue-matching.md`, `plugins/issue-driven-dev/scripts/tests/pr-ref-index/test.sh`
