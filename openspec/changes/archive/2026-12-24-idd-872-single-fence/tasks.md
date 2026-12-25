## 1. 測試

- [x] 1.1 Example「what is between two markers」：四個檔由真正的步驟產生（`context`、`history` 用的包裝、`SKILL.md` 的兩個區塊），檢查提示詞每一對標記之內沒有另一對標記與 IDD 的句子；驗證：改動之前的程式在這幾項失敗
- [x] 1.2 沒有包好的各種檔仍然整份包起來；驗證：`verify-round` suite 0 失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] requirement「The cross-model seat gets everything in one message」：`codex-prompt` 認得寫好的檔就原樣放進去；驗證：1.1、1.2 通過
- [x] 2.2 diff 外寫入的清單，標記之內只留狀態，判讀寫在標記之前；驗證：`verify-external-writes` 與 `verify-external-writes-scan` 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2] `references/verify-round.md` 與 `CHANGELOG.md` 寫明；驗證：文字與程式一致
