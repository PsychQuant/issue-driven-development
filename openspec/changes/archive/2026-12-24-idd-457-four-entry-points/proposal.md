**GitHub-side tracker**: #457

## Problem

19 個 skill 全部在 `/` 選單裡，名字相近，人要自己記哪一個該打。其中有些是流程機件，例如每個 skill 結尾都會自己呼叫的 `idd-update`；六處文字還叫人自己去跑它。

## Root Cause

- 沒有任何 skill 設 `user-invocable: false`，而預設值是人可以打。
- 需要同步 issue 現況的地方，把同步寫成請人跑一個命令，而不是由那個 skill 自己做。

## Proposed Solution

照 2026-12-17 的決定，只做兩個 PR 中的第一個：

- 人打的命令只有 `idd-issue`、`idd-all`、`idd-list`、`idd-close`。其他 skill 設 `user-invocable: false`，不設 `disable-model-invocation`。
- `idd-all` 列出 meeting 的 action item 之前先自己同步；`idd-plan` 寫 Meeting Plan 之前先同步，再看 comment 本身，已經有受信任、沒有中止的 Meeting Plan 就停下（不看 phase 的字）；重開 issue 時由 `idd-comment` 同步。
- `idd-list` 對沒有 phase 的 issue 只顯示 `(no phase)`，不給命令，也不改正文。

## Non-Goals

- chain 併進 `idd-all` 成為預設，是第二個 PR（連同 #393）。`idd-all-chain` 在那之前也從選單藏起來。
- 不改 skill 印出來的其他下一步，例如 `/idd-list` 的 `→ /idd-verify #42`；README 說明那些命令要放在句子裡。

## Success Criteria

- 四個入口以外的每一個 skill 都有 `user-invocable: false`，沒有一個 skill 有 `disable-model-invocation`；新增的 skill 沒寫這一行時測試失敗。
- 六處都不再叫人跑 `/idd-update`。
- README 的 Quick Start 只叫人打四個入口。

## Impact

- Affected specs: `skill-entry-points`（新）、`actionability-gate`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/ 下除 `idd-issue` 以外的 18 個 SKILL.md, plugins/issue-driven-dev/references/usecase-routing.md, plugins/issue-driven-dev/references/actionability-gate.md, plugins/issue-driven-dev/references/north-star-tracker.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CLAUDE.md, plugins/issue-driven-dev/CHANGELOG.md, docs/commands.md, plugins/issue-driven-dev/scripts/tests/skill-description-contract/test.sh, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh
