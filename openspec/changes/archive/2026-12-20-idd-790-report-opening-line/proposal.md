**GitHub-side tracker**: #790

## Why

close stage 只拿留言的第一行認 verify 報告。第一行是 `<!-- idd:comment … -->` 標記時讀成「沒有報告」，還用掉一輪；更早有一份通過的報告時，會跳過新的、拿舊的來判。

## What Changes

- 認報告時跳過開頭整行的 HTML 註解。
- 標題前有別的文字、或標題帶 emoji 的較新報告不跳過：回 `unparseable`，reason 寫明哪裡不對。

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
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
