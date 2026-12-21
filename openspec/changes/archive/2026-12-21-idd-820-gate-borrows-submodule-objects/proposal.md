**GitHub-side tracker**: #820

## Why

CI 閘門在臨時的 linked worktree 裡初始化 submodule。linked worktree 的 submodule repository 與 clone 的分開存放，所以每次執行都把每個 submodule 從它的 URL 重新抓一次，即使 clone 的 git 目錄底下已經有同樣的 objects。量測（數字在 issue 的留言）：帶 reference 比不帶快，省下的是傳輸 objects 的時間。

## What Changes

- submodule 步驟先處理 checkout 最上層、clone 已經持有 repository 的 submodule：以 clone 的那一份當 reference 來 clone，磁碟上已有的 objects 不再抓。
- 借用的 checkout 在兩種情況下放棄、恢復成「沒試過」，交給原本的步驟照舊 clone：git 指令失敗或逾時；記錄的 commit 不在這次從 URL 取得的 branch 與 tag 可達的範圍內。
- 整個 submodule 步驟共用一個時限（`ci.timeout_seconds`）。

## Non-Goals

- submodule 裡的 submodule 照舊從 URL clone。
- URL 仍然會被連線詢問；這個改動省的是傳輸，不是連線。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 新增一條 requirement，見 delta。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`, `plugins/issue-driven-dev/references/config-protocol.md`, `plugins/issue-driven-dev/CHANGELOG.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
