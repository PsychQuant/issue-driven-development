## 1. 測試

- [x] 1.1 `tests/verify-round`：Example「a call that cannot be ended」的四列都經 `verify-round.py probe` 跑一次，結束碼 11，最後一列在 60 秒內回來（帶 `spectra-scenario` 標記）；驗證：修改前失敗，錯誤是 `PermissionError` 或 `ProcessLookupError`
- [x] 1.2 `tests/close-stage`：前三列經 `close-stage.py init` 跑一次，結束碼 0 而且 run-state 寫了 `cross_model_quota: false`；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] requirement「The cross-model seat is probed before a round is spent」：`codexprobe.py` 的 `probe()` 接住 `PermissionError` 與 `ProcessLookupError`，之後最多再等 `GRACE` 秒；驗證：1.1、1.2 通過，既有的「a call that does not end is ended from here, with what it started」仍通過

## 3. 收尾

- [x] 3.1 [after: 2.1] `CHANGELOG.md` 的 `[Unreleased]` 加一條 Fixed；驗證：`spectra validate` 與 repo 的 changelog 相關測試通過
- [x] 3.2 [after: 2.1] 在 bash 5 與 `/bin/bash` 3.2 跑改到的兩個 suite，並用 Python 3.9 跑一次 1.1；驗證：皆 0 失敗
