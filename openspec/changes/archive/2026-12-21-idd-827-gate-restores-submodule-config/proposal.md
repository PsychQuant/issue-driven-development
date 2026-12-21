**GitHub-side tracker**: #827

## Why

CI 閘門在臨時的 linked worktree 裡跑 `git submodule update --init --recursive`。linked worktree 與 clone 共用同一份 git config，`--init` 會把 `submodule.<name>.url`、`.active`、`.update` 寫進去，也會把既有的 `.active` 改成 true；閘門移除 worktree 之後這些設定還留著。閘門的規則是不改動它檢查的 clone。

## What Changes

- submodule 步驟開始前記下 clone 自己的 `submodule.*` 設定；步驟結束後，值與先前不同的 key 一律放回原樣（新增的移除、被改的寫回舊值）。
- 每一條結束路徑都做：通過、失敗、逾時、步驟失敗、被 SIGTERM 或 SIGHUP 停下。
- 讀不到設定時不開始 submodule 步驟，exit 4。

## Non-Goals

- 被 SIGKILL 停下的閘門來不及還原；這與它留下 worktree 是同一個限制。
- 不改用 `extensions.worktreeConfig`：那會永久改動 clone 的 config 一次。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 新增一條 requirement，見 delta。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`, `plugins/issue-driven-dev/references/config-protocol.md`, `plugins/issue-driven-dev/CHANGELOG.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`, `plugins/issue-driven-dev/scripts/tests/ci-gate-stopped/test.sh`
