**GitHub-side tracker**: #397

## Problem

issue 的本文宣告 `## Type: meeting` 時，`/idd-diagnose` 要查 issue 作者的身分才決定採不採信。這個查詢失敗時，它照內容推斷 type，可能寫出帶 code tier 的 Diagnosis；無人值守的 `/idd-all` 就會把維護者的會議 issue 寫成程式並合併。

## Root Cause

- 查詢只做一次，失敗與「作者不是成員」得到同一個結果。
- `/idd-all` Phase 2 讀 issue 上最新的 Diagnosis，不管這次的 `/idd-diagnose` 有沒有寫。

## Proposed Solution

- 查詢失敗時再查一次；仍然查不到，而本文宣告 meeting、沒有 type label 蓋過它時，`/idd-diagnose` 停下，不寫 Diagnosis，最後一行是 `Diagnose stopped: …`。
- `/idd-all` 看到這一行就結束這一張的 run，不照舊的 Diagnosis 分流。

## Non-Goals

- 依 2026-12-17 的決定，不加讀取端的程式把關、不處理範本自動加的 label、不處理 3.4.0 以前的 Diagnosis。
- 本文沒有宣告 meeting 的 issue 行為不變。

## Success Criteria

- 兩次查詢都失敗的會議 issue 沒有新的 Diagnosis，`/idd-all` 也沒有實作它。
- 第二次查到時照查到的身分繼續。

## Impact

- Affected specs: `meeting-issue-type`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/actionability-gate.md, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/CHANGELOG.md
