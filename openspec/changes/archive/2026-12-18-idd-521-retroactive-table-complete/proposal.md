**GitHub-side tracker**: #521

## Why

`idd-close --retroactive`（替已經被自動關閉、沒有結案摘要的 issue 補寫摘要）用一張表說明每一步在這個模式下怎麼做。表裡沒有 Step 1.55、3.5、3.6、6.3、6.8（也沒有 0.5、1、1.4、5、7）。表前那句話說這個模式是「正常流程減掉 gate、減掉真正的關閉」，可以讀成「沒列的照常跑」，也可以讀成「只跑列出來的」，兩種讀法做的事不同。

## What Changes

- 表變成封閉的：每一個 Step 都有一列，表前寫明「沒有列到的步驟不存在」。
- issue 點名的五步：Step 1.55 與其他 gate 一起跳過；Step 3.5 與 3.6 照常；Step 6.3 跳過（與 6.5 同一個理由）；Step 6.8 照常。
- 其餘補上的列照現有的做法寫：Step 0.5、1.4、5、7 照常；Step 1 由這個模式自己的 Precondition 取代。
- 新 suite `close-retroactive-table`：skill 的每個 `### Step` 標題在表裡恰好有一列；新增步驟而沒加列會失敗。

## Non-Goals

- 不改既有各列的決定（Step 4.5、6.5、6.7 跳過等）。
- 五步各自跑不跑是這次定的，沒有維護者的決定留言；需要確認。

## Capabilities

### New Capabilities

- `idd-close-retroactive`: `idd-close --retroactive` 在每一步做什麼。

### Modified Capabilities

(none)

## Impact

- Affected specs: `idd-close-retroactive`（新）
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Added: `plugins/issue-driven-dev/scripts/tests/close-retroactive-table/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
