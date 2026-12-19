**GitHub-side tracker**: #587

## Why

git 預設把被忽略的檔當成可以丟棄：切到一條追蹤同一路徑的 branch，或快轉到那樣的 commit，工作樹裡被忽略的檔會直接被蓋掉，不提示、拿不回來。#478 改了 rest mode 與建 branch 的兩行；單張流程的其餘切換、`idd-verify` 的 PR mode、chain 與 `idd-implement` 的建 branch 都還是一般的 checkout。另外，Step 0.6 降級時切回預設 branch 沒有檢查結果，切不回去時 commit 會留在剛建的 branch 上。

## What Changes

- 切換 branch 的 `git checkout`、快轉或合併的 `git merge` 都帶 `--no-overwrite-ignore`，失敗就停下並印出 git 列的檔；`git pull` 不收這個旗標，改成 fetch 加 merge。寫給人照做的指令同樣改寫。
- `idd-verify` 的 PR mode 改用 `git fetch origin pull/N/head` 加 detached checkout，不再用 `gh pr checkout`。
- 新的 suite `checkout-keeps-ignored` 掃 skill、reference 與 script，沒帶旗標就失敗。

## Non-Goals

- `idd-list` 的表建議人用的 `gh pr checkout N` 不改：那是人自己下的指令。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。
- `parallel-orchestration`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `parallel-orchestration`
- Affected code:
- New: `plugins/issue-driven-dev/scripts/tests/checkout-keeps-ignored/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`, `plugins/issue-driven-dev/references/pr-flow.md`
