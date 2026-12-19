**GitHub-side tracker**: #461

## Why

`idd-461-worktree-submodules` 讓 `cleanup` 自己讀每個 submodule 的 repository，證明沒有只存在那裡的內容之後加 `--force`。PR #834 的審查找到五種判斷錯的情形：本機的 tag 遮住沒有推上去的 commit、`status.showUntrackedFiles=no` 讓未追蹤的檔案看不見、拿掉 gitlink 的舊式 submodule、deinit 之後誤擋、名為 `objects` 的 submodule。五條出自同一個做法，再補判斷只會再漏。

另外，已經存在的 worktree 裡 submodule 的資料夾整個不見時，`create` 回 6。

## What Changes

- `cleanup` 不再自己加 `--force`。worktree 裡有 submodule 的 repository 時留著不刪，印一行說明路徑與清除指令，exit 7；使用者確認後加 `--force`。沒有 submodule 的 worktree 照舊。
- `idd-close` 把 exit 7 當成正常結果：那一行留在輸出裡，結案照常完成。
- `create` 在 submodule 的資料夾（或它上面的資料夾）不見時，重建並初始化。

## Non-Goals

- 自動清理含 submodule 的 worktree。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-worktree-isolation`: cleanup 對含 submodule 的 worktree、idd-close 對它的處理、create 對不見的資料夾。

## Impact

- Affected specs: `idd-worktree-isolation`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-worktree.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-worktree/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/worktree-isolation.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
