**GitHub-side tracker**: #379

## Why

#351 讓 `idd-verify`、`idd-diagnose`、`idd-reorganize` 在發現已發表的內容有錯時提議 `/idd-edit --correct`。實作時最常發現根因與診斷不符，`idd-implement` 卻沒有對應的步驟，錯的診斷留在 issue 上。

## What Changes

- `idd-implement` 新增 Step 5.2：實作證明 Diagnosis 的根因或已發表的敘述有錯時，在 Implementation Complete 留言加 `### Proposed Corrections` 表。規則照 `idd-verify` Step 3.5，以連結引用，不另寫一份；attended 逐項詢問，unattended 只列不做。

## Non-Goals

- `idd-close` 不加：它緊接在 verify 之後，verify 已經有這個步驟。
- 不把三個 skill 既有的規則文字合成一份。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `in-place-correction`: 修改「Skills that detect errors SHALL propose corrections, not apply them」，把 `idd-implement` 列入。

## Impact

- Affected specs: `in-place-correction`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh`
