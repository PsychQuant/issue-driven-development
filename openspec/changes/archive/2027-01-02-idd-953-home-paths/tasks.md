## 1. 測試

- [x] 1.1 Example「what the identifier net does with a home path」：`gh-egress` suite 的新區塊；驗證：在改程式之前，該擋與該警告的檢查失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「The wrapper checks titles and bodies for home paths of Linux and Windows」：`lib/egress_body.py` 的 `identifiers` 加上兩種路徑與帳號清單；驗證：`gh-egress` suite
- [x] 2.2 [after: 2.1] requirement「The wrapper's mechanical net SHALL be a closed list of mechanical items」的第 5 項：`gh-egress.sh` 的訊息與說明、`rules/privacy-scrubbing.md`、`idd-issue` 帶 `--email-attested` 的那一行註解都寫明家目錄，`CHANGELOG.md` 加一條；驗證：`gh-egress` suite 檢查訊息
