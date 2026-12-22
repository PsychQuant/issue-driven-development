## 1. 測試

- [x] 1.1 `tests/check-existing-work` 的兩個 repo 的 fixture（含不同的預設 branch、squash 後 reopen、有 resume 而清單讀不到）；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `check-existing-work.sh` 與 `lib/issueprs.py`；驗證：上述測試通過

## 3. 收尾

- [x] 3.1 在 bash 5 與 `/bin/bash` 3.2 跑改到的 suite；驗證：皆 0 失敗
