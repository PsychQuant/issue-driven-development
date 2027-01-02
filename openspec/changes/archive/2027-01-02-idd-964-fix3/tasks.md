## 1. 測試

- [x] 1.1 `idd-route-blocks` suite 比對回填的 skill 預先核准的整份 Bash 清單；驗證：在複本的清單加回 `Bash(gh:*)` 就失敗
- [x] 1.2 `idd-route-blocks` suite 讀兩個 skill 說明固定值的句子；驗證：修正之前的 skill 上失敗

## 2. 實作

- [x] 2.1 [after: 1.2] requirement「A backfill shows its counts before it writes」：`idd-route-stats` 的〈解讀〉、`idd-route-backfill` 的〈解讀〉，`docs/commands.md` 同步；驗證：`idd-route-blocks` 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] `plugins/idd-route/CHANGELOG.md`
