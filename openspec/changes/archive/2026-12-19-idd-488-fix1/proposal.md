**GitHub-side tracker**: #488

## Why

`idd-implement` Step 0.4 把工作換到獨立的 clone 之後，呼叫它的 `idd-all` 不知道：verify、CI、push、merge、close 仍在原本的目錄與 branch 上做，看到的是沒有任何 commit 的 branch。另外兩處缺陷：origin 是相對路徑時，第二次呼叫認不出自己建的 clone；訊息直接印 origin URL，URL 可能含帳號與密碼。

## What Changes

- `idd-implement` 最後一行印實際工作的目錄與 branch。
- `close-stage.py` 新增 `handover`：把 run-state 與 unattended 標記搬到那個 clone；`idd-all` 在 Phase 4 之前呼叫它，之後都用它印的目錄與 branch。
- `idd-clone.py` 比對 origin 前先解析本機路徑。
- `idd-clone.py` 的訊息（含轉印的 git 訊息）不含 URL 裡的帳號與密碼。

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
  - Modified: `plugins/issue-driven-dev/scripts/idd-clone.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/worktree-isolation.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh`
