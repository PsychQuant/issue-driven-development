## 1. 測試

- [x] 1.1 Example「34 is a pull request and 7 is an issue」：四種寫法，以及現在的每一種寫法不變；驗證：`pr-takeover` suite 的 part `spellings`，改動之前失敗
- [x] 1.2 Example「branches, accounts and text」與「one reason each」：可以接手的與每一種拒絕的理由；驗證：part `taken`、`refused`、`refused_branch`，改動之前失敗
- [x] 1.3 Example「each of them」與「what it reads, and what it cannot」：讀不到時不猜，雲端 session 只用 REST；驗證：part `unread`、`in_cloud`，改動之前失敗
- [x] 1.4 Example「with and without the record of a takeover」：沒有接手紀錄時照樣拒絕；驗證：part `names`，改動之前失敗
- [x] 1.5 Example「what it does not record」與「what stops it」：`init --take-pr` 與推之前的檢查；驗證：part `names`，改動之前失敗
- [x] 1.6 Example「resolved, and given up」：衝突解完與收回；驗證：part `conflict`，改動之前失敗
- [x] 1.7 Example「merged, and each reason not to」：close stage 合併的與不合併的每一種；驗證：part `stage`，改動之前失敗
- [x] 1.8 Example「from the call to the push」：SKILL.md 自己的區塊依序執行，本機與雲端；驗證：part `run`，改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3] requirement「A number that is a pull request is taken over」與「Which pull requests can be taken over」：`pr-takeover.py`、`lib/takepr.py`、`lib/openpr.py`、`lib/intent.py`；`takepr.py` 用同一條比對規則讀 issue 號，requirement「One helper SHALL answer whether work already exists for an issue」的清單多它一個，驗證：`issue-refs` suite
- [x] 2.2 [after: 1.4] requirement「The branch name of an issue is made and judged in one place」：`close-stage.py own-branch`，`keep-commits.sh`、`publish-gate.sh`、`catch-up.sh` 與 Phase 5 問它
- [x] 2.3 [after: 1.5] requirement「The branch of a pull request that was taken over is the run's」：`init --take-pr`、`taken-pr`
- [x] 2.4 [after: 1.6] requirement「A conflict is resolved on the branch without rewriting it」與「The branch holds the default branch before a verify round」：`catch-up.sh --keep-conflict`
- [x] 2.5 [after: 1.7] requirement「The close stage merges only the pull request that was taken over」與「The close stage deletes the run's merged branch」：`close-stage.py`
- [x] 2.6 [after: 1.8] requirement「Mode resolution from pr_policy and flags」、「PR mode SHALL check for existing work before it creates a feature branch」與「The branch setup starts over from the branch of the same issue」：`skills/idd-all/SKILL.md` 的 Step 0.4、0.5、0.5.1、0.7 與 Phase 4、5

## 3. 文件

- [x] 3.1 [after: 2.6] requirement「A taken-over pull request ends in a written state」：`references/pr-takeover.md`、`docs/commands.md`、`README.md`、`CHANGELOG.md`；驗證：`docs-catalog-sync` suite
