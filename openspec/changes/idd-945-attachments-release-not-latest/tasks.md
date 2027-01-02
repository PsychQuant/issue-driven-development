## 1. 測試

- [ ] 1.1 Example「how the release for attachments is created」：`attach-upload` 的 suite 從記錄下來的 `gh` 呼叫讀出建立或修改 release 的每一次與它的參數，四列各一項；驗證：改程式之前，會建立 release 的三列失敗

## 2. 程式

- [ ] 2.1 [after: 1.1] requirement「The release for attachments is kept out of releases/latest」：`attach-upload.py` 建立 release 時加 `--prerelease --latest=false`，docstring 加一句，`CHANGELOG.md` 加一條並寫出已經存在的 release 怎麼改；驗證：suite 0 失敗
