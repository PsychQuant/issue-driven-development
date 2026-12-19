**GitHub-side tracker**: #589

## Why

close stage 要求 branch 上每一個 commit 都引用 issue。把預設 branch 合併進來、或疊在別張 issue 的 branch 上再等它先合併，都會留下沒引用 issue、但改動早已在預設 branch 上的 commit，於是每次都要人自己合併或重跑 verify。

## What Changes

- PR path：兩種沒引用 issue 的 commit 不算別人的（封閉列舉）：合併預設 branch 的 merge commit；改到的檔都不在這次要合併的 diff 裡的 commit。
- 停下的原因與結果寫出哪些 commit 沒有算進去。

## Non-Goals

- (none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
