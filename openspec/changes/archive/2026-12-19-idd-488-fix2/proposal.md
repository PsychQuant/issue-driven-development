**GitHub-side tracker**: #488

## Why

同一個 session 重跑 `idd-implement` 時，tree lock 會把自己當成別的 session（#680），工作因此換到一個從 origin 新建的 clone。前一輪的 commit 還在主資料夾的 branch 上、沒有 push，clone 裡沒有它們；這時交接過去，verify 與 push 會少掉那些 commit 而沒有任何提示。

## What Changes

- `close-stage.py handover` 多一種拒絕：原目錄的 branch 有 commit 既不在 origin 的預設 branch 上、clone 的 branch 也沒有。

## Non-Goals

- 改動其他讀者或其他 requirement 的行為。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `concurrent-session-tree-lock`: 見上方 What Changes。

## Impact

- Affected specs: `concurrent-session-tree-lock`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`
  - Modified: `plugins/issue-driven-dev/references/worktree-isolation.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh`
