**GitHub-side tracker**: #811

## Why

close stage 最多等遠端 check 15 分鐘，比 CodeQL 分析 Swift 的時間短；這種 repo 每次都停在 pending，要人收尾。

## What Changes

- `ci.remote_wait_seconds`：等多久，由 CI 閘門的 `status` 讀出，預設從 15 分鐘改為一小時。
- 等到時限時，結果的 `remote_ci_pending` 列出還沒跑完的 check，之後可以再跑一次 close stage。

## Non-Goals

- (none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。
- `local-ci-gate`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`, `plugins/issue-driven-dev/references/config-protocol.md`
