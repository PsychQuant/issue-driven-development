## 1. 程式

- [x] 1.1 Example「what a commit on the local default branch holds back」：分岔的本機預設 branch；驗證：`rest-queue` suite 的 block `commits-on-the-local-default-branch`，舊程式在這個 block 的 42 項裡有 31 項失敗
- [x] 1.2 Example「a repository without origin's default branch」：無法比較時不交出被指名的那一張；驗證：同一個 block
- [x] 1.3 Example「the last look before the hand-out」：交出之前再讀一次；驗證：同一個 block
- [x] 1.4 Example「an issue that stopped before its push」：direct-commit 的 run 自己的 commit；驗證：同一個 block，舊程式也通過，固定原有的行為
- [x] 1.5 Example「what holds a pull request back」：本機預設 branch 上的 commit 把 PR 留給人；驗證：block `the-pull-requests-left-for-a-person` 的 `local-commit-on-main` 與 `local-commit-of-another-on-main`
- [x] 1.6 Example「which branch the reason names」：從本機預設 branch 切出去的 `idd/` branch 不被當成原因；驗證：同一個 block
- [x] 1.7 Example「a change that origin has by another commit」：cherry-pick 過的照常交出，squash 過的與沒有內容的仍然擋住；驗證：同一個 block
- [x] 1.8 Example「an empty file in place of a branch」：git 略過的 branch 讓 `next` 以 3 結束；驗證：同一個 block

## 2. 收尾

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8] `idd-all` 的 SKILL.md、程式開頭的說明與 `CHANGELOG.md` 一致；驗證：改到的 suite 0 失敗
