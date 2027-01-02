## 1. 測試

- [ ] 1.1 Example「which section a text names」、「where a page begins」、「what is refused」與「a section longer than a page」：`skill-section` suite 加上巢狀的標題、`Phase 5` 與 `Phase 5c`、一行 27,900 bytes 的情況，清單比對全部標題；驗證：改程式之前，巢狀與說明那幾項失敗
- [ ] 1.2 Example「every section of every skill」與「random skills」：標題改由 CommonMark 解析器讀出，並用固定的種子產生 300 份 skill；驗證：只認一到三級標題的程式會失敗，巢狀的標題在改程式之前失敗
- [ ] 1.3 Example「the code blocks of every skill」：同一個 suite 檢查每一份 skill 的程式碼區塊；驗證：改 `idd-implement` 之前失敗
- [ ] 1.4 Example「the skills longer than 50,000 characters」、「when the hook speaks」與「where the hook is wired」：比對整段文字，讀不懂的一行放在前面，計算每一個提到這支 hook 的設定；驗證：改壞的複本會失敗

## 2. 實作

- [ ] 2.1 [after: 1.3] requirement「The code blocks of a skill do not end early」：`idd-implement` Step 5 的外層區塊用四個反引號；驗證：`skill-section` suite，以及讀這份檔案程式碼區塊的其他 suite
- [ ] 2.2 [after: 1.1, 1.2] requirement「A section of a skill can be read on its own」：`scripts/skill-section.py`；驗證：`skill-section` suite
- [ ] 2.3 [after: 1.4] requirement「After a compaction the session is told which skills to read back」與「SessionStart rule injection is minimal and canonical-aligned」：`hooks/compact-skill-note.py`、`hooks.json`；驗證：`compact-skill-note` 與 `session-start-commit-rule` suite
- [ ] 2.4 [after: 2.1, 2.2, 2.3] `CHANGELOG.md`
