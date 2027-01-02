## 1. 測試

- [ ] 1.1 Example「which section a text names」、「what counts as a heading」與「a section longer than a page」：新的 `skill-section` suite 用一份自己做的 skill 執行 script；驗證：script 還沒寫時失敗
- [ ] 1.2 Example「every section of every skill」與「the skills longer than 50,000 characters」：同一個 suite 讀完這個 plugin 每一份 skill 的每一節，並照原文執行每一份長 skill 裡的指令；驗證：改動之前失敗
- [ ] 1.3 Example「what the hook prints」、「when the hook speaks」與「where the hook is wired」：新的 `compact-skill-note` suite；驗證：hook 還沒寫時失敗
- [ ] 1.4 Example「the lines of a session that starts after a compaction」：`session-start-commit-rule` suite 執行 `hooks.json` 裡壓縮之後會跑的每一個指令，合計最多五行；驗證：改動之前失敗

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.2] requirement「A section of a skill can be read on its own」：`scripts/skill-section.py`；驗證：`skill-section` suite
- [ ] 2.2 [after: 2.1] requirement「A long skill says at its top how to get a section back after a compaction」：七份長 skill 的標題下面各加一段；驗證：`skill-section` suite
- [ ] 2.3 [after: 1.3, 1.4] requirement「After a compaction the session is told which skills to read back」與「SessionStart rule injection is minimal and canonical-aligned」：`hooks/compact-skill-note.py`、`hooks.json`，既有 hook 的兩行併成一行；驗證：`compact-skill-note` 與 `session-start-commit-rule` suite
- [ ] 2.4 [after: 2.3] README 的 hook 說明與 `CHANGELOG.md`
