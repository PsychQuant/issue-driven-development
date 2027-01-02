## 1. 測試

- [x] 1.1 `assert-helpers.sh` 的六個 grep helper 拒絕帶換行的 needle；驗證：`assert-helpers` 的 suite 先失敗 12 項，改過之後全過
- [x] 1.2 Example「the lenses of the default profile」：`verify-round` 的檢查比對整段任務，並確認沒有別席任務的任何一行；驗證：在複本裡把 `regression` 的任務換成 `security` 的，原本全過，改過之後失敗

## 2. 規格

- [x] 2.1 requirement「Composable verification profiles selectable at the skill layer」與 Scenario「default invocation is unchanged」：寫明以什麼為準；驗證：內容審查，與 `references/verify-profiles.md` 的 code 一節、`idd-verify` 的 Step 0.5 與 Step 2 一致
