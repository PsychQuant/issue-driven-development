## 1. 測試

- [x] 1.1 新 suite `tests/config-source`：`spec-example: local-ci-gate / what the shared check answers` 各列、三個讀取端換上一律拒絕的模組、`spec-example: project-test-policy / the gate's further conditions and test_command` 各列

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/configsource.py`；`idd-ci-gate.sh`、`project-test.py`、`idd-clone.py` 改為呼叫它並移除各自的副本；`references/config-protocol.md`、CHANGELOG

## 3. 收尾

- [x] 3.1 在 bash 5 與 `/bin/bash` 3.2 跑 config-source、idd-ci-gate、ci-gate-stopped、project-test、idd-clone；驗證：皆 0 失敗
