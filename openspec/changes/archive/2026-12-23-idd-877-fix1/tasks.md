## 1. 測試

- [x] 1.1 Example「a call that cannot be ended」：`probe-end.py` 在訊號之後的等待上限超過五秒時失敗；`rounds.sh` 加上呼叫還在寫檔的情況，收尾的 `kill` 不讀舊 pid；驗證：上限改成 30 秒的版本失敗，修改前的 `codexprobe.py` 在寫檔的情況丟出 `OSError`
- [x] 1.2 同一個 Example 的第四列經 `close-stage.py init` 跑一次；驗證：結束碼 0，run-state 寫了 `cross_model_quota: false`

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] requirement「The cross-model seat is probed before a round is spent」：`codexprobe.py` 清不掉暫存資料夾時不丟例外；驗證：1.1、1.2 通過，Python 3.9 也能跑

## 3. 收尾

- [x] 3.1 [after: 2.1] `references/verify-round.md` 寫上停不掉時最多再等五秒，`CHANGELOG.md` 的 #877 那一條補上；驗證：`spectra validate` 通過
