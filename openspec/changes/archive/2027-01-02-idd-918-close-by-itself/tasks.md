## 1. 條件

- [x] 1.1 requirement「idd-close closes by itself when every condition holds」：`close-conditions.py`；驗證：`close-conditions` suite，每一項一個 fixture

## 2. 結案

- [x] 2.1 [after: 1.1] 雲端的 `cloud-close-prep.sh` 與 `lib/cloud-gh.sh` 改用這支檢查；驗證：`close-cloud` suite
- [x] 2.2 [after: 1.1] requirement「A close with an open condition posts nothing until a person says to go on」「What is left for a person is listed」：`idd-close` Step 0.7 與 Step 4；驗證：`close-cloud`、`close-retroactive-table` suite

## 3. 文件

- [x] 3.1 [after: 2.2] `docs/skill-dimensions.md` 等處不再說 `idd-close` 永遠要有人在場
