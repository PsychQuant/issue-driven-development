## 1. 測試

- [x] 1.1 Example「what the binary is called with」「which values stop the call」改到的列：`idd-route-blocks` suite，兩個輸出的行數分開數；驗證：修正之前的 skill 上失敗
- [x] 1.2 Example「which answers get the section」「what the user reads before the answer」：`idd-route-blocks` suite 讀兩個 skill 的句子；驗證：修正之前的 skill 上失敗
- [x] 1.3 `idd-route-blocks` suite 少了哪一種 shell 就印一行；把它加進 PR 的 `bash32` job 要改 CI 的 workflow，留到 #965 一起給維護者看過再加
- [x] 1.4 `actionability-gate` suite 查 binary 應寫的 tier；驗證：刪掉 skill 的那一句就失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「The blocks that call idd-route run as written against the pinned version」：`idd-route-backfill`、`idd-route-stats` 與 `idd-diagnose` Step 3.7 的區塊；驗證：`idd-route-blocks` 0 失敗
- [x] 2.2 [after: 1.2] requirement「Step 3.7 shows the answer and the exit code of the binary」：`idd-diagnose` Step 3.7 的清單，`references/agent-routing.md` 的兩行；驗證：`idd-route-blocks` 0 失敗
- [x] 2.3 [after: 1.2] requirement「A backfill shows its counts before it writes」：`idd-route-backfill` 的兩步、〈跑到時限還沒有輸出〉與〈解析規則〉，`docs/commands.md` 同步；驗證：`idd-route-blocks` 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.3] 兩份 CHANGELOG
