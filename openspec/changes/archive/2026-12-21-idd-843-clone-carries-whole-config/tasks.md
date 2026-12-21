## 1. 測試

- [x] 1.1 `tests/idd-clone` 的 `spec-example: concurrent-session-tree-lock / what happens to the configuration` 各列，含「clone 裡的 `project-test.py plan` 印出主資料夾的 `test_command`」；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/idd-clone.py` 的 `read_config`、`write_config`、`copy_config`；references 兩份、`idd-implement` 的兩處文字、CHANGELOG；驗證：上述測試通過

## 3. 收尾

- [x] 3.1 在 bash 5 與 `/bin/bash` 3.2 跑 idd-clone 與提到改過檔案的 suite；驗證：皆 0 失敗
