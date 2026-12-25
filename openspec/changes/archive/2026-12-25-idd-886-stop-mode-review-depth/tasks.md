## 1. 測試

- [x] 1.1 Example「what a run that never merges fixes」：`close-stage/scenarios.sh` 對表裡每一列檢查 `next` 的答案、合不合併與每一輪的 to-fix；另一個情境檢查帶 `--review` 而報告乾淨的 run，close stage 不合併；驗證：改程式前八項失敗
- [x] 1.2 [P] `idd-all-phase4-count` 取出 Phase 4 的 `FIX_IN_SCOPE`，對四種模式與兩個旗標的 16 種組合與 `stopmode.py` 比對；驗證：改之前失敗
- [x] 1.3 [P] `stop-mode-log` 的紀錄對帶 `--review` 而有模式的 run 寫出 In-scope fix 也算進去的 to-fix；驗證：改之前失敗

## 2. 程式與說明

- [x] 2.1 [after: 1.1, 1.3] `stopmode.py` 加 `fixes_blocking_only`，停止模式的判定表用它數要修的列，合不合併另外判斷；`stop-mode-log.py` 用同一個函式；驗證：1.1 與 1.3 通過
- [x] 2.2 [after: 1.2] `idd-all` Phase 4 的 `FIX_IN_SCOPE` 改成同一條規則，停止模式、rest mode 與 `--review` report 的說明一起改；驗證：1.2 通過
- [x] 2.3 [after: 2.1] `config-protocol.md`、`claude-code-remote-tools.md`、`docs/commands.md` 與 `CHANGELOG.md` 寫明新的行為；驗證：內容審查
- [x] 2.4 [after: 2.2] 帶 `--review` 或在雲端而有停止模式的乾淨 run，PR 正文用它們原本的字句；停下時剩下的 finding 裡有安全漏洞就不 push，其他剩下的 In-scope fix 列在回報；argument-hint 加 `--stop <mode>`；驗證：`idd-all-phase4-count` 的兩個 Example 與 `cloud-session` 帶停止模式的整個 run，改之前失敗
