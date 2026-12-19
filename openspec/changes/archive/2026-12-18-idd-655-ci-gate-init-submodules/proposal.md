**GitHub-side tracker**: #655

## Why

`idd-ci-gate.sh` 在新建的 detached worktree 裡執行 `ci.command`，那個 worktree 沒有 submodule 的內容。建置依賴 submodule 的 repo（例如套件清單以本地路徑引用 submodule 裡的套件），閘門每次都在建置之前就失敗，回 `fail`（結束碼 1）。錯的是檢查環境，紀錄卻寫成這個 commit 沒過，`/idd-all` 因此不開 PR。

## What Changes

- 閘門建好 worktree 之後、執行 `ci.command` 之前，看 checkout 裡有沒有 `.gitmodules`；有就在那個 worktree 裡跑 `git submodule update --init --recursive`。
- 這一步在自己的 process group 裡跑（閘門被停掉時一起停）、不跳密碼提示（`GIT_TERMINAL_PROMPT=0`）、受 `ci.timeout_seconds` 限制。
- 失敗或逾時時回 `error`（結束碼 4）、不執行 `ci.command`、印出 `LOG=`（這一步的輸出），不回 `fail`。
- 沒有 `.gitmodules` 的 commit 完全不跑 `git submodule`，行為不變。
- 取出的是被檢查的 commit 記錄的 submodule commit，與 clone 裡 submodule 資料夾目前的內容無關。

## Non-Goals

- `idd-worktree.sh create` 的同一個問題（#461）。維護者的決定寫兩張共用同一段初始化程式；#461 不在這一批，這個 change 只做閘門。閘門的 git 呼叫要帶它自己的防護參數與乾淨的環境，寫在閘門的 Python 裡；`idd-worktree.sh` 是 bash。
- 重用 clone 裡已經抓下來的 submodule 物件來省下載時間。
- 不連網的初始化。submodule 的網址來自 clone 的 git 設定（`submodule add`／`init` 時寫入的），沒有才讀 `.gitmodules`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 乾淨 checkout 那一條加上 submodule 的初始化與它失敗時的結束碼。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
