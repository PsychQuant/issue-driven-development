**GitHub-side tracker**: #375

## Why

PR #809 的審查對 Step 1.55 指出兩件事（#533、#375、#494 共用這一段）：

1. `gh pr list` 不給 `--limit` 只回 30 筆，而且在這一步自己的精確比對之前就截斷。前面排了 30 個只是看起來像的結果時，真正的 PR 沒被讀到，這一步印出「no merged PR」。
2. fetch 的結束碼沒有看，比對的是 `origin/<default>`。fetch 失敗、或 fetch refspec 不含預設 branch 時，拿的是舊的追蹤 ref，沒落地的 commit 可能被判成乾淨。

## What Changes

- 清單讀到 1000 筆；讀滿了不算讀完：沒有符合的就印「reached its limit」，不印「no merged PR」。
- baseline 改用 fetch 成功之後的 `FETCH_HEAD`（與 Step 1.57 相同）；fetch 不成功印獨立的一行、不檢查、結案繼續。

## Non-Goals

- 不分頁讀超過 1000 筆的結果；超過時照實說沒讀完。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-merge-completeness`: 新增一條 requirement；「The default branch is asked of the repository that is fetched」的範例把 baseline 改寫成 fetch 回來的 commit。

## Impact

- Affected specs: `idd-close-merge-completeness`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh`
