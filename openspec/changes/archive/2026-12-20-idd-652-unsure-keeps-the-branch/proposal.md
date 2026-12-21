**GitHub-side tracker**: #652

## Why

另一個 worktree 正在 rebase 這條 branch 時檢查看不出來；git 讀不出本機 branch 時被當成不存在；clone 的 refspec 不含預設 branch 時，`default_updated` 可能不是真的。

## What Changes

- 有 worktree 正在 rebase 這條 branch、或 git 讀不出它時保留。
- 設定段落刪不掉時在紀錄裡寫明。
- 預設 branch 一律用明寫的 refspec fetch。
- 兩項寫成已知限制：SSH 設定改變主機、只在 reflog 裡的 commit。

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
