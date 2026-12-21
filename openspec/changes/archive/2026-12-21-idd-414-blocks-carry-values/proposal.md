**GitHub-side tracker**: #414

## Why

每次 Bash 工具呼叫都是新的 shell。SKILL.md 把一段流程切成幾個 bash 區塊，後面的區塊讀前面設的變數，照字面執行時讀到空值：`idd-implement` Step 0.37 與 `idd-all-chain` Step 0.4.1 的既有工作檢查在清單為空時迴圈跑零次就當成查過；`idd-all-chain` Step 0.4.5 的上限把空的計數當成 0 而通過；`idd-comment` 建暫存目錄的那次呼叫一結束，目錄就被刪掉，驗證 mention 與送出的區塊讀不到協作者清單。

## What Changes

- 新增 `scripts/block-values.py`：區塊對自己帶的值做形狀檢查，沒填、空的或形狀不對就停下。
- 六個區塊改成自己帶值（單引號 placeholder，由執行的人填入），不再讀別的區塊設的變數：`idd-diagnose` Step 0.5、`idd-implement` Step 0.37、`idd-all-chain` Step 0.4.1 與 Step 0.4.5、`idd-comment` Step 2.5 的清單與 Step 4 的送出。
- `idd-comment` 的 mention 驗證與送出併成一次呼叫；清單在同一次呼叫裡抓，留言內文由檔案帶入。

## Non-Goals

- 其餘讀別的區塊變數的 bash 區塊不在這個 change 裡改；`scripts/tests/cross-block-vars` 逐 skill 記錄數量，只准減少。
- `idd-all`、`idd-issue`、`idd-list`、`idd-update`、`idd-verify` 不改。

## Capabilities

### New Capabilities

- `skill-block-values`: 區塊自己帶值時的形狀檢查，以及哪些閘門已經改成自己帶值。

### Modified Capabilities

(none)

## Impact

- Affected specs: `skill-block-values`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/block-values.py`, `plugins/issue-driven-dev/references/self-contained-blocks.md`, `plugins/issue-driven-dev/scripts/tests/block-values/test.sh`, `plugins/issue-driven-dev/scripts/tests/self-contained-gates/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`, `plugins/issue-driven-dev/skills/idd-comment/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/clarity-gate/test.sh`, `plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh`, `plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv`
