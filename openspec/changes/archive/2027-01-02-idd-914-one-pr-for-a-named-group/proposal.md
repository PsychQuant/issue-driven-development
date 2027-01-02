**GitHub-side tracker**: #914

## Problem

使用者可以要求「這幾張同一組，合成一個 PR 一起驗證」。`idd-implement`、`idd-verify`、`idd-close` 都有 cluster 的走法，`idd-all` 沒有。執行的模型要自己決定誰是主 issue、其他幾張每一步做什麼；開工前的檢查與 `close-stage.py run` 都只看主 issue 一張。

## Root Cause

- `idd-all` 的多張 issue 只有批次（逐張各一個 PR）與 chain（途中衍生的 issue）兩種。
- run-state 只記一個 issue 號，close stage 不知道同一個 PR 還裝了哪幾張，所以不會去查它們。

## Proposed Solution

- `--one-pr`：使用者指名的幾張共用一個 PR，第一張是主 issue。
- `scripts/issue-group.py` 在建 branch 之前與實作之前，對每一張做原本只對一張做的檢查；一張不過，整組不做。
- `close-stage.py init --group` 把其他幾張記進 run-state。`gate` 要求報告有每一張的一節；`run` 對每一張做主 issue 的同一套檢查，merge 前再查一次別人有沒有插手，並要求每一張都有 commit 引用它；`confirm-close` 確認每一張都結案。
- `idd-verify` 收到好幾張 issue 時，每一張的需求、附件、之前各輪、diff 之外的寫入與規格宣告都讀；報告每一張的一節各有自己的覆蓋率行，`gate` 會查。`verify-round.py rules` 請需求那一席逐張寫覆蓋了幾項。
- actionability gate 只由 `scripts/actionability-gate.sh` 判斷，`issue-group.py` 問它。
- 每一張的 Diagnosis 都照單張的做法：還成立就沿用，重新診斷之後確認貼出了新的。
- 一組的 PR 還有 finding 時，正文不說之後的 rest run 會接手，改說再跑一次同樣的命令。rest run 在 verify 之前就把帶有別組 commit 的 PR 留給人。
- 批次結束時，改同一批檔案的那幾張也列出 `/idd-all #A #B --one-pr`。
- branch 上留著先前一組的 commit、而這次少指名一張時，`init` 與 `run` 都停下。
- `references/issue-group.md` 寫下每一步主 issue 與其他張各做什麼。規格一張一個 change，或各自宣告豁免。

## Non-Goals

- 不放寬 close stage 的任何一條檢查，也不加新的 merge 方式。
- 不支援 Spectra 與 SDD-warranted tier、雲端 session、direct-commit、rest mode 與 chain。
- 不自動把 issue 合成一組。

## Success Criteria

- 其他任何一張被關掉、有別人留言、作者沒有寫入權、有還沒回答的問題、沒有 Diagnosis 或讀不到時，close stage 不 merge，原因寫明是哪一張。
- 沒有帶 `--one-pr` 的 run，close stage 讀的東西、結果與輸出都不變；唯一的例外是 branch 上有先前一組替別張做的 commit，那時停下。

## Impact

- Affected specs: `idd-all-issue-group`（新增）、`idd-all-rest`、`idd-verify`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/issue-group.py, plugins/issue-driven-dev/scripts/lib/issuegroup.py, plugins/issue-driven-dev/references/issue-group.md, plugins/issue-driven-dev/scripts/tests/issue-group/test.sh
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/scripts/actionability-gate.sh, plugins/issue-driven-dev/scripts/lib/cloudsession.py, plugins/issue-driven-dev/scripts/lib/reviewrules.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/batch-and-cluster.md, plugins/issue-driven-dev/references/claude-code-remote-tools.md, plugins/issue-driven-dev/references/usecase-routing.md, plugins/issue-driven-dev/references/actionability-gate.md, plugins/issue-driven-dev/references/parallel-orchestration.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/CLAUDE.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CHANGELOG.md, docs/commands.md
