**GitHub-side tracker**: #443

## Problem

superpowers 要求進 plan mode 之前先 brainstorm，已經做過就不必。`/idd-plan` 一定會進 plan mode，但 issue 上沒有任何紀錄說方向在哪裡定案，所以每次都違反其中一邊的規則，而且沒有訊息。

## Root Cause

- Diagnosis 本來就在定案設計方向，但 `idd-plan` 的 Implementation Plan 沒有寫出這件事，「已經 brainstorm 過」無從判定。

## Proposed Solution

照 2026-12-17 的維護者決定：

- Implementation Plan 留言多一行固定格式，在 `EnterPlanMode` 之前：方向已在 Diagnosis 定案（附連結），或不需要（附理由）。
- 方向未定時不貼 plan、不進 plan mode，以 Aborted 結束，請人重跑 `/idd-diagnose`。

## Non-Goals

- 不推翻 #111：規劃階段不呼叫 superpowers 的 brainstorming，`idd-plan/` 裡零命中的檢查保留。
- 不新增 skill 或 verdict。
- Meeting Plan 不加這一行。

## Success Criteria

- plan 樣板有剛好一行 `Brainstorm:`；連結與 Step 1 讀到的是同一則 Diagnosis。
- 讀不到連結時停下，不寫沒有連結的定案行。

## Impact

- Affected specs: `superpowers-integration`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-plan/SKILL.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/scripts/tests/superpowers-staging/test.sh, plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh, plugins/issue-driven-dev/CHANGELOG.md
