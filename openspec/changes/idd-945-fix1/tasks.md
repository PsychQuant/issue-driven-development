## 1. 測試

- [ ] 1.1 Example「how the release for attachments is created」：`attach-upload` 的 suite 把 `gh` 對 release 的每一個呼叫都算進去，只除了查看與上傳，經 `gh api` 的也算；驗證：在複本裡讓 script 另外用 `gh api` 修改 release，四列原本都通過，改過之後都失敗

## 2. 規格與文件

- [ ] 2.1 requirement「The release for attachments is kept out of releases/latest」：只說 GitHub 不會用 draft 或 prerelease 回答 `releases/latest`；Scenario 的最後一行改成原本的那一個版本
- [ ] 2.2 兩份 README、`CHANGELOG.md` 與 `attach-upload.py` 的註解寫出 `--latest` 需要 `gh` 2.19.0；驗證：在 `gh` 的原始碼對過 2.18.1 沒有這個參數、2.19.0 有
