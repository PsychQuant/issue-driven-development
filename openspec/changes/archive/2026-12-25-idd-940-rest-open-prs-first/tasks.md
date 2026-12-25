## 1. 程式

- [x] 1.1 Example「two pull requests and one issue」：`next` 先交出 PR 的 issue，再交出別的；驗證：`rest-queue` suite 的 block `the-open-pull-requests`，舊程式沒有 `pr` 這個欄位
- [x] 1.2 Example「what holds a pull request back」：封閉清單的每一條各一列；驗證：block `the-pull-requests-left-for-a-person`
- [x] 1.3 Example「the read that fails」：清單、分頁、欄位、PR 的人與 issue 讀不到時以 3 結束、不記錄；驗證：同 1.1 的 block
- [x] 1.4 Example「a state without the pull requests」：舊的狀態照原來跑完；驗證：同 1.1 的 block
- [x] 1.5 Example「a merged pull request, one left and one issue」：總報告把 PR 與 issue 分開列；驗證：同 1.1 的 block
- [x] 1.6 Example「what a person did before the push」與「what a person did before the merge」：不重開 PR、不重建 branch，合併前再查一次；驗證：`rest-queue` suite 的 block `the-pull-requests-changed-by-a-person-meanwhile`，`close-stage` suite 的 `took-…` 情境
- [x] 1.7 Example「a list that was cut and one that could not be read」：`--pr-limit` 與 `limits`；驗證：`check-existing-work` suite
- [x] 1.8 Example「three calls of next」：留給人的 PR 不重複判斷，除非清單說它變了；驗證：同 1.1 的 block

## 2. skill

- [x] 2.1 Example「every text Phase 5 can write」與「a second round over the same text」：等人看的記號與保留正文；驗證：block `the-skill-and-the-pull-requests` 執行 SKILL.md 裡的那兩段
- [x] 2.2 Example「the text of the skill」：接手的那一張從 Phase 4 開始；驗證：同上

## 3. 收尾

- [x] 3.1 [after: 1.1, 2.1] 四個 requirement 的全文更新，`docs/`、兩份 reference 與 `CHANGELOG.md` 一致；驗證：改到的 suite 0 失敗
