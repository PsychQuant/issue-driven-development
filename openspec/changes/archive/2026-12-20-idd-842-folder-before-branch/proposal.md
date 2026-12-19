**GitHub-side tracker**: #842

## Why

PR mode 的 `/idd-all` 在 Phase 0.5 建 branch 並 checkout，tree lock 卻要到 `idd-implement` Step 0.4 才拿。別的 session 持有鎖時，它的工作資料夾已經被換了 branch，而且留在一條空的 branch 上。另外，`idd-clone.py create` 與 rest mode 建的 clone 沒有 submodule 的內容，需要 submodule 的 repo 第一次建置就失敗。

## What Changes

- 新的 `scripts/claim-tree.sh`：先要 tree lock；被別的 session 持有就建這張 issue 的 clone 並拿它的鎖，印出整個 run 要用的資料夾。
- `idd-all` 在印出 path 之後、寫 unattended 標記之前呼叫它，`$CWD` 從此是它印的資料夾，並印 `→ Working in:`。從零開始的 run 在建 branch 時（issue 有了號碼）再問一次。
- `idd-clone.py create` 與 `rest-queue.py next` 把 clone 的 submodule（含巢狀的）取出來，不提示密碼；取不出來就說明原因、不交出資料夾。

## Non-Goals

- direct-commit 與 chain 的 run 照舊：前者在使用者自己的資料夾做，後者由 chain 管 branch。
- `idd-implement` Step 0.4 自己的 fail-open 不變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `concurrent-session-tree-lock`: 見 delta。
- `idd-all-rest`: 見 delta。

## Impact

- Affected specs: `concurrent-session-tree-lock`, `idd-all-rest`
- Affected code:
- New: `plugins/issue-driven-dev/scripts/claim-tree.sh`, `plugins/issue-driven-dev/scripts/tests/claim-tree/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/idd-clone.py`, `plugins/issue-driven-dev/scripts/rest-queue.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/references/worktree-isolation.md`
