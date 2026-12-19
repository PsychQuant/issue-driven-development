**GitHub-side tracker**: #471

## Why

`check-existing-work.sh` 讀 100 筆已合併的 PR。讀滿時整次呼叫的每一張 issue 都得到 `unknown`。repo 累積超過 100 個已合併的 PR 之後，每一張 issue 的 `### Existing work` 都是 `unknown`，連當天才開的 issue 也是。

issue 提議用清單裡最舊一筆的 `mergedAt` 當界線。清單實際上依建立時間由新到舊排（REST `pulls` 的預設順序；2026-12-19 在本 repo 讀到一筆較早建立、較晚合併的 PR 排在後面），所以「沒讀到的都更早合併」不成立。成立的是另一件事：E3 本來就不回報在 issue 建立之前建立的 PR，而沒讀到的 PR 都比讀到的最舊一筆更早建立。

## What Changes

- 已合併的清單讀滿時，逐張 issue 判定：讀到的最舊一筆 PR 的建立時間早於 issue 的建立時間，這次截斷就不影響那張 issue，verdict 照證據判定，`notes` 加一行說明。
- 其他情況照舊是 `unknown`，原因的文字不變。清單不是由新到舊排時，沒有任何一張 issue 適用這個例外，`errors` 加一行。
- `truncated` 照舊是 `true`。open 的清單讀滿時照舊。

## Non-Goals

- 不把上限調高、不分頁讀完：每次呼叫的成本會跟著 repo 的歷史成長。
- 不改 open 清單的處理（issue 明寫照舊）。
- 不用 search 的 `merged:>=` 查詢：search 在雲端 session 走不通（#416），而且這裡的界線是建立時間。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`: 修改 requirement「A failed lookup or a truncated list SHALL be reported as unknown, never as clear」。

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/check-existing-work.sh`、`plugins/issue-driven-dev/references/pr-issue-matching.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh`
