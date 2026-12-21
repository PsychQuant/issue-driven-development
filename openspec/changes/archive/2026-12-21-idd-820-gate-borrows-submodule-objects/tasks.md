## 1. 量測

- [x] 1.1 有 reference 與沒有各跑數次（本機 `file://` 與一個公開 repository），數字寫進 issue 的留言；驗證：有 reference 較快

## 2. 測試

- [x] 2.1 `tests/idd-ci-gate` 的 `spec-example: local-ci-gate / where the objects of a submodule come from` 各列；驗證：「借用」的兩列修改前失敗

## 3. 實作

- [x] 3.1 [after: 2.1] `scripts/idd-ci-gate.sh` 的 `borrow_submodules`；`references/config-protocol.md`、CHANGELOG；驗證：上述測試通過

## 4. 收尾

- [x] 4.1 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate、ci-gate-stopped；驗證：皆 0 失敗
