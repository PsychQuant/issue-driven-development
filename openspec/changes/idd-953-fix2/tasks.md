## 1. 測試

- [ ] 1.1 Example「what the identifier net does with a home path」新增與改過的列：`gh-egress` suite；驗證：相接的三種寫法在改程式之前，後一條沒有列出，確認前一條之後會送出
- [ ] 1.2 Example「home paths in texts put together at random」：`home-paths-random.py` 也產生相接的兩條 Windows 路徑，25 份文字、每份 40 行、種子 1 到 25；驗證：在改程式之前失敗

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.2] requirement「The wrapper checks titles and bodies for home paths of Linux and Windows」：`lib/egress_body.py` 的帳號樣式只往前看；驗證：`gh-egress` suite
- [ ] 2.2 `rules/privacy-scrubbing.md` 與 `CHANGELOG.md` 補上兩件事：資料夾名稱以 ASCII 以外的字元結尾時，底下的 `/home` 會算；`C:/Users/<name>` 照 macOS 的規則，每個等級都擋、不能放行
