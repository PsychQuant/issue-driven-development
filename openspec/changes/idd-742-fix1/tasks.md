測試在 `plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh`（Step 0.35 的雲端訊息另在 `scripts/tests/cloud-session/test.sh`）。每個 Example 的檢查上方有 `spec-example: <capability> / <Example 標題>`。先寫測試、看到失敗，再改。

## 1. 測試

- [x] 1.1 為七項寫測試：非文字的 `node --version`、一個物件拆成兩行、不合時不印 `→ spec preflight:`、載不到 helper 與過期標記時印 `✗ spectra install:`、契約寫明問不到人當作不同意、只有 `spxa` 且有名為 `spectra` 的 alias 時第 3、4、5 步都經由 `spxa`、各區塊用 `type -P`、附註包含 `spectra-discuss`、Step 0.35 寫出有人在場時可以安裝；s34 的 PATH 只含替身與需要的工具並在測試 repo 執行；驗證：改程式前這些檢查失敗（實測 40 項以上失敗）

## 2. 實作

- [x] 2.1 [after: 1.1] `spec-change.py` 以位元組讀 `node --version`，解碼失敗當作沒有版本；驗證：1.1 的 node 檢查通過
- [x] 2.2 [after: 1.1] 契約第 1 步與 idd-all Step 3b.0 的區塊先驗一行、一個物件、status 與結束碼，才印 routing status；helper 與過期標記的停止；契約寫明問不到人當作不同意；驗證：1.1 的區塊檢查通過
- [x] 2.3 [after: 1.1] 契約第 3、4 步、新的第 5 步封存區塊、idd-plan、idd-all 的區塊改用 `type -P`；附註加 `spectra-discuss`；Step 0.35 的兩段訊息；驗證：`bash plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh` 與 `scripts/tests/cloud-session/test.sh` 全過

## 3. 收尾

- [x] 3.1 [after: 2.3] CHANGELOG 的 #742 那一段補上這幾點；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 spectra-install、spec-change、spec-wrapper-contract、cloud-session、skill-arg-parsing、git-fixture-isolation；驗證：新 suite 全過，其他失敗與 main 相同
