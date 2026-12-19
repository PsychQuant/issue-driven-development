測試在 `plugins/issue-driven-dev/scripts/tests/clarity-gate/test.sh`（`spec-example: idd-diagnose-clarity-gate / a Status outside the five is an unresolved row`）。

## 1. 測試

- [x] 1.1 新 suite `clarity-gate`：五個值以外的 Status、五個值的各種寫法、deferred 的兩種 reason、block 的起訖、用法錯誤、skill 呼叫 reader；驗證：實作前 51 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/clarity-gate.py`：由表頭找 Status 欄，逐列判定；驗證：suite 68 項全過（含照原文執行 Step 0.5 區塊的 9 項）
- [x] 2.2 [after: 2.1] `skills/idd-diagnose/SKILL.md` Step 0.5 改成呼叫 reader，讀不到本文時停下；`allowed-tools` 加 `Bash(python3:*)`
- [x] 2.3 [after: 2.2] `scripts/tests/clarity-block-and-row/test.sh` 的 idd-diagnose 案例改成呼叫 reader；驗證：28 項全過
