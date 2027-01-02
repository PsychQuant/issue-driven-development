## 1. 程式

- [x] 1.1 Example「the two records of a dependency say the same」與「issues that wait for each other」：兩處都讀、找互相等待的；驗證：`rest-dependencies` suite，舊程式上 47 項有 40 項失敗
- [x] 1.2 Example「a dependency that cannot be read」：只影響那一張，各有自己的原因；驗證：同一個 suite
- [x] 1.3 Example「where a dependency decides」：分類表多一類、多兩個輸入；驗證：`tables_check.py` 的 8192 種組合
- [x] 1.4 Example「an issue whose prerequisite is closed is run in the same run」：驗證：同一個 suite
- [x] 1.5 Example「a dependency that came after the issue was handed out」：`recheck` 再讀一次；驗證：同一個 suite
- [x] 1.6 Example「an open pull request whose issue waits for another one」：不接手，之後再看；驗證：同一個 suite

- [x] 1.7 審查後的修正：在等一張沒有 PR 的 issue 的 open PR 之後還會接手；以 duplicate 結案的仍擋住；那一行可以帶原因；互相等待的成員被別的原因擋住時也寫出；讀取失敗時 `recheck` 以 3 結束；驗證：`rest-dependencies` suite，修正前 64 項有 15 項失敗

## 2. 文件

- [x] 2.1 `skills/idd-all/SKILL.md` 的分類表與 `recheck`、`CHANGELOG.md`；驗證：`rest-queue` suite 的 block `the-skill`
