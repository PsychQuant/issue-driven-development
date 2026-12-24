## 1. 測試

- [x] 1.1 Example「the branch name of a title」：`branch-slug` 執行 `branchname.py` 與三個 skill／reference 區塊，`take-branch` 執行 idd-all 的 branch setup；驗證：在改動之前的檔案上失敗
- [x] 1.2 Example「the branch of an earlier version」：`take-branch` 逐列執行；驗證：拿掉接續 `idd/19-` 的那一行會失敗
- [x] 1.3 Example「the names push and init take」：`rest-queue` 對六個名稱各跑 `init` 與 `push`；驗證：`idd/5-` 與四個不合的名稱在改動之前的 `close-stage.py` 上失敗
- [x] 1.4 沒有 slug 的 branch 找得到：meeting unwind、Phase 6、Step 0.6、Step 1.55、`idd-worktree.sh` 的 note 各一項；驗證：改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/branchname.py`，idd-all、idd-all-chain、idd-implement、pr-flow、`idd-worktree.sh` 都用它；驗證：`branch-slug` 找不到第二份 slug 的算法
- [x] 2.2 [after: 1.3] `close-stage.py` 的 `init` 與 `push` 用同一個判斷；驗證：1.3 通過
- [x] 2.3 [after: 1.2, 1.4] 接續舊名稱，五處補認 `idd/<N>`，change 名稱的規則；驗證：1.2、1.4 通過

- [x] 2.4 [after: 2.3] 獨立審查之後：`branchname.py pick`、Step 1.55 與 Phase 6 列出每一條 branch、`idd-implement` 自己讀預設 branch、空白的 `--slug`；驗證：`take-branch`、`branch-slug`、`close-merge-lookup`、`actionability-gate`、`idd-worktree` 的新檢查在改動之前失敗

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2, 2.3] `CHANGELOG.md` 列出 change；驗證：改到的 suite 除了缺 zsh 的項目以外 0 失敗
