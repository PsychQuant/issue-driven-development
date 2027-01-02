## 1. 程式

- [x] 1.1 Example「what holds a pull request back」：指定位置的 clone、Current Status 點名的 PR、`idd/5-` 各有一列；驗證：`rest-queue` suite 的 block `the-pull-requests-left-for-a-person`
- [x] 1.2 Example「the read that fails」：讀不到 issue 作者時以 3 結束、不記錄；驗證：`rest-queue` suite 的 block `the-open-pull-requests`
- [x] 1.3 Example「the author of an issue that has work of its own」：`errors` 有讀取失敗，別的 issue 不受影響；驗證：`check-existing-work` suite

## 2. 文字

- [x] 2.1 `skills/idd-all/SKILL.md` 的接手條件與 `references/pr-issue-matching.md` 對 `errors` 的說明一致；驗證：`docs-catalog-sync` 與 `spec-path-refs` suite
