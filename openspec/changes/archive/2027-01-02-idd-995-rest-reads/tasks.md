## 1. 讀取

- [x] 1.1 Example「the same issues through both reads」：REST 讀出與 GraphQL 相同的欄位；驗證：`rest-reads` suite
- [x] 1.2 Example「who edited the body last, over REST」：三條規則與各自的原因；驗證：同一個 suite
- [x] 1.3 Example「what a second list asks GitHub」：快取與請求數；驗證：同一個 suite，另外對這個 repo 唯讀跑過一次（115 張，第一次 230 次請求）

## 2. hold 與 CI

- [x] 2.1 Example「how long a hold counts」：hold 的範圍；驗證：`cloud-session` suite，舊程式上新增的檢查有 15 項失敗
- [x] 2.2 Example「a cloud run without a CI configuration」：驗證：`rest-reads` suite

## 3. 審查後的修正

- [x] 3.1 Example「how long a hold counts」：hold 記下號碼，同一張重跑不清自己的；驗證：`cloud-session` suite
- [x] 3.2 Example「the same issues through both reads」：app 開的 issue 不查權限；Example「what a second list asks GitHub」：剛改過的以讀清單之前的時間判斷；驗證：`rest-reads` suite

第二個 PR 開放雲端之前要先做的四件事在 proposal。

## 4. 文件

- [x] 4.1 `skills/idd-all/SKILL.md` 的先看清單、兩份 reference 與 `CHANGELOG.md`；驗證：`rest-queue` 與 `cloud-session` suite
