**GitHub-side tracker**: #903

## Problem

`/idd-all` 在沒有人看著的時候停下，只在對話裡說原因。看手機或隔天才回來的人，在 GitHub 上看不到那張 issue 做到哪裡、為什麼停、在等誰。本機停下的 commit 也只在那台電腦上。

## Root Cause

- PR 只由 Phase 5 開，而 Phase 5 只在 verify 與 CI 都走完之後才到。
- 停下的路有很多條，各自決定要不要 push。

## Proposed Solution

- 所有停下的路走同一步 `scripts/deliver.py stop`：push branch，開 draft PR，正文有一段 receipt。
- receipt 的原因是封閉的類別，不抄錯誤訊息；給人看的幾行之外有一個 JSON 區塊。
- Phase 5 的 PR 也有 receipt，close stage 結束後換成它的結果。
- 不能公開的停下（安全、隱私、要人先看過）不開 PR，只在本機與對話裡說。
- 只帶 receipt 的 branch 不算既有的工作，重跑時接著用。
- 雲端在 implement 做完時先 push 一次，container 被回收也不會失去 commit（#995 的診斷）。

## Non-Goals

- receipt 不是合併的依據，沒有閘門讀它。
- 掃描找不到程式裡的漏洞；沒有 verify 過的 commit 照樣會出現在 draft PR 裡。
- repo 層級的「一律由人合併」設定在 #460；這裡有它的類別，Phase 5 與 close stage 都會用到。

## Success Criteria

- PR path 的 run 不論停在哪裡，都有一個 PR，或有一行寫明為什麼沒有。
- 同一張 issue 只有一個 PR，receipt 只有一份。
- 安全或隱私的停下，不再推、不開 PR；雲端在 implement 做完時已經推過的，那一行說明。

## Impact

- Affected specs: `idd-run-receipt` (new), `local-ci-gate`, `cloud-session-runtime`, `gh-egress-call-sites`, `idd-pr-hitl-modes`, `idd-all-rest`, `idd-existing-work-lookup`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/deliver.py, plugins/issue-driven-dev/scripts/lib/receipt.py, plugins/issue-driven-dev/references/run-receipt.md
  - Modified: plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/check-existing-work.sh, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md
