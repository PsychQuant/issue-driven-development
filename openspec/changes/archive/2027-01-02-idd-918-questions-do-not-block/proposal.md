**GitHub-side tracker**: #918

## Problem

`/idd-all` 遇到問題時只有兩種做法，兩種都不好：

- direct-commit 的 run 用選項框發問，沒有時限。人不在時，run 就一直停在那裡。
- PR 的 run 什麼都不問。人明明在場，也沒有機會回答計畫、釐清與其他問題。

## Root Cause

- 「要不要問人」綁在 path 上，不是看那一題需不需要人。
- 選項框會把 run 停住，答案只存在模型的記憶裡，close stage 看不到有沒有題目還沒有人回答。

## Proposed Solution

- 每個 run 有一份問題清單（`scripts/run-questions.py`）。問題印出來並登記，run 照預設往下走，只在需要答案的那一步等一次 120 秒。
- 問題分三種，由封閉的表決定：issue 的意思（沒有回答就不合併）、run 怎麼進行（不擋合併，計畫核准在這裡）、要人同意的動作（沒有回答就不做）。
- close stage 在開始時與合併前各讀一次清單；讀不到就停在 verified。
- run 進行中，hook 拒絕 `AskUserQuestion` 與 `EnterPlanMode`。
- 雲端的放行另外要清單裡有那個 commit 或那段文字的同意。雲端的 `--no-pr` 直接拒絕。
- 兩條 path 用同一套規則：direct-commit 也自己修兩輪；不再檢查 ralph-loop，也不再因為缺它而改走別的 path。

## Non-Goals

- `/idd-close` 在雲端自己結案：另一個 PR。
- `/idd-all-chain` 的 sub-run 與人自己跑的 skill 不改：它們沒有問題清單。
- 不驗證一句話是不是使用者打的；程式做不到，寫成已知限制。

## Success Criteria

- 沒有人回答時 run 會走完，不會停在問題上。
- 沒有回答的釐清問題、讀不到的清單，都不會讓 issue 被合併。
- 沒有回答時，要人同意的動作一個都沒有做。

## Impact

- Affected specs: `run-questions` (new), `idd-pr-hitl-modes`, `cloud-session-runtime`, `choice-first-decision-rendering`, `idd-all-rest`, `idd-clarify`, `idd-diagnose-clarity-gate`, `routing-vagueness-layer`, `local-ci-gate`, `meeting-issue-type`, `superpowers-integration`, `idd-existing-work-lookup`, `parallel-orchestration`, `gh-egress-call-sites`, `idd-all-chain`, `spec-on-every-issue`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/run-questions.py, plugins/issue-driven-dev/scripts/lib/runquestions.py, plugins/issue-driven-dev/hooks/run-question-guard.py, plugins/issue-driven-dev/references/run-questions.md
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/clarity-rows.py, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/publish-gate.sh, plugins/issue-driven-dev/scripts/keep-commits.sh, plugins/issue-driven-dev/scripts/gh-egress.sh, plugins/issue-driven-dev/scripts/lib/cloud-session.sh, plugins/issue-driven-dev/scripts/lib/cloudsession.py, plugins/issue-driven-dev/scripts/lib/reststate.py, plugins/issue-driven-dev/hooks/hooks.json, plugins/issue-driven-dev/skills/idd-all/SKILL.md 與它呼叫的 skill
