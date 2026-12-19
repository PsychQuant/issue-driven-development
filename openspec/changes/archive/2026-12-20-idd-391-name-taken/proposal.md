**GitHub-side tracker**: #391

## Why

PR mode 的 `/idd-all` 推導出的 branch 名已經存在、而既有工作的檢查沒有要接續它時（空的 branch、已合併 PR 留下的 branch），程式只有一個 `:` 與一段叫代理去提問的註解。無人值守時沒有人回答，run 就留在預設 branch 上往下跑，或停住。

## What Changes

- 新的 `scripts/take-branch.sh` 決定用哪一條 branch 並 checkout：空的沿用並移到 `origin/<default>`；有沒合併的 commit 就接著做；已合併 PR 留下的不動，另開 `-2`、`-3`。
- `idd-all` 的 branch setup 呼叫它，attended 與 unattended 都不提問。只有兩邊各有對方沒有的 commit、git 或 GitHub 不回應、或 checkout 會覆寫被忽略的檔時才停。

## Non-Goals

- 直接呼叫 `idd-implement` 時的提問不變。
- 既有工作檢查的五種證據不變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
- New: `plugins/issue-driven-dev/scripts/take-branch.sh`, `plugins/issue-driven-dev/scripts/tests/take-branch/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/references/pr-flow.md`
