**GitHub-side tracker**: #933

## Problem

rest run 做到一半時重開機，執行中的那一張就接不下去：`where` 與 `here` 說它的資料夾不是 run 記下的那一個，要求記為停下。資料夾沒有動過。

## Root Cause

- `next` 記下資料夾的 device 編號與 inode，之後要求兩個都相同。inode 不變；device 編號是系統掛載 volume 時給的，重開機之後可以不同。
- `verify-round.py` 認自己的探針資料夾用的是同樣的比對。

## Proposed Solution

- inode 相同而 device 編號不同時，只要資料夾與 run 的工作樹（探針則是它所在的系統暫存目錄）在同一個 volume，就是同一個資料夾。記號、origin 與 git 目錄照舊檢查。
- 一個函式（`scripts/lib/folderid.py`），`where`、`here`、close stage、接手中斷的 `next` 與 `verify-round.py remove` 都用它。

## Non-Goals

- 狀態檔不加欄位（開機時間、建立時間）：正在執行中的 run 沒有那些值，重新掛載外接磁碟時開機時間也不變。
- 同一個指令裡當場比對兩個資料夾的地方不改，它們沒有這個問題。

## Success Criteria

- 狀態檔的 device 編號與 volume 的不同時，沒有動過的資料夾仍然認得，複製品、另一個 clone 與另一個 volume 的資料夾仍然拒絕。
- 先前版本寫的狀態檔不必改就適用。

## Impact

- Affected specs: `idd-all-rest`, `idd-verify`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/folderid.py
  - Modified: plugins/issue-driven-dev/scripts/lib/reststate.py, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/tests/verify-round/test.sh, plugins/issue-driven-dev/CHANGELOG.md
