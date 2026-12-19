**GitHub-side tracker**: #675

## Why

`close-stage.py` 的子行程會收到呼叫者的 `GIT_DIR` 等變數，於是 `git -C <clone>` 作用在那些變數指的 repo，而不是 `--cwd`。

## What Changes

- `ghread.run_cmd` 不把八個 git 位置變數傳給子行程（封閉列舉）。
- `reststate.git_env` 用同一份清單。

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
  - Modified: `plugins/issue-driven-dev/scripts/lib/ghread.py`, `plugins/issue-driven-dev/scripts/lib/reststate.py`
