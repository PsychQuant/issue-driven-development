**GitHub-side tracker**: #940

## Problem

`/idd-all rest` 只處理 issue。有 open PR 的 issue 記為 `existing work` 跳過，那個 PR 沒有任何步驟去審或收尾；其餘 issue 從還沒有那些 PR 的預設 branch 開始做，之後要解衝突、重新 verify。

## Root Cause

- `rest-queue.py next` 只從 open issue 的清單挑下一張；PR 只用來判斷某張 issue 是不是既有的工作。
- close stage 其實已經能合併不是這次 run 開的 PR（只要是同一個帳號開的），只是 rest 從不把這樣的 issue 交出來。

## Proposed Solution

- `next` 先把可以接手的 open PR 交出來：交出的仍是一張 issue，多帶 `pr` 與 `resume_branch`，資料夾、token、`record`、close stage 都是原來的。沒有第二條合併路徑。
- 能不能接手由 `rest-queue.py` 依封閉清單判斷；人與意圖的檢查直接呼叫 close stage 用的函式。
- 不能接手的留給人，原因列在總報告；PR 全部看過才交出第一張別的 issue。
- PR 的清單或決定某一個的答案讀不到時，`start`、`next` 以 3 結束。
- Phase 5 在等人看的 PR 正文裡一律寫出那一行記號，rest 靠它認出來；已經開著的 PR，正文保留，只換 rest 自己寫的那一段。
- 沒有人點名這個 PR，所以有疑問就留給人：正文說由人決定（新舊字句的封閉清單）、有 label、有被請求的 reviewer、有別的帳號的 commit、PR 開了之後有人在 issue 上說過或改過什麼、現在就看得到合併會被擋下，都不接手。合併前用同一組函式（`scripts/lib/openpr.py`）再查一次。
- run 進行中有人關掉 PR 或刪掉 branch 時停下，不重開、不重建。
- head commit 已經有 CI 失敗的紀錄時不接手，也不再跑一次（#517）：看本機的紀錄與 issue 上最新的 `## Local CI:` 留言。
- 留給人的 PR 一判斷完就寫進狀態，之後的 `next` 不再讀它，除非清單說它更新過或換了 head commit。
- `check-existing-work.sh` 加 `--pr-limit` 與 `limits`：超過 100 個 PR 的 repo 也查得完，並分得出上限與讀取失敗。
- 狀態檔的版本不變：沒有這一段的舊 run 照原來的方式跑完。

## Non-Goals

- 不合併別的帳號開的 PR：close stage 的那道檢查不放寬。
- 不處理一個 PR 涵蓋好幾張 issue、branch 不是 `idd/N`、或疊在別的 PR 上的情況。
- 不在別台機器之間協調 run。
- 不做 #566 的 issue 記號：這裡只看 PR 正文。

## Success Criteria

- 有可以接手的 PR 時，`next` 先交出它的 issue，之後的 issue 從含有已合併 PR 的預設 branch 開始。
- 清單上每一條不成立的情況，PR 都不接手，原因在總報告，run 繼續。
- 讀不到時不交出任何東西。

## Impact

- Affected specs: `idd-all-rest`, `idd-existing-work-lookup`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/openpr.py
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/check-existing-work.sh, plugins/issue-driven-dev/references/pr-issue-matching.md, plugins/issue-driven-dev/references/close-stage-rerun.md, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py, plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh, plugins/issue-driven-dev/scripts/lib/reststate.py, plugins/issue-driven-dev/scripts/lib/ghread.py, plugins/issue-driven-dev/scripts/lib/intent.py, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/fake-gh.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/parallel-orchestration.md, plugins/issue-driven-dev/references/usecase-routing.md, docs/commands.md, docs/workflows.md, plugins/issue-driven-dev/CHANGELOG.md
