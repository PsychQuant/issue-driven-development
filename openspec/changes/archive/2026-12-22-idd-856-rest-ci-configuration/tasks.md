## 1. 測試

- [x] 1.1 `tests/rest-queue` 的 block `the-ci-configuration`；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `lib/configcopy.py`（從 `idd-clone.py` 抽出）、`rest-queue.py` 的 `start`、`next`、`dirs`；驗證：上述測試通過

## 3. 收尾

- [x] 3.1 在 bash 5 與 `/bin/bash` 3.2 跑改到的 suite；驗證：皆 0 失敗
