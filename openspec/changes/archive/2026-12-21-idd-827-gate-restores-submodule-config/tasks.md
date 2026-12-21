## 1. 測試

- [x] 1.1 `tests/idd-ci-gate` 的 `spec-example: local-ci-gate / the clone's submodule configuration after a run` 幾列，與 `tests/ci-gate-stopped` 的訊號兩種情況；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/idd-ci-gate.sh` 記下並還原 `submodule.*`；`references/config-protocol.md`、CHANGELOG；驗證：上述測試通過

## 3. 收尾

- [x] 3.1 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate、ci-gate-stopped；驗證：皆 0 失敗
