**GitHub-side tracker**: #601

## Why

PR #685 修好了 `idd-close` Step 4.5 讀 PR 狀態用的欄位，留下三件事：

1. 沒有 PR 的結案（直接 commit 的路徑）仍然記成 `abandoned`，而這種 issue 的改動其實已經在預設 branch 上。
2. `$PR_NUMBER` 在 `idd-close` 裡沒有任何步驟指派，所以照 SKILL.md 執行時每一次結案都走「沒有 PR」那一支；既有的 suite 用環境變數把它帶進去，看不出來。
3. 審查留下的兩點：`references/agent-routing.md` 的範例查詢沒有帶 `--repo`；替身 `gh` 沒有檢查 `-q .state`。

## What Changes

- outcome 寫成六列的封閉列舉：有 PR 時照 PR 的狀態（三列，不變）；沒有 PR 時看 `origin` 預設 branch 上有沒有 commit 引用這張 issue：有 → `merged`，沒有 → `abandoned`（沒有改動就結案），預設 branch 讀不到 → 不寫、印一行原因。
- `$PR_NUMBER` 沒有給時，取 Step 1.5 的 `$EW_JSON` 裡宣告這張 issue 的已合併 PR（`check-existing-work.sh` 的證據 E3）。只提到這張 issue 的 PR 不算。
- 預設 branch 的名稱由 `origin` 自己回答（`origin-repo.py default-branch`，#494），讀 fetch 回來的 commit。
- `references/agent-routing.md` 的範例帶 `--repo`，並列出同樣的六列。
- suite：替身 `gh` 檢查 `-q` 選的是要求的欄位、檢查有 `--repo`；新增沒有 PR 的各種情形。

## Non-Goals

- 不新增 outcome 的值：`idd-route` 只認 `merged` 與 `abandoned`。
- 不處理 PR 開在 issue 以外的 repo 的情形（Step 1.5 也查不到那種 PR）。

## Capabilities

### New Capabilities

- `idd-close-routing-outcome`: `idd-close` Step 4.5 寫進 routing-stats 的 outcome 由什麼決定。

### Modified Capabilities

(none)

## Impact

- Affected specs: `idd-close-routing-outcome`（新）
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`、`plugins/issue-driven-dev/references/agent-routing.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
