## 1. 測試

- [x] 1.1 Example「which list names an agent」：`dispatch-model` suite 從 `references/parallel-orchestration.md` 取出兩份清單，逐項比對，並檢查沒有重複的項目；驗證：在改文字之前失敗
- [x] 1.2 Example「the reports with an Agents line」：同一個 suite 取出 `/idd-all` 的五份報告樣板，檢查 `Agents:` 一行在哪裡；驗證：在改文字之前失敗
- [x] 1.3 同一個 suite 檢查三個呼叫 `spectra-apply` 的地方、兩份參考複本與五個 skill 的連結；驗證：在改文字之前失敗

## 2. 文字

- [x] 2.1 [after: 1.1] `references/parallel-orchestration.md` 的「Dispatch model」一節；驗證：`dispatch-model` suite
- [x] 2.2 [after: 1.3] 呼叫 `spectra-apply` 的三個地方寫明 `[P]` task 用哪個 model，`references/spectra-skills/` 的兩份複本改成一致；驗證：`dispatch-model` 與 `spec-wrapper-contract` suite
- [x] 2.3 [after: 1.3] `idd-all`、`idd-all-chain`、`idd-implement`、`idd-diagnose`、`idd-verify` 各有一行連到那一節；驗證：`dispatch-model` suite
- [x] 2.4 [after: 1.2] `/idd-all` 的四份報告樣板與 `/idd-all-chain` 的報告加 `Agents:` 一行；驗證：`dispatch-model` suite
- [x] 2.5 `CHANGELOG.md`
