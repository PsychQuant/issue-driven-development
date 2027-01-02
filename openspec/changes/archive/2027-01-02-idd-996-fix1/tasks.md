## 1. 測試

- [x] 1.1 Example「34 is a pull request and 7 is an issue」：好幾個編號其中一個讀不到；驗證：`pr-takeover` suite 的 part `spellings`，改動之前失敗
- [x] 1.2 Example「branches, accounts and text」與「one reason each」：issue 本身的事、疊在上面的 PR、`origin/` 開頭的 branch、扣住的 commit；驗證：part `taken`、`refused`、`refused_branch`，改動之前失敗
- [x] 1.3 Example「each of them」、「what it reads, and what it cannot」與「the rest is fetched first」：讀不到時不給別的原因，不完整的 clone 先補齊；驗證：part `unread`、`in_cloud`、`shallow`，改動之前失敗
- [x] 1.4 Example「what it does not record」與「what stops it」：PR 或 clone 不在查過的那個 commit，run 的紀錄讀不到；驗證：part `names`，改動之前失敗
- [x] 1.5 Example「the commits are kept」：branch 名稱遺失時保留 commit；驗證：part `keep`，改動之前失敗
- [x] 1.6 Example「resolved, and given up」：從子資料夾開始；驗證：part `conflict`，改動之前失敗
- [x] 1.7 Example「merged, and each reason not to」：`--retry yes` 到下一次失敗為止；驗證：part `stage`，改動之前失敗
- [x] 1.8 Example「from the call to the push」：在 Step 0.4 與 branch setup 之間推一個 commit、遺失 `--pr`、帶 `--review`、從子資料夾開始、同一條 branch 有另一個 PR、run 的紀錄不見或讀不到；驗證：part `run`，改動之前失敗
- [x] 1.9 Example「its sections, and the three states」與「what the text of the pull request says」；驗證：part `written`，改動之前失敗
- [x] 1.10 Example「the pull request text of a clean run that does not merge」：雲端那一列多的那一句；驗證：`idd-all-phase4-count` suite，從那一行拿掉那一句時失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3] requirement「A number that is a pull request is taken over」與「Which pull requests can be taken over」：`pr-takeover.py`、`lib/takepr.py`、`lib/openpr.py`、`lib/intent.py`、`lib/ghread.py`
- [x] 2.2 [after: 1.4, 1.5] requirement「The branch of a pull request that was taken over is the run's」：`init --take-head`、`keep-commits.sh`
- [x] 2.3 [after: 1.6] requirement「A conflict is resolved on the branch without rewriting it」：`catch-up.sh`
- [x] 2.4 [after: 1.7] requirement「The close stage merges only the pull request that was taken over」：`close-stage.py`
- [x] 2.5 [after: 1.8, 1.9, 1.10] `skills/idd-all/SKILL.md` 的 Step 0.4、0.5.1、0.7 與 Phase 5；requirement「A configured stop mode decides when the fix loop stops and whether the run merges」只改雲端那一列

## 3. 文件

- [x] 3.1 [after: 1.9] requirement「The reference of a takeover holds its steps, its rules and its states」與「A taken-over pull request ends in a written state」：`references/pr-takeover.md`、`CHANGELOG.md`
