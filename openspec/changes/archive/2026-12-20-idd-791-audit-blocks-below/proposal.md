**GitHub-side tracker**: #791

## Why

`idd-update` 把 `## Current Status` 到正文結尾整段換掉。`/idd-clarify` 與 `idd-issue` Step 4.7 把審計區塊接在正文末段，所以 issue 已經有 Current Status 時，區塊排在它後面，下一次更新就被刪掉：Clarity Surface 的紀錄消失，`idd-diagnose` Step 0.5 的閘門也把還沒回答的問題當成不存在而放行。

## What Changes

- `scripts/lib/current_status_splice.py` 把排在 Current Status 後面的審計區塊逐字移到新區塊上方。封閉列舉，只有三種：`### Clarity Surface`、`### Linked-Context Siblings`、`### Chain pre-flight` 開頭的小節。
- `skills/idd-update/SKILL.md` Step 5 寫明這一條。

## Non-Goals

- 不改 `/idd-clarify` 與 `idd-issue` 寫入的位置：已經排在後面的正文只有在更新端才救得到。
- 其他 `###` 小節照舊隨舊狀態換掉。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `append-vs-modify-discipline`: 新增一條 requirement。

## Impact

- Affected specs: `append-vs-modify-discipline`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/current_status_splice.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-update/SKILL.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
