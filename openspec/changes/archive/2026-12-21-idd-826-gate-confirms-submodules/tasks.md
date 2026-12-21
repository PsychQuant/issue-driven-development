## 1. 測試

- [x] 1.1 `tests/idd-ci-gate` 的 `spec-example: local-ci-gate / submodules that are not checked out` 各列；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/idd-ci-gate.sh` 的檢查與 `ci.optional_submodules`；`references/config-protocol.md`、CHANGELOG；驗證：上述測試通過

## 3. 收尾

- [x] 3.1 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate；驗證：皆 0 失敗
