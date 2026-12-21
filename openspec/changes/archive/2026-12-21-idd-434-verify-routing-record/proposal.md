**GitHub-side tracker**: #434

## Why

`idd-verify` Step 5d 的 bash 區塊是示意碼：呼叫四個沒有任何檔案定義的 shell 函式、`<count>` 佔位讓它過不了 `bash -n`、讀一個沒有步驟賦值的變數、版本字串寫死，`idd-route` 自己的錯誤訊息被 `2>/dev/null` 丟掉。每一輪由執行的模型各自填值，留下的紀錄同一個 model 有好幾種寫法，signals 時有時無。`references/agent-routing.md` 重複同一段，並用 `grep -c` 數含某個字的行當作 finding 筆數。

## What Changes

- 新增 `scripts/routing-record.py`：一筆紀錄的每個值各有一個固定來源。agent 與 signals 由執行的 session 以參數傳入；Complexity、scope、round trips、finding 筆數、recorded-by 由程式讀。
- 任何一個值讀不到時不寫這一筆，印一行 `routing outcome not recorded: <原因>`；`idd-route` 的輸出不再被丟掉。
- Step 5d 的區塊縮成對這支程式的一次呼叫，並標上 `# >>> routing-record`／`# <<< routing-record`；新的 suite 照原文在 bash 與 zsh 下執行它。
- `references/agent-routing.md` 的兩段示意碼改成指向 skill 裡的區塊與這支程式，列出每個值的來源。

## Non-Goals

- 不改 agent 的候選名單（`idd-diagnose` Step 3.7、`idd-route-recommend`）。
- 不改既有的紀錄；舊紀錄與新紀錄的 agent 寫法、筆數算法可能不同。
- 不改 `idd-route` 這支程式，也不新增它的欄位。
- cluster 的一輪只為執行這一步的那張 issue 寫一筆。

## Capabilities

### New Capabilities

- `idd-verify-routing-record`: `idd-verify` Step 5d 交給 `idd-route record` 的每個值從哪裡來，讀不到時怎麼辦。

### Modified Capabilities

(none)

## Impact

- Affected specs: `idd-verify-routing-record`（新）
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/routing-record.py`、`plugins/issue-driven-dev/scripts/tests/verify-routing-record/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`（Step 5d）、`plugins/issue-driven-dev/references/agent-routing.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
