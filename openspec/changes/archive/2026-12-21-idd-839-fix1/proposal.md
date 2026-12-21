**GitHub-side tracker**: #839

## Why

`idd-839-linked-worktree-guidance` 改了 requirement「Conflict-class taxonomy」表裡的一格。那條 requirement 原本有一個 Example（classifying a mixed backlog），但分類是模型在 `idd-diagnose` 照 reference 做的，沒有程式計算，也沒有任何測試帶它的標記，所以 `spec-change.py links` 在這條 requirement 被改到之後回報 missing。

## What Changes

- 那個 Example 改成 Scenario（內容不變），requirement 由 `linked-worktree-guidance` suite 的一段檢查連結：reference 記著五個類別、same-file 規則，而且 `idd-diagnose` 與 `idd-all` 都引用它。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `parallel-orchestration`

## Impact

- Affected specs: `parallel-orchestration`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/tests/linked-worktree-guidance/test.sh`
