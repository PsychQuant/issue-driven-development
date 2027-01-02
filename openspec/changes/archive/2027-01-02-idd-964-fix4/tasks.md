## 1. 測試

- [x] 1.1 Example「what the user reads before the answer」：`idd-route-blocks` suite 只在問句之前的那一步找要先說的事，只在問句的那一步找問句；驗證：在複本把兩步對調、或把說明移到別的段落，就失敗
- [x] 1.2 Example「which answers get the section」的最後一列，以及三個 skill 改到的句子：`idd-route-blocks` suite；驗證：改到的四句在修正之前的 skill 上失敗
- [x] 1.3 `idd-route-blocks` suite 讓替身以 1 結束，看回填與統計的區塊傳出什麼；驗證：在複本替呼叫加 `|| true` 或 `2>/dev/null` 就失敗

## 2. 實作

- [x] 2.1 [after: 1.2] requirement「Step 3.7 shows the answer and the exit code of the binary」：`idd-diagnose` Step 3.7 的樣板；驗證：`idd-route-blocks` 0 失敗
- [x] 2.2 [after: 1.2] requirement「A backfill shows its counts before it writes」：`idd-route-backfill` 的第 1 步、`idd-route-stats` 的〈解讀〉，`docs/commands.md` 同步；驗證：`idd-route-blocks` 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.2] 兩份 CHANGELOG
