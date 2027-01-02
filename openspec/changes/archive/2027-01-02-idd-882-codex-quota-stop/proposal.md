**GitHub-side tracker**: #882

## Problem

Codex 額度用完時，無人值守的 `/idd-all` 只會少掉跨模型那一席照跑 verify，之後不自動合併。想等完整 verify 的人沒有設定可用，只能在派工的文字裡叫執行的模型自己略過 Phase 4，略過之後 PR 正文怎麼寫、之後怎麼接都沒有寫明。

## Proposed Solution

- config 新欄位 `cross_model_quota`：`continue`（預設，不變）或 `stop-before-verify`。單次要照跑時帶既有的 `--accept-no-cross-model`。
- `close-stage.py init` 在探測的當下判定一次，把原因與重置時間記進 run-state 的 `stop_before_verify`。Phase 4、Phase 5 與 `close-stage.py run` 都從那裡讀。
- 停下的 run 照常過 CI 閘門、push、開 PR。PR 正文寫明這些 commit 沒有 verify 過。`Stopped:` 寫原因與重置時間。
- 接著跑的做法先寫 `/idd-all #N`：還成立的 Diagnosis 直接沿用，實作只做剩下的部分。`/idd-verify #N --pr P` 放在最後，因為它的報告貼在 PR 上之後，沒有 run 會再合併那個 PR。
- 正文寫明之後的 rest run 可以在這條 branch 上驗證並合併，`openpr.py` 認得這一句。帶 `--review` 或有停止模式的 run 照舊寫由人決定。

## Non-Goals

- 不改預設行為，不改 attended 的提問，不改 `--in-chain` 與雲端 session。
- 不在額度重置之後自動接著跑。
- 不處理動工之後額度才用完的 run。
- 不放寬 rest run 接手 open PR 的任何一項條件。先前的 rest 留下的資料夾還在，或 branch 還 checkout 著，就照舊留給人。

## Success Criteria

- 設定要停、動工前額度用完的無人值守 run，沒有呼叫 `idd-verify`，PR 開著而且正文寫明沒有 verify 過，close stage 不合併。
- 之後的 rest run 接手這種 PR；帶 `--review` 或有停止模式的 run 開的，不接手。
- 沒有這個欄位時，run-state 沒有新的紀錄，PR 正文與之前相同。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `idd-all-rest`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/lib/openpr.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/references/close-stage-rerun.md, plugins/issue-driven-dev/README.md, docs/commands.md, plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/CHANGELOG.md
