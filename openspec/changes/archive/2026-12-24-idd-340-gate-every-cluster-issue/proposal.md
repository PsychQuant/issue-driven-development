**GitHub-side tracker**: #340

## Problem

`/idd-implement #34 #36 #38 --pr` 只有第一張 issue 過 actionability gate。後面帶 `parking-lot` label 或有外部阻擋的 issue 照樣進同一條 branch、收到 Implementation Plan，並進入實作。

## Root Cause

- gate 的區塊只看一個 `$NUMBER`，issue 清單到 Step 0.5 才解析。
- 每次 Bash 呼叫都是新的 shell，只把解析搬到前面，gate 的區塊仍然讀不到清單。

## Proposed Solution

- Step 0.35 的區塊自己帶整份清單，在同一個區塊裡逐張跑 gate。全部判完；有任何一張停下，整個 run 在 tree-lock、branch 與任何 comment 之前停止，並印出每一張的理由。
- gate 的那一段維持逐字相同，Step 2.5、`idd-plan` 與 `idd-all` 的副本不變。

## Non-Goals

- `idd-plan` 一次只收一張，`idd-all #a #b #c` 是逐張跑完整流程、各過各的 gate。兩者沒有 cluster，不改。
- 不把 gate 改成一支 script（#370）。

## Success Criteria

- 三張裡有一張 parked、一張 blocked 時，三張的判定都印出來，沒有建立任何東西。
- 全部可動時照常往下。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/references/actionability-gate.md, plugins/issue-driven-dev/references/batch-and-cluster.md, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv, plugins/issue-driven-dev/CHANGELOG.md
