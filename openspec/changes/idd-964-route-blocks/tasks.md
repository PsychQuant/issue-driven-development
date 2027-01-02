## 1. 測試

- [ ] 1.1 Example「what the binary is called with」「which values stop the call」「what the block prints for each exit」「when a record is written」：新的 `idd-route-blocks` suite 在空的環境照原文執行區塊；驗證：改動之前的 skill 上失敗
- [ ] 1.2 Example「what a backfilled value may be read as」改到的列：`actionability-gate` suite；驗證：改動之前的 skill 上失敗
- [ ] 1.3 `route-candidates` suite 不再從環境變數給 Complexity，改填區塊開頭的值；驗證：不改的話在新的區塊上失敗，改了之後 0 失敗

## 2. 實作

- [ ] 2.1 [after: 1.1] requirement「The blocks that call idd-route run as written against the pinned version」：`idd-route-backfill`、`idd-route-stats` 與 `idd-diagnose` Step 3.7 的區塊；驗證：`idd-route-blocks` 0 失敗
- [ ] 2.2 [after: 1.1] requirement「Step 3.7 shows the answer and the exit code of the binary」：`idd-diagnose` Step 3.7 與 `references/agent-routing.md`；驗證：`idd-route-blocks` 與 `route-candidates` 0 失敗
- [ ] 2.3 [after: 1.1] requirement「A backfill shows its counts before it writes」：`idd-route-backfill`；驗證：`idd-route-blocks` 0 失敗
- [ ] 2.4 [after: 1.2] requirement「Backfilled complexity is a statistic and not a verdict」：`idd-route-backfill` 的說明照 v0.3.0 改寫，`docs/commands.md` 同步；驗證：`actionability-gate` 0 失敗

## 3. 收尾

- [ ] 3.1 [after: 2.1] `cross-block-vars/limits.tsv` 的 `idd-diagnose` 由 33 降為 32；驗證：`cross-block-vars` 0 失敗
- [ ] 3.2 [after: 2.4] 兩份 CHANGELOG
