## 1. 測試

- [x] 1.1 `tests/verify-round` 的 `rounds.sh`：每一席的規則逐字含有定義與四種豁免，契約缺了就停下；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `reviewrules.py` 從契約引用、`spec-wrapper.md` 加標記；驗證：1.1 的測試通過

## 3. 收尾

- [x] 3.1 在 bash 5 與 `/bin/bash` 3.2 跑改到的 suite；驗證：皆 0 失敗
