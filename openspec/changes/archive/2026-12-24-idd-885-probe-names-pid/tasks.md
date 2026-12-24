## 1. 測試

- [x] 1.1 Example「a call that cannot be ended」：呼叫還在跑時那一行有它的 pid，已經結束時沒有這一句，`rounds.sh` 與 `scenarios.sh` 都查；驗證：改動之前還在跑的兩種情況失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「The cross-model seat is probed before a round is spent」：`codexprobe.py` 等完之後看呼叫是否還在，還在就寫進那一行，`CHANGELOG.md` 列出 change；驗證：`verify-round` suite 0 失敗
